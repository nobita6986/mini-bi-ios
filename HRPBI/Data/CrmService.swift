import CoreFoundation
import Foundation

// MARK: - CRM Service, Wire Contracts, DTOs, Parsers & Vietnamese Labels (PR #99 @ 5afc75b1)
// Strict wire invariants:
// - `Idempotency-Key` (1..128 printable ASCII, UUID v4 default) ONLY in HTTP header — NEVER inside JSON body.
// - Zero client-forged authority headers (`BackendHttpClient` strips all 10 forbidden headers and emits same-origin `Origin`).
// - `POST`-only `/api/crm/leads/{careCycleId}/appointments` (NEVER `PATCH`).
// - `POST /api/crm/leads/{careCycleId}/convert-tier1` (NEVER `/convert-cccd`).
// - `GET /api/crm/handoffs` accepts ONLY optional `project_id` query param (NEVER `status`, `page`, `page_size`).
// - `GET /api/crm/disputes` accepts ONLY `status`, `page`, `page_size` and parses flat `{ page, page_size, total, items }`.
// - `POST /api/crm/disputes/{disputeId}/resolve` strictly uses `APPROVE_CLAIMANT` | `REJECT`.
// - `z.strictObject` endpoints (`POST /api/crm/notifications`, `POST /api/crm/leads/phone-check`, `POST /api/crm/disputes/lookup`) NEVER receive extra keys.
// - 100% pure Vietnamese user-facing labels in `CrmLabels` with zero forbidden copy or raw enum leakage.

// MARK: - 1. Core CRM Enums & Lossless JSON Value

public enum CrmRoleCode: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case crmAgent = "CRM_AGENT"
    case crmManager = "CRM_MANAGER"
    case crmAdmin = "CRM_ADMIN"
    case crmBodViewer = "CRM_BOD_VIEWER"
    case crmDisputeResolver = "CRM_DISPUTE_RESOLVER"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.roleLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmRoleCode? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmRoleCode(rawValue: clean)
    }
}

public enum CrmQueueState: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case queued = "QUEUED"
    case assigned = "ASSIGNED"
    case closed = "CLOSED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.queueStateLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmQueueState? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmQueueState(rawValue: clean)
    }
}

public enum CrmListQueueStateFilter: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case queued = "QUEUED"
    case assigned = "ASSIGNED"
    case closed = "CLOSED"
    case open = "OPEN"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.listQueueStateFilterLabel(self) }
}

public enum CrmStage: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case new = "NEW"
    case contacting = "CONTACTING"
    case interviewScheduled = "INTERVIEW_SCHEDULED"
    case pendingIntake = "PENDING_INTAKE"
    case converted = "CONVERTED"
    case closedNoConvert = "CLOSED_NO_CONVERT"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.stageLabel(self) }

    /// 4 active pipeline columns (`PENDING_INTAKE` is column 4).
    public static let kanbanStages: [CrmStage] = [
        .new,
        .contacting,
        .interviewScheduled,
        .pendingIntake
    ]

    /// Stages accepted as `new_stage` by `POST /api/crm/leads/{careCycleId}/attempts`.
    public static let mutableStages: [CrmStage] = [
        .new,
        .contacting,
        .interviewScheduled,
        .closedNoConvert
    ]

    /// Stages an agent-only user may move to (excludes `CLOSED_NO_CONVERT`).
    public static let agentMutableStages: [CrmStage] = [
        .new,
        .contacting,
        .interviewScheduled
    ]

    /// Quick-move is locked for `PENDING_INTAKE`, `CONVERTED`, and `CLOSED_NO_CONVERT`.
    public var isQuickMoveLocked: Bool {
        switch self {
        case .pendingIntake, .converted, .closedNoConvert:
            return true
        case .new, .contacting, .interviewScheduled:
            return false
        }
    }

    public static func fromRaw(_ raw: String?) -> CrmStage? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmStage(rawValue: clean)
    }
}

public enum CrmPoolView: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case commonPool = "COMMON_POOL"
    case assigned = "ASSIGNED"
    case stopCare = "STOP_CARE"
    case mine = "MINE"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.poolViewLabel(self) }
}

public enum CrmPoolBucket: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case general = "GENERAL"
    case vendorOffboarding = "VENDOR_OFFBOARDING"
    case all = "ALL"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.poolBucketLabel(self) }
}

public enum CrmOffboardingOriginKind: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case hrpDirect = "HRP_DIRECT"
    case hrpCtv = "HRP_CTV"
    case vendor = "VENDOR"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.offboardingOriginLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmOffboardingOriginKind? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmOffboardingOriginKind(rawValue: clean)
    }
}

public enum CrmAssignmentOrigin: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case manualAssign = "MANUAL_ASSIGN"
    case selfClaim = "SELF_CLAIM"
    case priorityOffboardingRecruiter = "PRIORITY_OFFBOARDING_RECRUITER"
    case priorityWebProjectPm = "PRIORITY_WEB_PROJECT_PM"
    case priorityOffboardingVendorPm = "PRIORITY_OFFBOARDING_VENDOR_PM"
    case weightedAutoDispatch = "WEIGHTED_AUTO_DISPATCH"
    case manualCreate = "MANUAL_CREATE"
    case inboxAssign = "INBOX_ASSIGN"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.assignmentOriginLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmAssignmentOrigin? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmAssignmentOrigin(rawValue: clean)
    }
}

public enum CrmSourceChannel: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case manual = "MANUAL"
    case webPortal = "WEB_PORTAL"
    case zaloOa = "ZALO_OA"
    case facebook = "FACEBOOK"
    case offboarding = "OFFBOARDING"
    case other = "OTHER"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.sourceChannelLabel(self) }

    /// Channels allowed when manually creating a lead (`POST /api/crm/leads`).
    public static let manualCreateChannels: [CrmSourceChannel] = [
        .manual,
        .zaloOa,
        .facebook,
        .other
    ]

    public static func fromRaw(_ raw: String?) -> CrmSourceChannel? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmSourceChannel(rawValue: clean)
    }
}

public enum CrmAttemptChannel: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case call = "CALL"
    case zalo = "ZALO"
    case sms = "SMS"
    case facebook = "FACEBOOK"
    case inPerson = "IN_PERSON"
    case other = "OTHER"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.attemptChannelLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmAttemptChannel? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmAttemptChannel(rawValue: clean)
    }
}

public enum CrmAttemptDirection: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case outbound = "OUTBOUND"
    case inbound = "INBOUND"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.attemptDirectionLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmAttemptDirection? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmAttemptDirection(rawValue: clean)
    }
}

public enum CrmAttemptOutcome: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case connectedInterested = "CONNECTED_INTERESTED"
    case connectedCallback = "CONNECTED_CALLBACK"
    case connectedScheduledInterview = "CONNECTED_SCHEDULED_INTERVIEW"
    case connectedNotInterested = "CONNECTED_NOT_INTERESTED"
    case connectedDoNotContact = "CONNECTED_DO_NOT_CONTACT"
    case noAnswer = "NO_ANSWER"
    case busy = "BUSY"
    case unreachable = "UNREACHABLE"
    case wrongNumber = "WRONG_NUMBER"
    case inboundMessage = "INBOUND_MESSAGE"
    case other = "OTHER"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.attemptOutcomeLabel(self) }

    public static let agentAllowedOutcomes: [CrmAttemptOutcome] = allCases.filter { $0 != .connectedDoNotContact }

    public var isMeaningfulTwoWayDefault: Bool {
        switch self {
        case .connectedInterested,
             .connectedCallback,
             .connectedScheduledInterview,
             .connectedNotInterested,
             .connectedDoNotContact,
             .inboundMessage:
            return true
        case .noAnswer, .busy, .unreachable, .wrongNumber, .other:
            return false
        }
    }

    public static func fromRaw(_ raw: String?) -> CrmAttemptOutcome? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        if let exact = CrmAttemptOutcome(rawValue: clean) {
            return exact
        }
        // Gracefully map historical scheduled-appointment outcome values to `.connectedScheduledInterview`.
        if clean.hasPrefix("CONNECTED_SCHEDULED_") {
            return .connectedScheduledInterview
        }
        return nil
    }
}

public enum CrmAppointmentKind: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case callback = "CALLBACK"
    case interview = "INTERVIEW"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.appointmentKindLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmAppointmentKind? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        if let exact = CrmAppointmentKind(rawValue: clean) {
            return exact
        }
        // Historical appointment records fall back to interview scheduling.
        return .interview
    }
}

public enum CrmAppointmentStatus: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case scheduled = "SCHEDULED"
    case completed = "COMPLETED"
    case noShow = "NO_SHOW"
    case cancelled = "CANCELLED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.appointmentStatusLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmAppointmentStatus? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmAppointmentStatus(rawValue: clean)
    }
}

public enum CrmScheduleFilter: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case overdue = "OVERDUE"
    case today = "TODAY"
    case tomorrow = "TOMORROW"
    case next7Days = "NEXT_7_DAYS"
    case scheduled = "SCHEDULED"
    case unscheduled = "UNSCHEDULED"
    case unworked = "UNWORKED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.scheduleFilterLabel(self) }
}

public enum CrmTagColorKey: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case sky = "sky"
    case teal = "teal"
    case blue = "blue"
    case indigo = "indigo"
    case amber = "amber"
    case emerald = "emerald"
    case orange = "orange"
    case rose = "rose"
    case violet = "violet"
    case slate = "slate"

    public var id: String { rawValue }

    public static func fromRaw(_ raw: String?) -> CrmTagColorKey {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              let matched = CrmTagColorKey(rawValue: clean) else {
            return .slate
        }
        return matched
    }
}

public enum CrmTagMode: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case set = "SET"
    case add = "ADD"
    case remove = "REMOVE"

    public var id: String { rawValue }
}

public enum CrmStopCareReasonCode: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case unreachableOrWrongNumber = "UNREACHABLE_OR_WRONG_NUMBER"
    case noLongerInterested = "NO_LONGER_INTERESTED"
    case hasStableJob = "HAS_STABLE_JOB"
    case disciplinaryOrIneligible = "DISCIPLINARY_OR_INELIGIBLE"
    case other = "OTHER"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.stopCareReasonLabel(self) }

    /// 4 reasons allowed for Agent-only stop-care proposals.
    public static let agentReasons: [CrmStopCareReasonCode] = [
        .unreachableOrWrongNumber,
        .noLongerInterested,
        .hasStableJob,
        .other
    ]

    /// All 5 reasons available to CRM Managers / Admins.
    public static let managerReasons: [CrmStopCareReasonCode] = allCases

    public static func fromRaw(_ raw: String?) -> CrmStopCareReasonCode? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmStopCareReasonCode(rawValue: clean)
    }
}

public enum CrmStopCareAction: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case proposeStopCare = "PROPOSE_STOP_CARE"
    case cancelStopCareProposal = "CANCEL_STOP_CARE_PROPOSAL"
    case moveToStopCare = "MOVE_TO_STOP_CARE"
    case rejectStopCareProposal = "REJECT_STOP_CARE_PROPOSAL"
    case restoreToPool = "RESTORE_TO_POOL"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.stopCareActionLabel(self) }

    public static let agentActions: [CrmStopCareAction] = [
        .proposeStopCare,
        .cancelStopCareProposal
    ]

    public static let managerActions: [CrmStopCareAction] = [
        .moveToStopCare,
        .rejectStopCareProposal,
        .restoreToPool
    ]

    public static func fromRaw(_ raw: String?) -> CrmStopCareAction? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmStopCareAction(rawValue: clean)
    }
}

public enum CrmAssignAction: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case claim = "CLAIM"
    case assign = "ASSIGN"
    case reassign = "REASSIGN"
    case reclaimExpired = "RECLAIM_EXPIRED"
    case releaseToQueue = "RELEASE_TO_QUEUE"
    case autoDispatchWeighted = "AUTO_DISPATCH_WEIGHTED"

    public var id: String { rawValue }
}

public enum CrmConversionStatus: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case waitingEntry = "WAITING_ENTRY"
    case pendingReconcile = "PENDING_RECONCILE"
    case confirmed = "CONFIRMED"
    case rejected = "REJECTED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.conversionStatusLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmConversionStatus? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmConversionStatus(rawValue: clean)
    }
}

public enum CrmMatchTier: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case tier1WorkerId = "TIER1_WORKER_ID"
    case tier2HandoffPhone = "TIER2_HANDOFF_PHONE"
    case tier3ManagerReconciled = "TIER3_MANAGER_RECONCILED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.matchTierLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmMatchTier? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmMatchTier(rawValue: clean)
    }
}

public enum CrmAttributionDisputeStatus: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case open = "OPEN"
    case approvedForClaimant = "APPROVED_FOR_CLAIMANT"
    case rejected = "REJECTED"
    case cancelled = "CANCELLED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.disputeStatusLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmAttributionDisputeStatus? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmAttributionDisputeStatus(rawValue: clean)
    }
}

public enum CrmDisputeStatusFilter: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case open = "OPEN"
    case approvedForClaimant = "APPROVED_FOR_CLAIMANT"
    case rejected = "REJECTED"
    case cancelled = "CANCELLED"
    case all = "ALL"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.disputeStatusFilterLabel(self) }
}

/// Strictly typed decision for `POST /api/crm/disputes/{disputeId}/resolve`.
/// NEVER emit `APPROVED_FOR_CLAIMANT` or `REJECTED`.
public enum CrmDisputeResolveDecision: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case approveClaimant = "APPROVE_CLAIMANT"
    case reject = "REJECT"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.disputeResolveDecisionLabel(self) }
}

public enum CrmQldaDisputeResponseStatus: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case pending = "PENDING"
    case handled = "HANDLED"
    case declined = "DECLINED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.qldaDisputeResponseStatusLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmQldaDisputeResponseStatus? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmQldaDisputeResponseStatus(rawValue: clean)
    }
}

public enum CrmQldaDisputeDecision: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case handled = "HANDLED"
    case declined = "DECLINED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.qldaDisputeDecisionLabel(self) }
}

public enum CrmRecheckDisputeOutcome: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case confirmedForAdvisor = "CONFIRMED_FOR_ADVISOR"
    case closedNoConvert = "CLOSED_NO_CONVERT"
    case stillPending = "STILL_PENDING"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.recheckDisputeOutcomeLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmRecheckDisputeOutcome? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmRecheckDisputeOutcome(rawValue: clean)
    }
}

public enum CrmPresetScope: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case personal = "PERSONAL"
    case shared = "SHARED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.presetScopeLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmPresetScope? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmPresetScope(rawValue: clean)
    }
}

public enum CrmNotificationKind: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case projectAppointment = "PROJECT_APPOINTMENT"
    case projectHandoff = "PROJECT_HANDOFF"
    case projectHandoffRejected = "PROJECT_HANDOFF_REJECTED"
    case intakeMismatchAlert = "INTAKE_MISMATCH_ALERT"
    case attributionDisputeOpened = "ATTRIBUTION_DISPUTE_OPENED"
    case attributionDisputeResolved = "ATTRIBUTION_DISPUTE_RESOLVED"

    public var id: String { rawValue }
    public var labelVi: String { CrmLabels.notificationKindLabel(self) }

    public static func fromRaw(_ raw: String?) -> CrmNotificationKind? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmNotificationKind(rawValue: clean)
    }
}

public enum CrmNotificationDeepLinkTarget: Equatable, Hashable, Sendable {
    case handoffInbox(projectId: String?)
    case leadDetail(careCycleId: String)
    case inbox(conversationId: String?, careCycleId: String? = nil, contactId: String? = nil)
    case dispute(disputeId: String?)
    case appointment(careCycleId: String?, appointmentId: String?)
    case crmHome
    case unknown(path: String)
}

/// Lossless `Sendable` + `Equatable` + `Codable` JSON value for `filter_payload` and `raw_context`.
public indirect enum CrmJsonValue: Equatable, Hashable, Sendable, Codable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case array([CrmJsonValue])
    case object([String: CrmJsonValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            self = .double(d)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([CrmJsonValue].self) {
            self = .array(arr)
        } else if let dict = try? container.decode([String: CrmJsonValue].self) {
            self = .object(dict)
        } else {
            self = .null
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let s): try container.encode(s)
        case .int(let i): try container.encode(i)
        case .double(let d): try container.encode(d)
        case .bool(let b): try container.encode(b)
        case .array(let arr): try container.encode(arr)
        case .object(let obj): try container.encode(obj)
        case .null: try container.encodeNil()
        }
    }

    public static func fromAny(_ raw: Any?) -> CrmJsonValue {
        guard let raw, !(raw is NSNull) else { return .null }
        if let s = raw as? String { return .string(s) }
        if let n = raw as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                return .bool(n.boolValue)
            }
            if !CFNumberIsFloatType(n as CFNumber) {
                let rawDigits = n.stringValue
                if let exactInt = Int(rawDigits) {
                    return .int(exactInt)
                }
                return .string(rawDigits)
            }
            let doubleVal = n.doubleValue
            if floor(doubleVal) == doubleVal && doubleVal >= Double(Int.min) && doubleVal <= Double(Int.max) {
                return .int(n.intValue)
            }
            return .double(doubleVal)
        }
        if let b = raw as? Bool { return .bool(b) }
        if let i = raw as? Int { return .int(i) }
        if let d = raw as? Double { return .double(d) }
        if let arr = raw as? [Any] {
            return .array(arr.map { fromAny($0) })
        }
        if let dict = raw as? [String: Any] {
            var mapped: [String: CrmJsonValue] = [:]
            for (k, v) in dict {
                mapped[k] = fromAny(v)
            }
            return .object(mapped)
        }
        return .string(String(describing: raw))
    }

    public func toAny() -> Any {
        switch self {
        case .string(let s): return s
        case .int(let i): return i
        case .double(let d): return d
        case .bool(let b): return b
        case .array(let arr): return arr.map { $0.toAny() }
        case .object(let obj):
            var dict: [String: Any] = [:]
            for (k, v) in obj {
                dict[k] = v.toAny()
            }
            return dict
        case .null: return NSNull()
        }
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    /// Safely coerces JSON string or numeric values (e.g., Facebook `ad_id` sent as number or string) into trimmed non-empty text.
    public var scalarStringValue: String? {
        switch self {
        case .string(let s):
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .int(let i):
            return String(i)
        case .double(let d):
            if d.isFinite && floor(d) == d {
                return String(format: "%.0f", d)
            }
            return d.isFinite ? String(d) : nil
        default:
            return nil
        }
    }

    public var intValue: Int? {
        if case .int(let i) = self { return i }
        return nil
    }

    public var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }

    public var stringArrayValue: [String]? {
        guard case .array(let items) = self else { return nil }
        return items.compactMap { $0.stringValue }
    }
}

// MARK: - 2. Pure Vietnamese Labels (`CrmLabels`)

public enum CrmLabels {
    public static let crmUnavailableOnHostMessage =
        "Phân hệ CRM chưa được bật trên máy chủ hiện tại."

    public static let dncBadgeLabel = "Chặn liên hệ"
    public static let reappliedAfterDncLabel = "Ứng viên đăng ký lại sau khi chặn liên hệ"
    public static let newInboundTouchLabel = "Có tương tác mới"
    public static let newInboundTouchWebOaBadgeLabel = "Web/OA mới tương tác"
    public static let stopCareProposedBadgeLabel = "Chờ duyệt ngừng chăm sóc"
    public static let stopCareArchivedBadgeLabel = "Đã ngừng chăm sóc"
    public static let adsLockedBadgeLabel = "Khóa chỉnh sửa nguồn quảng cáo"
    public static let phoneMaskedLabel = "Số điện thoại đã được ẩn"
    public static let mismatchAlertLabel = "Phát hiện sai lệch tiếp nhận"
    public static let projectMismatchLabel = "Sai lệch dự án tiếp nhận"
    public static let sourceMismatchLabel = "Sai lệch nguồn tuyển"
    public static let disputeOpenLabel = "Đang có khiếu nại ghi công"
    public static let bodReadOnlyBannerLabel = "Tài khoản Ban Giám đốc chỉ xem tổng quan, không thao tác hồ sơ ứng viên."

    public static func roleLabel(_ role: CrmRoleCode) -> String {
        switch role {
        case .crmAgent:
            return "Chuyên viên tư vấn"
        case .crmManager:
            return "Quản lý CRM"
        case .crmAdmin:
            return "Quản trị CRM"
        case .crmBodViewer:
            return "Ban Giám đốc"
        case .crmDisputeResolver:
            return "Người duyệt tranh chấp"
        }
    }

    public static func roleLabel(raw: String?) -> String {
        guard let role = CrmRoleCode.fromRaw(raw) else { return "Nhân sự tư vấn" }
        return roleLabel(role)
    }

    public static func stageLabel(_ stage: CrmStage) -> String {
        switch stage {
        case .new:
            return "Mới tiếp nhận"
        case .contacting:
            return "Đang liên hệ"
        case .interviewScheduled:
            return "Đã hẹn phỏng vấn"
        case .pendingIntake:
            return "Chờ dự án tiếp nhận"
        case .converted:
            return "Đã vào làm"
        case .closedNoConvert:
            return "Ngừng chăm sóc"
        }
    }

    public static func stageLabel(raw: String?) -> String {
        guard let stage = CrmStage.fromRaw(raw) else { return "Đang cập nhật" }
        return stageLabel(stage)
    }

    public static func queueStateLabel(_ state: CrmQueueState) -> String {
        switch state {
        case .queued:
            return "Trong kho chung"
        case .assigned:
            return "Đang phụ trách"
        case .closed:
            return "Đã khép lại"
        }
    }

    public static func queueStateLabel(raw: String?) -> String {
        guard let state = CrmQueueState.fromRaw(raw) else { return "Đang cập nhật" }
        return queueStateLabel(state)
    }

    public static func listQueueStateFilterLabel(_ filter: CrmListQueueStateFilter) -> String {
        switch filter {
        case .queued:
            return "Trong kho chung"
        case .assigned:
            return "Đang phụ trách"
        case .closed:
            return "Đã khép lại"
        case .open:
            return "Đang mở"
        }
    }

    public static func poolViewLabel(_ view: CrmPoolView) -> String {
        switch view {
        case .commonPool:
            return "Kho chung"
        case .assigned:
            return "Đang chăm sóc"
        case .stopCare:
            return "Ngừng chăm sóc"
        case .mine:
            return "Của tôi"
        }
    }

    public static func poolBucketLabel(_ bucket: CrmPoolBucket) -> String {
        switch bucket {
        case .general:
            return "Kho chung"
        case .vendorOffboarding:
            return "Kho ứng viên cũ"
        case .all:
            return "Tất cả nguồn"
        }
    }

    public static func offboardingOriginLabel(_ origin: CrmOffboardingOriginKind) -> String {
        switch origin {
        case .hrpDirect:
            return "HRP trực tiếp"
        case .hrpCtv:
            return "Ứng viên cũ · CTV"
        case .vendor:
            return "Nguồn đối tác"
        }
    }

    public static func offboardingOriginLabel(raw: String?) -> String? {
        guard let origin = CrmOffboardingOriginKind.fromRaw(raw) else { return nil }
        return offboardingOriginLabel(origin)
    }

    public static func assignmentOriginLabel(_ origin: CrmAssignmentOrigin) -> String {
        switch origin {
        case .manualAssign:
            return "Quản lý phân công"
        case .selfClaim:
            return "Tự nhận từ kho chung"
        case .priorityOffboardingRecruiter:
            return "Ưu tiên người tuyển cũ"
        case .priorityWebProjectPm:
            return "Ưu tiên Quản lý dự án"
        case .priorityOffboardingVendorPm:
            return "Ưu tiên QLDA (NLĐ Vendor nghỉ)"
        case .weightedAutoDispatch:
            return "Phân bổ tự động"
        case .manualCreate:
            return "Tự tạo hồ sơ"
        case .inboxAssign:
            return "Phân công từ hộp thư"
        }
    }

    public static func assignmentOriginLabel(raw: String?) -> String {
        guard let origin = CrmAssignmentOrigin.fromRaw(raw) else { return "Phân công chăm sóc" }
        return assignmentOriginLabel(origin)
    }

    public static func sourceChannelLabel(_ channel: CrmSourceChannel) -> String {
        switch channel {
        case .manual:
            return "Nhập thủ công"
        case .webPortal:
            return "Cổng việc làm"
        case .zaloOa:
            return "Zalo OA"
        case .facebook:
            return "Facebook"
        case .offboarding:
            return "Ứng viên cũ nghỉ việc"
        case .other:
            return "Nguồn khác"
        }
    }

    public static func sourceChannelLabel(raw: String?) -> String {
        guard let channel = CrmSourceChannel.fromRaw(raw) else { return "Nguồn khác" }
        return sourceChannelLabel(channel)
    }

    public static func attemptChannelLabel(_ channel: CrmAttemptChannel) -> String {
        switch channel {
        case .call:
            return "Gọi điện"
        case .zalo:
            return "Zalo"
        case .sms:
            return "Tin nhắn SMS"
        case .facebook:
            return "Facebook"
        case .inPerson:
            return "Gặp trực tiếp"
        case .other:
            return "Kênh khác"
        }
    }

    public static func attemptChannelLabel(raw: String?) -> String {
        guard let channel = CrmAttemptChannel.fromRaw(raw) else { return "Kênh khác" }
        return attemptChannelLabel(channel)
    }

    public static func attemptDirectionLabel(_ direction: CrmAttemptDirection) -> String {
        switch direction {
        case .outbound:
            return "Chủ động liên hệ"
        case .inbound:
            return "Ứng viên liên hệ"
        }
    }

    public static func attemptOutcomeLabel(_ outcome: CrmAttemptOutcome) -> String {
        switch outcome {
        case .connectedInterested:
            return "Nghe máy - Quan tâm"
        case .connectedCallback:
            return "Nghe máy - Hẹn gọi lại"
        case .connectedScheduledInterview:
            return "Chốt lịch phỏng vấn"
        case .connectedNotInterested:
            return "Không có nhu cầu"
        case .connectedDoNotContact:
            return "Từ chối / Chặn liên hệ"
        case .noAnswer:
            return "Không nghe máy"
        case .busy:
            return "Máy bận"
        case .unreachable:
            return "Thuê bao / Không liên lạc được"
        case .wrongNumber:
            return "Sai số"
        case .inboundMessage:
            return "Khách chủ động nhắn"
        case .other:
            return "Ghi chú khác"
        }
    }

    public static func attemptOutcomeLabel(raw: String?) -> String {
        guard let outcome = CrmAttemptOutcome.fromRaw(raw) else { return "Ghi chú khác" }
        return attemptOutcomeLabel(outcome)
    }

    public static func appointmentKindLabel(_ kind: CrmAppointmentKind) -> String {
        switch kind {
        case .callback:
            return "Hẹn gọi lại"
        case .interview:
            return "Hẹn phỏng vấn"
        }
    }

    public static func appointmentKindLabel(raw: String?) -> String {
        guard let kind = CrmAppointmentKind.fromRaw(raw) else { return "Hẹn phỏng vấn" }
        return appointmentKindLabel(kind)
    }

    public static func appointmentStatusLabel(_ status: CrmAppointmentStatus) -> String {
        switch status {
        case .scheduled:
            return "Đã lên lịch"
        case .completed:
            return "Đã hoàn thành"
        case .noShow:
            return "Không đến hẹn"
        case .cancelled:
            return "Đã hủy lịch hẹn"
        }
    }

    public static func appointmentStatusLabel(raw: String?) -> String {
        guard let status = CrmAppointmentStatus.fromRaw(raw) else { return "Đã lên lịch" }
        return appointmentStatusLabel(status)
    }

    public static func scheduleFilterLabel(_ filter: CrmScheduleFilter) -> String {
        switch filter {
        case .overdue:
            return "Quá hạn"
        case .today:
            return "Hôm nay"
        case .tomorrow:
            return "Ngày mai"
        case .next7Days:
            return "7 ngày tới"
        case .scheduled:
            return "Đã có lịch"
        case .unscheduled:
            return "Chưa đặt lịch"
        case .unworked:
            return "Chưa liên hệ"
        }
    }

    public static func stopCareReasonLabel(_ reason: CrmStopCareReasonCode) -> String {
        switch reason {
        case .unreachableOrWrongNumber:
            return "Không liên lạc được / Sai số"
        case .noLongerInterested:
            return "Không còn nhu cầu"
        case .hasStableJob:
            return "Đã có việc ổn định"
        case .disciplinaryOrIneligible:
            return "Lý do nghỉ không tuyển lại"
        case .other:
            return "Khác"
        }
    }

    public static func stopCareReasonLabel(raw: String?) -> String {
        guard let reason = CrmStopCareReasonCode.fromRaw(raw) else { return "Khác" }
        return stopCareReasonLabel(reason)
    }

    public static func stopCareActionLabel(_ action: CrmStopCareAction) -> String {
        switch action {
        case .proposeStopCare:
            return "Đề xuất ngừng chăm sóc"
        case .cancelStopCareProposal:
            return "Hủy đề xuất ngừng chăm sóc"
        case .moveToStopCare:
            return "Chuyển sang ngừng chăm sóc"
        case .rejectStopCareProposal:
            return "Từ chối đề xuất ngừng chăm sóc"
        case .restoreToPool:
            return "Khôi phục về kho chăm sóc"
        }
    }

    public static func conversionStatusLabel(_ status: CrmConversionStatus) -> String {
        switch status {
        case .waitingEntry:
            return "Chờ dự án tiếp nhận"
        case .pendingReconcile:
            return "Chờ đối soát"
        case .confirmed:
            return "Đã xác nhận ghi công"
        case .rejected:
            return "Từ chối tiếp nhận"
        }
    }

    public static func conversionStatusLabel(raw: String?) -> String {
        guard let status = CrmConversionStatus.fromRaw(raw) else { return "Đang cập nhật" }
        return conversionStatusLabel(status)
    }

    public static func matchTierLabel(_ tier: CrmMatchTier) -> String {
        switch tier {
        case .tier1WorkerId:
            return "Khớp hồ sơ NLĐ (CCCD)"
        case .tier2HandoffPhone:
            return "Khớp theo số điện thoại hẹn"
        case .tier3ManagerReconciled:
            return "Quản lý xác nhận đối soát"
        }
    }

    public static func matchTierLabel(raw: String?) -> String {
        guard let tier = CrmMatchTier.fromRaw(raw) else { return "Khớp hồ sơ" }
        return matchTierLabel(tier)
    }

    public static func disputeStatusLabel(_ status: CrmAttributionDisputeStatus) -> String {
        switch status {
        case .open:
            return "Đang chờ duyệt"
        case .approvedForClaimant:
            return "Chấp thuận ghi công"
        case .rejected:
            return "Từ chối khiếu nại"
        case .cancelled:
            return "Đã hủy"
        }
    }

    public static func disputeStatusLabel(raw: String?) -> String {
        guard let status = CrmAttributionDisputeStatus.fromRaw(raw) else { return "Đang chờ duyệt" }
        return disputeStatusLabel(status)
    }

    public static func disputeStatusFilterLabel(_ filter: CrmDisputeStatusFilter) -> String {
        switch filter {
        case .open:
            return "Đang chờ duyệt"
        case .approvedForClaimant:
            return "Chấp thuận ghi công"
        case .rejected:
            return "Từ chối khiếu nại"
        case .cancelled:
            return "Đã hủy"
        case .all:
            return "Tất cả"
        }
    }

    public static func disputeResolveDecisionLabel(_ decision: CrmDisputeResolveDecision) -> String {
        switch decision {
        case .approveClaimant:
            return "Chấp thuận ghi công cho người khiếu nại"
        case .reject:
            return "Từ chối khiếu nại"
        }
    }

    public static func qldaDisputeResponseStatusLabel(_ status: CrmQldaDisputeResponseStatus) -> String {
        switch status {
        case .pending:
            return "Chờ QLDA phản hồi"
        case .handled:
            return "QLDA đã xử lý"
        case .declined:
            return "QLDA không đồng ý"
        }
    }

    public static func qldaDisputeResponseStatusLabel(raw: String?) -> String {
        guard let status = CrmQldaDisputeResponseStatus.fromRaw(raw) else { return "Chờ QLDA phản hồi" }
        return qldaDisputeResponseStatusLabel(status)
    }

    public static func qldaDisputeDecisionLabel(_ decision: CrmQldaDisputeDecision) -> String {
        switch decision {
        case .handled:
            return "Đã xử lý cập nhật"
        case .declined:
            return "Không đồng ý / Giữ nguyên"
        }
    }

    public static func recheckDisputeOutcomeLabel(_ outcome: CrmRecheckDisputeOutcome) -> String {
        switch outcome {
        case .confirmedForAdvisor:
            return "Đã xác nhận ghi công cho tư vấn viên"
        case .closedNoConvert:
            return "Đã khép lại hồ sơ chăm sóc"
        case .stillPending:
            return "Vẫn đang chờ xử lý"
        }
    }

    public static func presetScopeLabel(_ scope: CrmPresetScope) -> String {
        switch scope {
        case .personal:
            return "Cá nhân"
        case .shared:
            return "Dùng chung"
        }
    }

    public static func notificationKindLabel(_ kind: CrmNotificationKind) -> String {
        switch kind {
        case .projectAppointment:
            return "Lịch hẹn phỏng vấn dự án"
        case .projectHandoff:
            return "Hồ sơ bàn giao dự án"
        case .projectHandoffRejected:
            return "Phiếu bàn giao bị từ chối"
        case .intakeMismatchAlert:
            return "Cảnh báo sai lệch tiếp nhận"
        case .attributionDisputeOpened:
            return "Khiếu nại ghi công mới"
        case .attributionDisputeResolved:
            return "Kết quả xử lý khiếu nại"
        }
    }

    public static func notificationKindLabel(raw: String?) -> String {
        guard let kind = CrmNotificationKind.fromRaw(raw) else { return "Thông báo CRM" }
        return notificationKindLabel(kind)
    }

    public static func intakeConfirmationStatusLabel(raw: String?) -> String {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "CONFIRMED":
            return "Đã xác nhận tiếp nhận"
        case "PENDING":
            return "Chờ xác nhận đầu vào"
        case "REJECTED":
            return "Từ chối tiếp nhận"
        default:
            return "Chưa xác nhận"
        }
    }

    public static func chatSenderLabel(raw: String?) -> String {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "INBOUND_CUSTOMER":
            return "Ứng viên"
        case "OUTBOUND_AGENT":
            return "Chuyên viên tư vấn"
        case "OUTBOUND_BOT":
            return "Trợ lý tự động"
        case "OUTBOUND_ZNS":
            return "Tin nhắn ZNS"
        default:
            return "Hệ thống"
        }
    }

    public static func formatMatchConfidenceNote(_ rawNote: String?) -> String? {
        guard let trimmed = rawNote?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("opened via ") && lower.hasSuffix(" appointment") {
            return "Mở bảo hộ theo lịch hẹn phỏng vấn"
        }
        switch trimmed {
        case "Approved via attribution dispute":
            return "Đã duyệt theo khiếu nại ghi công"
        case "Linked directly via Tier 1 worker_id":
            return "Bàn giao trực tiếp theo hồ sơ NLĐ (CCCD 12 số)"
        case "Tier 1 auto-matched by worker_id":
            return "Tự động khớp theo hồ sơ NLĐ và nguồn tuyển"
        case "Tier 2 auto-matched by unique handoff phone":
            return "Tự động khớp theo số điện thoại lịch hẹn phỏng vấn"
        case "Tier 1 matched PENDING intake entry":
            return "Đã khớp đợt làm việc chờ xác nhận đầu vào"
        case "Tier 2 matched PENDING intake entry by unique handoff phone":
            return "Đã khớp số điện thoại với đợt làm việc chờ xác nhận đầu vào"
        case "Shared phone detected; requires manager reconciliation":
            return "Số điện thoại dùng chung nhiều hồ sơ — cần Quản lý đối soát"
        case "Multiple active contacts matched phone; requires manager reconciliation":
            return "Trùng số điện thoại trên nhiều hồ sơ đang mở — cần Quản lý đối soát"
        case "Name + project + appointment matched (different phone); requires manager reconciliation":
            return "Trùng họ tên, dự án và lịch hẹn nhưng khác số điện thoại — cần Quản lý đối soát"
        case "SUPERSEDED_BY_DISPUTE_APPROVAL":
            return "Đã khép lại theo quyết định duyệt khiếu nại ghi công"
        case "AUTO_CLEARED_ENTRY_VOIDED":
            return "Tự động đóng do đợt làm việc đã rút hoặc hủy"
        default:
            let disputePrefix = "Reattributed to claimant via dispute:"
            if trimmed.hasPrefix(disputePrefix) {
                let suffix = String(trimmed.dropFirst(disputePrefix.count))
                return "Đã chuyển ghi công theo khiếu nại được duyệt:\(suffix)"
            }
            return trimmed
        }
    }

    public static func errorMessage(forCode rawCode: String?, fallback: String? = nil) -> String {
        let code = rawCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let code, let crmSpecific = crmErrorMessagesVi[code] {
            return crmSpecific
        }
        if let code, let globalMapped = BackendHttpClient.codeMessagesVi[code] {
            return globalMapped
        }
        if let fallback = fallback?.trimmingCharacters(in: .whitespacesAndNewlines), !fallback.isEmpty {
            return fallback
        }
        return "Không thể hoàn tất thao tác CRM. Vui lòng thử lại."
    }

    private static let crmErrorMessagesVi: [String: String] = [
        "CRM_SELF_CLAIM_DISABLED": "Chính sách hiện tại đang tắt tự nhận hồ sơ từ Kho chung.",
        "CRM_SELF_RECLAIM_FORBIDDEN": "Bạn vừa trả hoặc bị thu hồi hồ sơ này về Kho chung nên không thể tự nhận lại. Vui lòng để chuyên viên khác chăm sóc hoặc nhờ Quản lý phân công.",
        "CONVERSION_NOT_FOUND": "Không tìm thấy phiếu bàn giao chuyển đổi.",
        "APPOINTMENT_NOT_FOUND": "Không tìm thấy lịch hẹn tương ứng.",
        "PRESET_NOT_FOUND": "Không tìm thấy bộ lọc đã lưu.",
        "CAMPAIGN_NOT_FOUND": "Không tìm thấy đợt tuyển tương ứng.",
        "TAG_NOT_FOUND": "Không tìm thấy nhãn phân loại tương ứng.",
        "WORKER_NOT_FOUND": "Không tìm thấy hồ sơ người lao động.",
        "ENTRY_NOT_FOUND": "Không tìm thấy hồ sơ dự án tương ứng.",
        "CYCLE_ALREADY_CLOSED": "Hồ sơ chăm sóc này đã khép lại.",
        "CYCLE_MUST_BE_ASSIGNED": "Vui lòng nhận chăm sóc hồ sơ trước khi thực hiện thao tác này.",
        "CONVERSION_NOT_PENDING_RECONCILE": "Bản ghi này không còn ở trạng thái Chờ đối soát.",
        "ENTRY_ALREADY_CONFIRMED": "Hồ sơ dự án này đã được xác nhận ghi công trước đó.",
        "ENTRY_NOT_ELIGIBLE": "Hồ sơ dự án không đủ điều kiện khiếu nại (chưa gửi hoặc đã hủy).",
        "DISPUTE_ALREADY_OPEN": "Bạn đã có một khiếu nại đang chờ duyệt cho hồ sơ này.",
        "DISPUTE_NOT_OPEN": "Khiếu nại này đã được xử lý trước đó.",
        "CRM_TARGET_USER_INVALID": "Nhân sự phụ trách được chọn không hợp lệ hoặc đang bị vô hiệu hóa.",
        "WORKER_CCCD_12_INVALID": "Số CCCD phải gồm đúng 12 chữ số hợp lệ.",
        "WORKER_DISPLAY_NAME_INVALID": "Vui lòng nhập họ tên người lao động hợp lệ.",
        "CONTACT_ALREADY_LINKED_TO_OTHER_WORKER": "Ứng viên này đã gắn với một hồ sơ NLĐ khác.",
        "WORKER_ALREADY_LINKED_TO_OTHER_CONTACT": "Hồ sơ NLĐ này đã gắn với một ứng viên CRM khác.",
        "CRM_UNAVAILABLE": "Dịch vụ CRM tạm thời gián đoạn. Vui lòng thử lại sau."
    ]

    /// Exhaustive list of all user-facing Vietnamese labels for automated copy-hygiene checks.
    public static var allUserFacingLabels: [String] {
        var labels: [String] = [
            crmUnavailableOnHostMessage,
            dncBadgeLabel,
            reappliedAfterDncLabel,
            newInboundTouchLabel,
            stopCareProposedBadgeLabel,
            stopCareArchivedBadgeLabel,
            adsLockedBadgeLabel,
            phoneMaskedLabel,
            mismatchAlertLabel,
            projectMismatchLabel,
            sourceMismatchLabel,
            disputeOpenLabel,
            bodReadOnlyBannerLabel
        ]
        labels.append(contentsOf: CrmRoleCode.allCases.map { roleLabel($0) })
        labels.append(contentsOf: CrmStage.allCases.map { stageLabel($0) })
        labels.append(contentsOf: CrmQueueState.allCases.map { queueStateLabel($0) })
        labels.append(contentsOf: CrmListQueueStateFilter.allCases.map { listQueueStateFilterLabel($0) })
        labels.append(contentsOf: CrmPoolView.allCases.map { poolViewLabel($0) })
        labels.append(contentsOf: CrmPoolBucket.allCases.map { poolBucketLabel($0) })
        labels.append(contentsOf: CrmOffboardingOriginKind.allCases.map { offboardingOriginLabel($0) })
        labels.append(contentsOf: CrmAssignmentOrigin.allCases.map { assignmentOriginLabel($0) })
        labels.append(contentsOf: CrmSourceChannel.allCases.map { sourceChannelLabel($0) })
        labels.append(contentsOf: CrmAttemptChannel.allCases.map { attemptChannelLabel($0) })
        labels.append(contentsOf: CrmAttemptDirection.allCases.map { attemptDirectionLabel($0) })
        labels.append(contentsOf: CrmAttemptOutcome.allCases.map { attemptOutcomeLabel($0) })
        labels.append(contentsOf: CrmAppointmentKind.allCases.map { appointmentKindLabel($0) })
        labels.append(contentsOf: CrmAppointmentStatus.allCases.map { appointmentStatusLabel($0) })
        labels.append(contentsOf: CrmScheduleFilter.allCases.map { scheduleFilterLabel($0) })
        labels.append(contentsOf: CrmStopCareReasonCode.allCases.map { stopCareReasonLabel($0) })
        labels.append(contentsOf: CrmStopCareAction.allCases.map { stopCareActionLabel($0) })
        labels.append(contentsOf: CrmConversionStatus.allCases.map { conversionStatusLabel($0) })
        labels.append(contentsOf: CrmMatchTier.allCases.map { matchTierLabel($0) })
        labels.append(contentsOf: CrmAttributionDisputeStatus.allCases.map { disputeStatusLabel($0) })
        labels.append(contentsOf: CrmDisputeStatusFilter.allCases.map { disputeStatusFilterLabel($0) })
        labels.append(contentsOf: CrmDisputeResolveDecision.allCases.map { disputeResolveDecisionLabel($0) })
        labels.append(contentsOf: CrmQldaDisputeResponseStatus.allCases.map { qldaDisputeResponseStatusLabel($0) })
        labels.append(contentsOf: CrmQldaDisputeDecision.allCases.map { qldaDisputeDecisionLabel($0) })
        labels.append(contentsOf: CrmRecheckDisputeOutcome.allCases.map { recheckDisputeOutcomeLabel($0) })
        labels.append(contentsOf: CrmPresetScope.allCases.map { presetScopeLabel($0) })
        labels.append(contentsOf: CrmNotificationKind.allCases.map { notificationKindLabel($0) })
        labels.append(contentsOf: crmErrorMessagesVi.values)
        return labels
    }
}

// MARK: - 3. CRM Wire DTOs

public struct CrmBranchRef: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { branchId }
    public let branchId: String
    public let branchCode: String
    public let displayName: String

    public init(branchId: String, branchCode: String = "", displayName: String = "") {
        self.branchId = branchId
        self.branchCode = branchCode
        self.displayName = displayName.isEmpty ? branchId : displayName
    }
}

public struct CrmAccessContext: Equatable, Sendable {
    public let canAccess: Bool
    public let isFullAdmin: Bool
    public let roles: [CrmRoleCode]
    public let canOperateLeads: Bool
    public let canSelfClaimQueue: Bool
    public let canManageCrm: Bool
    public let canResolveDisputes: Bool
    public let canAdminCrm: Bool
    public let canViewBodAnalytics: Bool
    public let isBranchScopedManager: Bool
    public let managedBranchIds: [String]
    public let managedBranches: [CrmBranchRef]
    public let actorPersonId: String?

    /// BI PR #162: Compact Branch Leader badge label for CRM Hub header.
    public var branchLeaderBadgeText: String? {
        guard isBranchScopedManager else { return nil }
        let names = managedBranches
            .map { $0.displayName.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !names.isEmpty {
            return "CRM Leader · Chi nhánh \(names.joined(separator: ", "))"
        }
        let ids = managedBranchIds
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !ids.isEmpty {
            return "CRM Leader · Chi nhánh \(ids.joined(separator: ", "))"
        }
        return "CRM Leader · Theo chi nhánh"
    }

    /// Pure BOD viewer: analytics-only, zero operational lead/manage/admin/dispute capabilities.
    public var isPureBodViewer: Bool {
        canViewBodAnalytics
            && !canOperateLeads
            && !canManageCrm
            && !canAdminCrm
            && !canResolveDisputes
    }

    /// Operational CRM Agent without Manager/Admin privileges (forces `pool_view=MINE`, hides vendor source metadata, strips DNC/CLOSE).
    public var isAgentOnly: Bool {
        canOperateLeads && !canManageCrm && !canAdminCrm && !isFullAdmin
    }

    public var isManagerOrAdmin: Bool {
        canManageCrm || canAdminCrm || isFullAdmin
    }

    public var canAccessOperationalLeads: Bool {
        canOperateLeads || isManagerOrAdmin
    }

    public var hasDisputeResolverAccess: Bool {
        canResolveDisputes || canManageCrm || canAdminCrm || isFullAdmin
    }

    public static let denied = CrmAccessContext(
        canAccess: false,
        isFullAdmin: false,
        roles: [],
        canOperateLeads: false,
        canSelfClaimQueue: false,
        canManageCrm: false,
        canResolveDisputes: false,
        canAdminCrm: false,
        canViewBodAnalytics: false,
        isBranchScopedManager: false,
        managedBranchIds: [],
        managedBranches: [],
        actorPersonId: nil
    )

    public init(
        canAccess: Bool = false,
        isFullAdmin: Bool = false,
        roles: [CrmRoleCode] = [],
        canOperateLeads: Bool = false,
        canSelfClaimQueue: Bool = false,
        canManageCrm: Bool = false,
        canResolveDisputes: Bool = false,
        canAdminCrm: Bool = false,
        canViewBodAnalytics: Bool = false,
        isBranchScopedManager: Bool = false,
        managedBranchIds: [String] = [],
        managedBranches: [CrmBranchRef] = [],
        actorPersonId: String? = nil
    ) {
        self.canAccess = canAccess
        self.isFullAdmin = isFullAdmin
        self.roles = roles
        self.canOperateLeads = canOperateLeads
        self.canSelfClaimQueue = canSelfClaimQueue
        self.canManageCrm = canManageCrm
        self.canResolveDisputes = canResolveDisputes
        self.canAdminCrm = canAdminCrm
        self.canViewBodAnalytics = canViewBodAnalytics
        self.isBranchScopedManager = isBranchScopedManager
        self.managedBranchIds = managedBranchIds
        self.managedBranches = managedBranches
        self.actorPersonId = actorPersonId
    }
}

public struct CrmTagRef: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { tagId }
    public let tagId: String
    public let code: String
    public let label: String
    public let colorKey: CrmTagColorKey
    public let stageHint: CrmStage?

    public init(
        tagId: String,
        code: String = "",
        label: String,
        colorKey: CrmTagColorKey = .slate,
        stageHint: CrmStage? = nil
    ) {
        self.tagId = tagId
        self.code = code
        self.label = label
        self.colorKey = colorKey
        self.stageHint = stageHint
    }
}

public struct CrmCatalogTag: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { tagId }
    public let tagId: String
    public let code: String
    public let label: String
    public let colorKey: CrmTagColorKey
    public let stageHint: CrmStage?
    public let sortOrder: Int
    public let isSystemSeed: Bool
    public let active: Bool

    public var asTagRef: CrmTagRef {
        CrmTagRef(tagId: tagId, code: code, label: label, colorKey: colorKey, stageHint: stageHint)
    }

    public init(
        tagId: String,
        code: String = "",
        label: String,
        colorKey: CrmTagColorKey = .slate,
        stageHint: CrmStage? = nil,
        sortOrder: Int = 100,
        isSystemSeed: Bool = false,
        active: Bool = true
    ) {
        self.tagId = tagId
        self.code = code
        self.label = label
        self.colorKey = colorKey
        self.stageHint = stageHint
        self.sortOrder = sortOrder
        self.isSystemSeed = isSystemSeed
        self.active = active
    }
}

public struct CrmReferenceProject: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { projectId }
    public let projectId: String
    public let displayName: String
    public let active: Bool

    public init(projectId: String, displayName: String, active: Bool = true) {
        self.projectId = projectId
        self.displayName = displayName
        self.active = active
    }
}

public struct CrmReferenceIndustrialPark: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { industrialParkId }
    public let industrialParkId: String
    public let industrialParkCode: String?
    public let displayName: String
    public let provinceId: String?
    public let provinceName: String?
    public let active: Bool

    public init(
        industrialParkId: String,
        industrialParkCode: String? = nil,
        displayName: String,
        provinceId: String? = nil,
        provinceName: String? = nil,
        active: Bool = true
    ) {
        self.industrialParkId = industrialParkId
        self.industrialParkCode = industrialParkCode
        self.displayName = displayName
        self.provinceId = provinceId
        self.provinceName = provinceName
        self.active = active
    }
}

public struct CrmReferenceProvince: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { provinceId }
    public let provinceId: String
    public let provinceCode: String?
    public let displayName: String
    public let active: Bool

    public init(
        provinceId: String,
        provinceCode: String? = nil,
        displayName: String,
        active: Bool = true
    ) {
        self.provinceId = provinceId
        self.provinceCode = provinceCode
        self.displayName = displayName
        self.active = active
    }
}

public struct CrmCampaignItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { campaignId }
    public let campaignId: String
    public let code: String
    public let name: String
    public let channelHint: CrmSourceChannel?
    public let targetProjectId: String?
    public let targetIndustrialParkId: String?
    public let active: Bool
    public let version: Int
    public let updatedAt: String?

    public init(
        campaignId: String,
        code: String = "",
        name: String,
        channelHint: CrmSourceChannel? = nil,
        targetProjectId: String? = nil,
        targetIndustrialParkId: String? = nil,
        active: Bool = true,
        version: Int = 1,
        updatedAt: String? = nil
    ) {
        self.campaignId = campaignId
        self.code = code
        self.name = name
        self.channelHint = channelHint
        self.targetProjectId = targetProjectId
        self.targetIndustrialParkId = targetIndustrialParkId
        self.active = active
        self.version = version
        self.updatedAt = updatedAt
    }
}

public struct CrmAssignee: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { appUserId }
    public let appUserId: String
    public let displayName: String
    public let roles: [CrmRoleCode]

    public init(appUserId: String, displayName: String, roles: [CrmRoleCode] = []) {
        self.appUserId = appUserId
        self.displayName = displayName
        self.roles = roles
    }
}

public struct CrmCatalogBranch: Identifiable, Equatable, Hashable, Sendable, Codable {
    public var id: String { branchId }
    public let branchId: String
    public let branchCode: String
    public let displayName: String

    public var pickerLabel: String {
        let code = branchCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = name.isEmpty ? branchId : name
        return code.isEmpty ? base : "\(base) (\(code))"
    }

    private enum CodingKeys: String, CodingKey {
        case branchId = "branch_id"
        case branchCode = "branch_code"
        case displayName = "display_name"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decodeIfPresent(String.self, forKey: .branchId) ?? ""
        let code = try c.decodeIfPresent(String.self, forKey: .branchCode) ?? ""
        let name = try c.decodeIfPresent(String.self, forKey: .displayName) ?? id
        self.init(branchId: id, branchCode: code, displayName: name)
    }

    public init(branchId: String, branchCode: String = "", displayName: String = "") {
        self.branchId = branchId
        self.branchCode = branchCode
        self.displayName = displayName.isEmpty ? branchId : displayName
    }
}

public struct CrmCatalogChannel: Identifiable, Equatable, Hashable, Sendable, Codable {
    public var id: String { channelAccountId }
    public let channelAccountId: String
    public let displayName: String
    public let branchCode: String?
    public let channelKind: String?
    public let active: Bool

    public var pickerLabel: String {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = name.isEmpty ? channelAccountId : name
        if let code = branchCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            return "\(base) · \(code)"
        }
        return base
    }

    private enum CodingKeys: String, CodingKey {
        case channelAccountId = "channel_account_id"
        case displayName = "display_name"
        case branchCode = "branch_code"
        case channelKind = "channel_kind"
        case active
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decodeIfPresent(String.self, forKey: .channelAccountId) ?? ""
        let name = try c.decodeIfPresent(String.self, forKey: .displayName) ?? id
        let code = try c.decodeIfPresent(String.self, forKey: .branchCode)
        let kind = try c.decodeIfPresent(String.self, forKey: .channelKind)
        let active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? true
        self.init(
            channelAccountId: id,
            displayName: name,
            branchCode: code,
            channelKind: kind,
            active: active
        )
    }

    public init(
        channelAccountId: String,
        displayName: String = "",
        branchCode: String? = nil,
        channelKind: String? = nil,
        active: Bool = true
    ) {
        self.channelAccountId = channelAccountId
        self.displayName = displayName.isEmpty ? channelAccountId : displayName
        let cleanCode = branchCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.branchCode = (cleanCode?.isEmpty == false) ? cleanCode : nil
        let cleanKind = channelKind?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.channelKind = (cleanKind?.isEmpty == false) ? cleanKind : nil
        self.active = active
    }
}

public struct CrmCatalogs: Equatable, Sendable {
    public let projects: [CrmReferenceProject]
    public let industrialParks: [CrmReferenceIndustrialPark]
    public let provinces: [CrmReferenceProvince]
    public let activeCampaigns: [CrmCampaignItem]
    public let tags: [CrmCatalogTag]
    public let crmAssignees: [CrmAssignee]
    public let branches: [CrmCatalogBranch]
    public let channels: [CrmCatalogChannel]

    public static let empty = CrmCatalogs()

    public init(
        projects: [CrmReferenceProject] = [],
        industrialParks: [CrmReferenceIndustrialPark] = [],
        provinces: [CrmReferenceProvince] = [],
        activeCampaigns: [CrmCampaignItem] = [],
        tags: [CrmCatalogTag] = [],
        crmAssignees: [CrmAssignee] = [],
        branches: [CrmCatalogBranch] = [],
        channels: [CrmCatalogChannel] = []
    ) {
        self.projects = projects
        self.industrialParks = industrialParks
        self.provinces = provinces
        self.activeCampaigns = activeCampaigns
        self.tags = tags
        self.crmAssignees = crmAssignees
        self.branches = branches
        self.channels = channels
    }
}

public struct CrmLinkedWorkerProfile: Equatable, Hashable, Sendable {
    public let workerId: String
    public let workerCode: String?
    public let hasCccd12: Bool
    public let nationalId12: String?
    public let displayName: String?
    public let dateOfBirth: String?
    public let gender: String?
    public let address: String?

    public init(
        workerId: String,
        workerCode: String? = nil,
        hasCccd12: Bool = false,
        nationalId12: String? = nil,
        displayName: String? = nil,
        dateOfBirth: String? = nil,
        gender: String? = nil,
        address: String? = nil
    ) {
        self.workerId = workerId
        self.workerCode = workerCode
        self.hasCccd12 = hasCccd12
        self.nationalId12 = nationalId12
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.gender = gender
        self.address = address
    }
}

public struct CrmCycleIntakeStatus: Equatable, Hashable, Sendable {
    public let conversionId: String
    public let conversionStatus: CrmConversionStatus
    public let matchTier: CrmMatchTier
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let advisorAppUserId: String?
    public let advisorDisplayName: String?
    public let advisorRecruiterId: String?
    public let handoffNote: String?
    public let candidateEntryId: String?
    public let actualEmployeeCode: String?
    public let actualProjectId: String?
    public let actualProjectName: String?
    public let actualProviderType: String?
    public let actualRecruiterId: String?
    public let actualRecruiterName: String?
    public let intakeConfirmationStatus: String?
    public let firstWorkDate: String?
    public let projectMismatch: Bool
    public let sourceMismatch: Bool
    public let hasMismatch: Bool
    public let matchConfidenceNote: String?
    public let openDisputeId: String?
    public let openDisputeQldaStatus: CrmQldaDisputeResponseStatus?
    public let openDisputeQldaNote: String?
    public let openDisputeQldaResponderName: String?
    public let canAcknowledgeOrDispute: Bool

    public var hasOpenDispute: Bool {
        guard let openDisputeId else { return false }
        return !openDisputeId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var matchConfidenceNoteVi: String? {
        CrmLabels.formatMatchConfidenceNote(matchConfidenceNote)
    }

    public var intakeConfirmationStatusVi: String {
        CrmLabels.intakeConfirmationStatusLabel(raw: intakeConfirmationStatus)
    }

    public init(
        conversionId: String,
        conversionStatus: CrmConversionStatus = .waitingEntry,
        matchTier: CrmMatchTier = .tier1WorkerId,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        advisorAppUserId: String? = nil,
        advisorDisplayName: String? = nil,
        advisorRecruiterId: String? = nil,
        handoffNote: String? = nil,
        candidateEntryId: String? = nil,
        actualEmployeeCode: String? = nil,
        actualProjectId: String? = nil,
        actualProjectName: String? = nil,
        actualProviderType: String? = nil,
        actualRecruiterId: String? = nil,
        actualRecruiterName: String? = nil,
        intakeConfirmationStatus: String? = nil,
        firstWorkDate: String? = nil,
        projectMismatch: Bool = false,
        sourceMismatch: Bool = false,
        hasMismatch: Bool = false,
        matchConfidenceNote: String? = nil,
        openDisputeId: String? = nil,
        openDisputeQldaStatus: CrmQldaDisputeResponseStatus? = nil,
        openDisputeQldaNote: String? = nil,
        openDisputeQldaResponderName: String? = nil,
        canAcknowledgeOrDispute: Bool = false
    ) {
        self.conversionId = conversionId
        self.conversionStatus = conversionStatus
        self.matchTier = matchTier
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.advisorAppUserId = advisorAppUserId
        self.advisorDisplayName = advisorDisplayName
        self.advisorRecruiterId = advisorRecruiterId
        self.handoffNote = handoffNote
        self.candidateEntryId = candidateEntryId
        self.actualEmployeeCode = actualEmployeeCode
        self.actualProjectId = actualProjectId
        self.actualProjectName = actualProjectName
        self.actualProviderType = actualProviderType
        self.actualRecruiterId = actualRecruiterId
        self.actualRecruiterName = actualRecruiterName
        self.intakeConfirmationStatus = intakeConfirmationStatus
        self.firstWorkDate = firstWorkDate
        self.projectMismatch = projectMismatch
        self.sourceMismatch = sourceMismatch
        self.hasMismatch = hasMismatch
        self.matchConfidenceNote = matchConfidenceNote
        self.openDisputeId = openDisputeId
        self.openDisputeQldaStatus = openDisputeQldaStatus
        self.openDisputeQldaNote = openDisputeQldaNote
        self.openDisputeQldaResponderName = openDisputeQldaResponderName
        self.canAcknowledgeOrDispute = canAcknowledgeOrDispute
    }
}

public struct CrmPagination: Equatable, Hashable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let totalCount: Int
    public let totalPages: Int

    public init(page: Int = 1, pageSize: Int = 20, totalCount: Int = 0, totalPages: Int = 0) {
        self.page = page
        self.pageSize = pageSize
        self.totalCount = totalCount
        self.totalPages = totalPages
    }
}

public struct CrmPoolCounts: Equatable, Hashable, Sendable {
    public let commonPoolQueued: Int
    public let generalQueued: Int
    public let vendorOffboardingQueued: Int
    public let assignedActive: Int
    public let stopCareProposedCount: Int
    public let stopCareArchived: Int

    public init(
        commonPoolQueued: Int = 0,
        generalQueued: Int = 0,
        vendorOffboardingQueued: Int = 0,
        assignedActive: Int = 0,
        stopCareProposedCount: Int = 0,
        stopCareArchived: Int = 0
    ) {
        self.commonPoolQueued = commonPoolQueued
        self.generalQueued = generalQueued
        self.vendorOffboardingQueued = vendorOffboardingQueued
        self.assignedActive = assignedActive
        self.stopCareProposedCount = stopCareProposedCount
        self.stopCareArchived = stopCareArchived
    }
}

public struct CrmCareCycleItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { careCycleId }
    public let careCycleId: String
    public let contactId: String
    public let fullName: String
    public let primaryPhone: String?
    public let phoneMasked: Bool
    public let doNotContact: Bool
    public let workerId: String?
    public let workerCode: String?
    public let queueState: CrmQueueState
    public let stage: CrmStage
    public let assignedAppUserId: String?
    public let assignedDisplayName: String?
    public let assignedPersonId: String?
    public let assignedAt: String?
    public let assignmentOrigin: CrmAssignmentOrigin?
    public let priorityReclaimDueAt: String?
    public let previousAssignedAppUserId: String?
    public let lastReclaimReason: String?
    public let reclaimedToPoolCount: Int
    public let firstAttemptAt: String?
    public let lastAttemptAt: String?
    public let lastMeaningfulTouchAt: String?
    public let lastOutcomeCode: String?
    public let nextActionDueAt: String?
    public let latestAppointmentKind: CrmAppointmentKind?
    public let latestAppointmentStatus: CrmAppointmentStatus?
    public let latestAppointmentAt: String?
    public let latestSourceChannel: CrmSourceChannel?
    public let latestSourceAt: String?
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let targetIndustrialParkId: String?
    public let targetIndustrialParkName: String?
    public let targetBriefId: String?
    public let hasNewInboundTouch: Bool
    public let reappliedAfterDnc: Bool
    public let closeReasonCode: String?
    public let closedAt: String?
    public let offboardingOriginKind: CrmOffboardingOriginKind?
    public let offboardingPartnerName: String?
    public let offboardingLastProjectId: String?
    public let offboardingLastProjectName: String?
    public let offboardingLastOffDate: String?
    public let daysSinceOff: Int?
    public let offboardingLeaveReason: String?
    public let stopCareProposedAt: String?
    public let stopCareProposedByAppUserId: String?
    public let stopCareProposedByDisplayName: String?
    public let stopCareProposedReasonCode: CrmStopCareReasonCode?
    public let stopCareProposedNote: String?
    public let archivedToStopCare: Bool
    public let stopCareAt: String?
    public let stopCareByAppUserId: String?
    public let stopCareByDisplayName: String?
    public let stopCareReasonCode: CrmStopCareReasonCode?
    public let stopCareNote: String?
    public let linkedWorkerProfile: CrmLinkedWorkerProfile?
    public let intakeStatus: CrmCycleIntakeStatus?
    /// Forward-compatibility flag for PR #104 Ads Lock (`is_ads_locked`, default `false`).
    public let isAdsLocked: Bool
    // Multi-Fanpage / Source Branch & Ads Attribution fields (PR #139 / PR #140)
    public let sourceChannelAccountId: String?
    public let sourceChannelName: String?
    public let sourceExternalAccountId: String?
    public let sourceBranchId: String?
    public let sourceBranchCode: String?
    public let sourceBranchName: String?
    public let unconfiguredFacebookPage: Bool
    public let latestEntryType: String?
    public let latestAdId: String?
    public let latestAdName: String?
    public let latestFbCampaignName: String?
    public let tags: [CrmTagRef]
    public let version: Int
    public let createdAt: String

    public var fanpageBranchBadgeText: String? {
        let parts = [sourceChannelName, sourceBranchName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    public var adsSummary: CrmAdsSummary {
        formatCrmAdsSummary(
            entryType: latestEntryType,
            fbCampaignName: latestFbCampaignName,
            adName: latestAdName,
            adId: latestAdId
        )
    }

    /// Entry-type chip on Lead List (strictly omits `ORGANIC_INBOX`).
    public var leadListEntryTypeChipLabel: String? {
        let normalized = latestEntryType?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if normalized == "ORGANIC_INBOX" {
            return nil
        }
        return adsSummary.entryTypeLabel
    }

    public var hasMismatch: Bool { intakeStatus?.hasMismatch ?? false }
    public var hasOpenDispute: Bool { intakeStatus?.hasOpenDispute ?? false }
    public var hasStopCareProposal: Bool {
        guard let stopCareProposedAt else { return false }
        return !stopCareProposedAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var lastOutcomeLabelVi: String? {
        guard let lastOutcomeCode, !lastOutcomeCode.isEmpty else { return nil }
        return CrmLabels.attemptOutcomeLabel(raw: lastOutcomeCode)
    }

    public func canQuickMoveStage(canManageCrm: Bool) -> Bool {
        CrmContract.canQuickMoveCycleStage(
            canManageCrm: canManageCrm,
            queueState: queueState,
            phoneMasked: phoneMasked,
            stage: stage
        )
    }

    public func canMutateTags(canManageCrm: Bool) -> Bool {
        CrmContract.canMutateCycleTags(
            canManageCrm: canManageCrm,
            queueState: queueState,
            phoneMasked: phoneMasked
        )
    }

    /// Strips vendor offboarding source metadata when `isAgentOnly == true`.
    public func sanitizedForRole(isAgentOnly: Bool) -> CrmCareCycleItem {
        guard isAgentOnly else { return self }
        let hiddenVendor = (offboardingOriginKind == .vendor)
        guard hiddenVendor || offboardingPartnerName != nil else { return self }
        return CrmCareCycleItem(
            careCycleId: careCycleId,
            contactId: contactId,
            fullName: fullName,
            primaryPhone: primaryPhone,
            phoneMasked: phoneMasked,
            doNotContact: doNotContact,
            workerId: workerId,
            workerCode: workerCode,
            queueState: queueState,
            stage: stage,
            assignedAppUserId: assignedAppUserId,
            assignedDisplayName: assignedDisplayName,
            assignedPersonId: assignedPersonId,
            assignedAt: assignedAt,
            assignmentOrigin: assignmentOrigin,
            priorityReclaimDueAt: priorityReclaimDueAt,
            previousAssignedAppUserId: previousAssignedAppUserId,
            lastReclaimReason: lastReclaimReason,
            reclaimedToPoolCount: reclaimedToPoolCount,
            firstAttemptAt: firstAttemptAt,
            lastAttemptAt: lastAttemptAt,
            lastMeaningfulTouchAt: lastMeaningfulTouchAt,
            lastOutcomeCode: lastOutcomeCode,
            nextActionDueAt: nextActionDueAt,
            latestAppointmentKind: latestAppointmentKind,
            latestAppointmentStatus: latestAppointmentStatus,
            latestAppointmentAt: latestAppointmentAt,
            latestSourceChannel: latestSourceChannel,
            latestSourceAt: latestSourceAt,
            targetProjectId: targetProjectId,
            targetProjectName: targetProjectName,
            targetIndustrialParkId: targetIndustrialParkId,
            targetIndustrialParkName: targetIndustrialParkName,
            targetBriefId: targetBriefId,
            hasNewInboundTouch: hasNewInboundTouch,
            reappliedAfterDnc: reappliedAfterDnc,
            closeReasonCode: closeReasonCode,
            closedAt: closedAt,
            offboardingOriginKind: hiddenVendor ? nil : offboardingOriginKind,
            offboardingPartnerName: nil,
            offboardingLastProjectId: offboardingLastProjectId,
            offboardingLastProjectName: offboardingLastProjectName,
            offboardingLastOffDate: offboardingLastOffDate,
            daysSinceOff: daysSinceOff,
            offboardingLeaveReason: offboardingLeaveReason,
            stopCareProposedAt: stopCareProposedAt,
            stopCareProposedByAppUserId: stopCareProposedByAppUserId,
            stopCareProposedByDisplayName: stopCareProposedByDisplayName,
            stopCareProposedReasonCode: stopCareProposedReasonCode,
            stopCareProposedNote: stopCareProposedNote,
            archivedToStopCare: archivedToStopCare,
            stopCareAt: stopCareAt,
            stopCareByAppUserId: stopCareByAppUserId,
            stopCareByDisplayName: stopCareByDisplayName,
            stopCareReasonCode: stopCareReasonCode,
            stopCareNote: stopCareNote,
            linkedWorkerProfile: linkedWorkerProfile,
            intakeStatus: intakeStatus,
            isAdsLocked: isAdsLocked,
            tags: tags,
            version: version,
            createdAt: createdAt,
            sourceChannelAccountId: sourceChannelAccountId,
            sourceChannelName: sourceChannelName,
            sourceExternalAccountId: sourceExternalAccountId,
            sourceBranchId: sourceBranchId,
            sourceBranchCode: sourceBranchCode,
            sourceBranchName: sourceBranchName,
            unconfiguredFacebookPage: unconfiguredFacebookPage,
            latestEntryType: latestEntryType,
            latestAdId: latestAdId,
            latestAdName: latestAdName,
            latestFbCampaignName: latestFbCampaignName
        )
    }

    public init(
        careCycleId: String,
        contactId: String = "",
        fullName: String = "",
        primaryPhone: String? = nil,
        phoneMasked: Bool = false,
        doNotContact: Bool = false,
        workerId: String? = nil,
        workerCode: String? = nil,
        queueState: CrmQueueState = .assigned,
        stage: CrmStage = .new,
        assignedAppUserId: String? = nil,
        assignedDisplayName: String? = nil,
        assignedPersonId: String? = nil,
        assignedAt: String? = nil,
        assignmentOrigin: CrmAssignmentOrigin? = nil,
        priorityReclaimDueAt: String? = nil,
        previousAssignedAppUserId: String? = nil,
        lastReclaimReason: String? = nil,
        reclaimedToPoolCount: Int = 0,
        firstAttemptAt: String? = nil,
        lastAttemptAt: String? = nil,
        lastMeaningfulTouchAt: String? = nil,
        lastOutcomeCode: String? = nil,
        nextActionDueAt: String? = nil,
        latestAppointmentKind: CrmAppointmentKind? = nil,
        latestAppointmentStatus: CrmAppointmentStatus? = nil,
        latestAppointmentAt: String? = nil,
        latestSourceChannel: CrmSourceChannel? = nil,
        latestSourceAt: String? = nil,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        targetIndustrialParkId: String? = nil,
        targetIndustrialParkName: String? = nil,
        targetBriefId: String? = nil,
        hasNewInboundTouch: Bool = false,
        reappliedAfterDnc: Bool = false,
        closeReasonCode: String? = nil,
        closedAt: String? = nil,
        offboardingOriginKind: CrmOffboardingOriginKind? = nil,
        offboardingPartnerName: String? = nil,
        offboardingLastProjectId: String? = nil,
        offboardingLastProjectName: String? = nil,
        offboardingLastOffDate: String? = nil,
        daysSinceOff: Int? = nil,
        offboardingLeaveReason: String? = nil,
        stopCareProposedAt: String? = nil,
        stopCareProposedByAppUserId: String? = nil,
        stopCareProposedByDisplayName: String? = nil,
        stopCareProposedReasonCode: CrmStopCareReasonCode? = nil,
        stopCareProposedNote: String? = nil,
        archivedToStopCare: Bool = false,
        stopCareAt: String? = nil,
        stopCareByAppUserId: String? = nil,
        stopCareByDisplayName: String? = nil,
        stopCareReasonCode: CrmStopCareReasonCode? = nil,
        stopCareNote: String? = nil,
        linkedWorkerProfile: CrmLinkedWorkerProfile? = nil,
        intakeStatus: CrmCycleIntakeStatus? = nil,
        isAdsLocked: Bool = false,
        tags: [CrmTagRef] = [],
        version: Int = 1,
        createdAt: String = "",
        sourceChannelAccountId: String? = nil,
        sourceChannelName: String? = nil,
        sourceExternalAccountId: String? = nil,
        sourceBranchId: String? = nil,
        sourceBranchCode: String? = nil,
        sourceBranchName: String? = nil,
        unconfiguredFacebookPage: Bool = false,
        latestEntryType: String? = nil,
        latestAdId: String? = nil,
        latestAdName: String? = nil,
        latestFbCampaignName: String? = nil
    ) {
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.fullName = fullName
        self.primaryPhone = primaryPhone
        self.phoneMasked = phoneMasked
        self.doNotContact = doNotContact
        self.workerId = workerId
        self.workerCode = workerCode
        self.queueState = queueState
        self.stage = stage
        self.assignedAppUserId = assignedAppUserId
        self.assignedDisplayName = assignedDisplayName
        self.assignedPersonId = assignedPersonId
        self.assignedAt = assignedAt
        self.assignmentOrigin = assignmentOrigin
        self.priorityReclaimDueAt = priorityReclaimDueAt
        self.previousAssignedAppUserId = previousAssignedAppUserId
        self.lastReclaimReason = lastReclaimReason
        self.reclaimedToPoolCount = reclaimedToPoolCount
        self.firstAttemptAt = firstAttemptAt
        self.lastAttemptAt = lastAttemptAt
        self.lastMeaningfulTouchAt = lastMeaningfulTouchAt
        self.lastOutcomeCode = lastOutcomeCode
        self.nextActionDueAt = nextActionDueAt
        self.latestAppointmentKind = latestAppointmentKind
        self.latestAppointmentStatus = latestAppointmentStatus
        self.latestAppointmentAt = latestAppointmentAt
        self.latestSourceChannel = latestSourceChannel
        self.latestSourceAt = latestSourceAt
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.targetIndustrialParkId = targetIndustrialParkId
        self.targetIndustrialParkName = targetIndustrialParkName
        self.targetBriefId = targetBriefId
        self.hasNewInboundTouch = hasNewInboundTouch
        self.reappliedAfterDnc = reappliedAfterDnc
        self.closeReasonCode = closeReasonCode
        self.closedAt = closedAt
        self.offboardingOriginKind = offboardingOriginKind
        self.offboardingPartnerName = offboardingPartnerName
        self.offboardingLastProjectId = offboardingLastProjectId
        self.offboardingLastProjectName = offboardingLastProjectName
        self.offboardingLastOffDate = offboardingLastOffDate
        self.daysSinceOff = daysSinceOff
        self.offboardingLeaveReason = offboardingLeaveReason
        self.stopCareProposedAt = stopCareProposedAt
        self.stopCareProposedByAppUserId = stopCareProposedByAppUserId
        self.stopCareProposedByDisplayName = stopCareProposedByDisplayName
        self.stopCareProposedReasonCode = stopCareProposedReasonCode
        self.stopCareProposedNote = stopCareProposedNote
        self.archivedToStopCare = archivedToStopCare
        self.stopCareAt = stopCareAt
        self.stopCareByAppUserId = stopCareByAppUserId
        self.stopCareByDisplayName = stopCareByDisplayName
        self.stopCareReasonCode = stopCareReasonCode
        self.stopCareNote = stopCareNote
        self.linkedWorkerProfile = linkedWorkerProfile
        self.intakeStatus = intakeStatus
        self.isAdsLocked = isAdsLocked
        self.sourceChannelAccountId = sourceChannelAccountId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceChannelAccountId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceChannelName = sourceChannelName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceChannelName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceExternalAccountId = sourceExternalAccountId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceExternalAccountId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceBranchId = sourceBranchId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceBranchId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceBranchCode = sourceBranchCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceBranchCode?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceBranchName = sourceBranchName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceBranchName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.unconfiguredFacebookPage = unconfiguredFacebookPage
        self.latestEntryType = latestEntryType?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestEntryType?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.latestAdId = latestAdId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestAdId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.latestAdName = latestAdName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestAdName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.latestFbCampaignName = latestFbCampaignName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestFbCampaignName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.tags = tags
        self.version = version
        self.createdAt = createdAt
    }
}

public struct CrmLeadsPage: Equatable, Sendable {
    public let items: [CrmCareCycleItem]
    public let pagination: CrmPagination
    public let poolCounts: CrmPoolCounts?

    public init(
        items: [CrmCareCycleItem] = [],
        pagination: CrmPagination = CrmPagination(),
        poolCounts: CrmPoolCounts? = nil
    ) {
        self.items = items
        self.pagination = pagination
        self.poolCounts = poolCounts
    }
}

public struct CrmLeadsQuery: Equatable, Hashable, Sendable {
    public var queueState: CrmListQueueStateFilter?
    public var stage: CrmStage?
    public var sourceChannel: CrmSourceChannel?
    public var assignedAppUserId: String?
    public var targetProjectId: String?
    public var targetIndustrialParkId: String?
    public var campaignId: String?
    public var search: String?
    public var onlyOverdue: Bool
    public var onlyNewInbound: Bool
    public var onlyReappliedDnc: Bool
    public var page: Int
    public var pageSize: Int
    public var tagIds: [String]
    public var scheduleFilter: CrmScheduleFilter?
    public var poolBucket: CrmPoolBucket?
    public var poolView: CrmPoolView?
    public var offboardingOriginKind: CrmOffboardingOriginKind?
    public var minOffDays: Int?
    public var onlyWithPhone: Bool?
    public var onlyStopCareProposed: Bool
    public var stopCareReasonCode: CrmStopCareReasonCode?
    public var sourceBranchId: String?
    public var sourceChannelAccountId: String?

    public init(
        queueState: CrmListQueueStateFilter? = nil,
        stage: CrmStage? = nil,
        sourceChannel: CrmSourceChannel? = nil,
        assignedAppUserId: String? = nil,
        targetProjectId: String? = nil,
        targetIndustrialParkId: String? = nil,
        campaignId: String? = nil,
        search: String? = nil,
        onlyOverdue: Bool = false,
        onlyNewInbound: Bool = false,
        onlyReappliedDnc: Bool = false,
        page: Int = 1,
        pageSize: Int = 20,
        tagIds: [String] = [],
        scheduleFilter: CrmScheduleFilter? = nil,
        poolBucket: CrmPoolBucket? = nil,
        poolView: CrmPoolView? = nil,
        offboardingOriginKind: CrmOffboardingOriginKind? = nil,
        minOffDays: Int? = nil,
        onlyWithPhone: Bool? = nil,
        onlyStopCareProposed: Bool = false,
        stopCareReasonCode: CrmStopCareReasonCode? = nil,
        sourceBranchId: String? = nil,
        sourceChannelAccountId: String? = nil
    ) {
        self.queueState = queueState
        self.stage = stage
        self.sourceChannel = sourceChannel
        self.assignedAppUserId = assignedAppUserId
        self.targetProjectId = targetProjectId
        self.targetIndustrialParkId = targetIndustrialParkId
        self.campaignId = campaignId
        self.search = search
        self.onlyOverdue = onlyOverdue
        self.onlyNewInbound = onlyNewInbound
        self.onlyReappliedDnc = onlyReappliedDnc
        self.page = page
        self.pageSize = pageSize
        self.tagIds = tagIds
        self.scheduleFilter = scheduleFilter
        self.poolBucket = poolBucket
        self.poolView = poolView
        self.offboardingOriginKind = offboardingOriginKind
        self.minOffDays = minOffDays
        self.onlyWithPhone = onlyWithPhone
        self.onlyStopCareProposed = onlyStopCareProposed
        self.stopCareReasonCode = stopCareReasonCode
        self.sourceBranchId = sourceBranchId
        self.sourceChannelAccountId = sourceChannelAccountId
    }
}

public struct CrmPhoneCheckExisting: Equatable, Hashable, Sendable {
    public let exists: Bool
    public let isSharedPhone: Bool
    public let doNotContact: Bool
    public let openQueueState: CrmQueueState?
    public let isProtected: Bool
    public let assignedDisplayName: String?
    public let protectionExpiresAt: String?

    public init(
        exists: Bool = false,
        isSharedPhone: Bool = false,
        doNotContact: Bool = false,
        openQueueState: CrmQueueState? = nil,
        isProtected: Bool = false,
        assignedDisplayName: String? = nil,
        protectionExpiresAt: String? = nil
    ) {
        self.exists = exists
        self.isSharedPhone = isSharedPhone
        self.doNotContact = doNotContact
        self.openQueueState = openQueueState
        self.isProtected = isProtected
        self.assignedDisplayName = assignedDisplayName
        self.protectionExpiresAt = protectionExpiresAt
    }
}

public struct CrmPhoneCheckFormerWorker: Equatable, Hashable, Sendable {
    public let workerId: String
    public let workerCode: String?
    public let displayName: String
    public let currentStatus: String?
    public let lastProjectName: String?
    public let lastOffDate: String?
    public let daysSinceOff: Int?

    public init(
        workerId: String,
        workerCode: String? = nil,
        displayName: String = "",
        currentStatus: String? = nil,
        lastProjectName: String? = nil,
        lastOffDate: String? = nil,
        daysSinceOff: Int? = nil
    ) {
        self.workerId = workerId
        self.workerCode = workerCode
        self.displayName = displayName
        self.currentStatus = currentStatus
        self.lastProjectName = lastProjectName
        self.lastOffDate = lastOffDate
        self.daysSinceOff = daysSinceOff
    }
}

public struct CrmPhoneCheckResult: Equatable, Hashable, Sendable {
    public let phoneNormalized: String
    public let existingCrm: CrmPhoneCheckExisting?
    public let formerWorker: CrmPhoneCheckFormerWorker?

    public init(
        phoneNormalized: String,
        existingCrm: CrmPhoneCheckExisting? = nil,
        formerWorker: CrmPhoneCheckFormerWorker? = nil
    ) {
        self.phoneNormalized = phoneNormalized
        self.existingCrm = existingCrm
        self.formerWorker = formerWorker
    }
}

public struct CrmCreateLeadInput: Equatable, Hashable, Sendable {
    public var fullName: String
    public var phone: String
    public var sourceChannel: CrmSourceChannel
    public var campaignId: String?
    public var desiredProjectId: String?
    public var desiredIndustrialParkId: String?
    public var desiredProvinceId: String?
    public var areaText: String?
    public var demandNote: String?
    public var birthYear: Int?
    public var gender: String?
    public var assignToSelf: Bool
    public var isSharedPhone: Bool

    public init(
        fullName: String,
        phone: String,
        sourceChannel: CrmSourceChannel = .manual,
        campaignId: String? = nil,
        desiredProjectId: String? = nil,
        desiredIndustrialParkId: String? = nil,
        desiredProvinceId: String? = nil,
        areaText: String? = nil,
        demandNote: String? = nil,
        birthYear: Int? = nil,
        gender: String? = nil,
        assignToSelf: Bool = true,
        isSharedPhone: Bool = false
    ) {
        self.fullName = fullName
        self.phone = phone
        self.sourceChannel = sourceChannel
        self.campaignId = campaignId
        self.desiredProjectId = desiredProjectId
        self.desiredIndustrialParkId = desiredIndustrialParkId
        self.desiredProvinceId = desiredProvinceId
        self.areaText = areaText
        self.demandNote = demandNote
        self.birthYear = birthYear
        self.gender = gender
        self.assignToSelf = assignToSelf
        self.isSharedPhone = isSharedPhone
    }
}

public struct CrmCreateLeadResult: Equatable, Hashable, Sendable {
    public let careCycleId: String
    public let contactId: String
    public let leadSourceId: String?
    public let deduped: Bool
    public let replayed: Bool

    public init(
        careCycleId: String,
        contactId: String = "",
        leadSourceId: String? = nil,
        deduped: Bool = false,
        replayed: Bool = false
    ) {
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.leadSourceId = leadSourceId
        self.deduped = deduped
        self.replayed = replayed
    }
}

public struct CrmContactDetail: Equatable, Hashable, Sendable {
    public let contactId: String
    public let fullName: String
    public let birthYear: Int?
    public let gender: String?
    public let desiredProvinceId: String?
    public let desiredIndustrialParkId: String?
    public let desiredProjectId: String?
    public let areaText: String?
    public let demandNote: String?
    public let doNotContact: Bool
    public let dncReason: String?
    public let dncMarkedAt: String?
    public let workerId: String?
    public let workerCode: String?
    public let version: Int

    public init(
        contactId: String,
        fullName: String = "",
        birthYear: Int? = nil,
        gender: String? = nil,
        desiredProvinceId: String? = nil,
        desiredIndustrialParkId: String? = nil,
        desiredProjectId: String? = nil,
        areaText: String? = nil,
        demandNote: String? = nil,
        doNotContact: Bool = false,
        dncReason: String? = nil,
        dncMarkedAt: String? = nil,
        workerId: String? = nil,
        workerCode: String? = nil,
        version: Int = 1
    ) {
        self.contactId = contactId
        self.fullName = fullName
        self.birthYear = birthYear
        self.gender = gender
        self.desiredProvinceId = desiredProvinceId
        self.desiredIndustrialParkId = desiredIndustrialParkId
        self.desiredProjectId = desiredProjectId
        self.areaText = areaText
        self.demandNote = demandNote
        self.doNotContact = doNotContact
        self.dncReason = dncReason
        self.dncMarkedAt = dncMarkedAt
        self.workerId = workerId
        self.workerCode = workerCode
        self.version = version
    }
}

public struct CrmContactPhone: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { contactPhoneId }
    public let contactPhoneId: String
    public let phoneNormalized: String
    public let isPrimary: Bool
    public let isSharedPhone: Bool
    public let active: Bool

    public init(
        contactPhoneId: String,
        phoneNormalized: String,
        isPrimary: Bool = true,
        isSharedPhone: Bool = false,
        active: Bool = true
    ) {
        self.contactPhoneId = contactPhoneId
        self.phoneNormalized = phoneNormalized
        self.isPrimary = isPrimary
        self.isSharedPhone = isSharedPhone
        self.active = active
    }
}

public struct CrmLeadSourceRawContext: Equatable, Hashable, Sendable, Codable {
    public let fbCampaignName: String?
    public let adName: String?
    public let quangCao: String?
    public let adId: String?
    public let quangCaoId: String?
    public let facebookPageName: String?
    public let pageTen: String?
    public let entryType: String?

    public var resolvedPageName: String? {
        facebookPageName ?? pageTen
    }

    public var hasAdsAttributionFields: Bool {
        fbCampaignName != nil || adName != nil || quangCao != nil || adId != nil || quangCaoId != nil
    }

    public init(
        fbCampaignName: String? = nil,
        adName: String? = nil,
        quangCao: String? = nil,
        adId: String? = nil,
        quangCaoId: String? = nil,
        facebookPageName: String? = nil,
        pageTen: String? = nil,
        entryType: String? = nil
    ) {
        func clean(_ val: String?) -> String? {
            let t = val?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return t.isEmpty ? nil : t
        }
        self.fbCampaignName = clean(fbCampaignName)
        self.adName = clean(adName)
        self.quangCao = clean(quangCao)
        self.adId = clean(adId)
        self.quangCaoId = clean(quangCaoId)
        self.facebookPageName = clean(facebookPageName)
        self.pageTen = clean(pageTen)
        self.entryType = clean(entryType)
    }

    public init(rawContext: [String: CrmJsonValue]) {
        self.init(
            fbCampaignName: rawContext["fb_campaign_name"]?.scalarStringValue,
            adName: rawContext["ad_name"]?.scalarStringValue,
            quangCao: rawContext["quang_cao"]?.scalarStringValue,
            adId: rawContext["ad_id"]?.scalarStringValue,
            quangCaoId: rawContext["quang_cao_id"]?.scalarStringValue,
            facebookPageName: rawContext["facebook_page_name"]?.scalarStringValue,
            pageTen: rawContext["page_ten"]?.scalarStringValue,
            entryType: rawContext["entry_type"]?.scalarStringValue
        )
    }

    private enum CodingKeys: String, CodingKey {
        case fbCampaignName = "fb_campaign_name"
        case adName = "ad_name"
        case quangCao = "quang_cao"
        case adId = "ad_id"
        case quangCaoId = "quang_cao_id"
        case facebookPageName = "facebook_page_name"
        case pageTen = "page_ten"
        case entryType = "entry_type"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func decodeScalar(_ key: CodingKeys) -> String? {
            (try? c.decodeIfPresent(CrmJsonValue.self, forKey: key))?.scalarStringValue
        }
        self.init(
            fbCampaignName: decodeScalar(.fbCampaignName),
            adName: decodeScalar(.adName),
            quangCao: decodeScalar(.quangCao),
            adId: decodeScalar(.adId),
            quangCaoId: decodeScalar(.quangCaoId),
            facebookPageName: decodeScalar(.facebookPageName),
            pageTen: decodeScalar(.pageTen),
            entryType: decodeScalar(.entryType)
        )
    }
}

public struct CrmAdsSummary: Equatable, Hashable, Sendable {
    public let entryType: String?
    public let entryTypeLabel: String?
    public let headline: String?

    public init(entryType: String? = nil, entryTypeLabel: String? = nil, headline: String? = nil) {
        self.entryType = entryType
        self.entryTypeLabel = entryTypeLabel
        self.headline = headline
    }
}

/// Shared Facebook / Fanpage Ads attribution formatter (100% parity with Web BI `formatCrmAdsSummary`).
public func formatCrmAdsSummary(
    entryType: String? = nil,
    fbCampaignName: String? = nil,
    adName: String? = nil,
    quangCao: String? = nil,
    adId: String? = nil,
    quangCaoId: String? = nil
) -> CrmAdsSummary {
    func nonEmpty(_ s: String?) -> String? {
        let t = s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return t.isEmpty ? nil : t
    }

    let normalizedEntryType = nonEmpty(entryType)?.uppercased()
    let entryTypeLabel: String? = {
        switch normalizedEntryType {
        case "LEAD_FORM":
            return "Lead Form"
        case "CLICK_TO_MESSENGER":
            return "Click-to-Messenger"
        case "COMMENT":
            return "Bình luận Ads"
        case "ORGANIC_INBOX":
            return "Nhắn tin tự nhiên"
        default:
            return nil
        }
    }()

    let campaignName = nonEmpty(fbCampaignName)
    let resolvedAdName = nonEmpty(adName) ?? nonEmpty(quangCao)
    let resolvedAdId = nonEmpty(adId) ?? nonEmpty(quangCaoId)

    var headlineParts: [String] = []
    if let campaignName {
        headlineParts.append(campaignName)
    }
    if let resolvedAdName {
        if let campaignName, resolvedAdName.localizedCaseInsensitiveContains(campaignName) {
            // Omit adName when it already contains campaignName
        } else {
            headlineParts.append(resolvedAdName)
        }
    }

    let headline: String?
    if !headlineParts.isEmpty {
        headline = headlineParts.joined(separator: " · ")
    } else if let resolvedAdId {
        headline = "Quảng cáo #\(resolvedAdId)"
    } else {
        headline = nil
    }

    return CrmAdsSummary(
        entryType: normalizedEntryType,
        entryTypeLabel: entryTypeLabel,
        headline: headline
    )
}

public struct CrmLeadSource: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { leadSourceId }
    public let leadSourceId: String
    public let sourceChannel: CrmSourceChannel
    public let campaignId: String?
    public let campaignCode: String?
    public let campaignName: String?
    public let briefId: String?
    public let applicationId: String?
    public let offboardingEntryId: String?
    public let externalRef: String?
    public let rawContext: [String: CrmJsonValue]
    public let parsedContext: CrmLeadSourceRawContext
    public let capturedAt: String

    public var adsSummary: CrmAdsSummary {
        formatCrmAdsSummary(
            entryType: parsedContext.entryType,
            fbCampaignName: parsedContext.fbCampaignName,
            adName: parsedContext.adName,
            quangCao: parsedContext.quangCao,
            adId: parsedContext.adId,
            quangCaoId: parsedContext.quangCaoId
        )
    }

    public init(
        leadSourceId: String,
        sourceChannel: CrmSourceChannel = .manual,
        campaignId: String? = nil,
        campaignCode: String? = nil,
        campaignName: String? = nil,
        briefId: String? = nil,
        applicationId: String? = nil,
        offboardingEntryId: String? = nil,
        externalRef: String? = nil,
        rawContext: [String: CrmJsonValue] = [:],
        capturedAt: String = ""
    ) {
        self.leadSourceId = leadSourceId
        self.sourceChannel = sourceChannel
        self.campaignId = campaignId
        self.campaignCode = campaignCode
        self.campaignName = campaignName
        self.briefId = briefId
        self.applicationId = applicationId
        self.offboardingEntryId = offboardingEntryId
        self.externalRef = externalRef
        self.rawContext = rawContext
        self.parsedContext = CrmLeadSourceRawContext(rawContext: rawContext)
        self.capturedAt = capturedAt
    }
}

public struct CrmContactAttempt: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { attemptId }
    public let attemptId: String
    public let actorAppUserId: String
    public let actorDisplayName: String
    public let channel: CrmAttemptChannel
    public let direction: CrmAttemptDirection
    public let outcomeCode: String
    public let outcome: CrmAttemptOutcome
    public let isMeaningfulTwoWay: Bool
    public let summaryNote: String?
    public let nextActionDueAt: String?
    public let createdAt: String

    public var outcomeLabelVi: String {
        CrmLabels.attemptOutcomeLabel(outcome)
    }

    public init(
        attemptId: String,
        actorAppUserId: String = "",
        actorDisplayName: String = "",
        channel: CrmAttemptChannel = .call,
        direction: CrmAttemptDirection = .outbound,
        outcomeCode: String = CrmAttemptOutcome.other.rawValue,
        outcome: CrmAttemptOutcome? = nil,
        isMeaningfulTwoWay: Bool = false,
        summaryNote: String? = nil,
        nextActionDueAt: String? = nil,
        createdAt: String = ""
    ) {
        self.attemptId = attemptId
        self.actorAppUserId = actorAppUserId
        self.actorDisplayName = actorDisplayName
        self.channel = channel
        self.direction = direction
        self.outcomeCode = outcomeCode
        self.outcome = outcome ?? CrmAttemptOutcome.fromRaw(outcomeCode) ?? .other
        self.isMeaningfulTwoWay = isMeaningfulTwoWay
        self.summaryNote = summaryNote
        self.nextActionDueAt = nextActionDueAt
        self.createdAt = createdAt
    }
}

public struct CrmAppointment: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { appointmentId }
    public let appointmentId: String
    public let appointmentKind: CrmAppointmentKind
    public let status: CrmAppointmentStatus
    public let scheduledAt: String
    public let scheduledDateVn: String
    public let targetProjectId: String?
    public let targetIndustrialParkId: String?
    public let handoffPhoneNormalized: String?
    public let note: String?
    public let version: Int

    public init(
        appointmentId: String,
        appointmentKind: CrmAppointmentKind = .interview,
        status: CrmAppointmentStatus = .scheduled,
        scheduledAt: String = "",
        scheduledDateVn: String = "",
        targetProjectId: String? = nil,
        targetIndustrialParkId: String? = nil,
        handoffPhoneNormalized: String? = nil,
        note: String? = nil,
        version: Int = 1
    ) {
        self.appointmentId = appointmentId
        self.appointmentKind = appointmentKind
        self.status = status
        self.scheduledAt = scheduledAt
        self.scheduledDateVn = scheduledDateVn
        self.targetProjectId = targetProjectId
        self.targetIndustrialParkId = targetIndustrialParkId
        self.handoffPhoneNormalized = handoffPhoneNormalized
        self.note = note
        self.version = version
    }
}

public struct CrmConversionRecord: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { conversionId }
    public let conversionId: String
    public let marketingOwnerAppUserId: String
    public let marketingOwnerPersonId: String?
    public let matchTier: CrmMatchTier
    public let status: CrmConversionStatus
    public let protectionExpiresAt: String
    public let workerId: String?
    public let entryId: String?
    public let candidateEntryId: String?
    public let targetProjectId: String?
    public let handoffNote: String?
    public let matchConfidenceNote: String?
    public let reconcileReason: String?
    public let reconciledAt: String?
    public let confirmedAt: String?
    public let version: Int

    public var matchConfidenceNoteVi: String? {
        CrmLabels.formatMatchConfidenceNote(matchConfidenceNote)
    }

    public init(
        conversionId: String,
        marketingOwnerAppUserId: String = "",
        marketingOwnerPersonId: String? = nil,
        matchTier: CrmMatchTier = .tier1WorkerId,
        status: CrmConversionStatus = .waitingEntry,
        protectionExpiresAt: String = "",
        workerId: String? = nil,
        entryId: String? = nil,
        candidateEntryId: String? = nil,
        targetProjectId: String? = nil,
        handoffNote: String? = nil,
        matchConfidenceNote: String? = nil,
        reconcileReason: String? = nil,
        reconciledAt: String? = nil,
        confirmedAt: String? = nil,
        version: Int = 1
    ) {
        self.conversionId = conversionId
        self.marketingOwnerAppUserId = marketingOwnerAppUserId
        self.marketingOwnerPersonId = marketingOwnerPersonId
        self.matchTier = matchTier
        self.status = status
        self.protectionExpiresAt = protectionExpiresAt
        self.workerId = workerId
        self.entryId = entryId
        self.candidateEntryId = candidateEntryId
        self.targetProjectId = targetProjectId
        self.handoffNote = handoffNote
        self.matchConfidenceNote = matchConfidenceNote
        self.reconcileReason = reconcileReason
        self.reconciledAt = reconciledAt
        self.confirmedAt = confirmedAt
        self.version = version
    }
}

public struct CrmCareCycleDetailCycle: Equatable, Hashable, Sendable {
    public let careCycleId: String
    public let contactId: String
    public let queueState: CrmQueueState
    public let stage: CrmStage
    public let phoneMasked: Bool
    public let tags: [CrmTagRef]
    public let assignedAppUserId: String?
    public let assignedDisplayName: String?
    public let assignedPersonId: String?
    public let assignedAt: String?
    public let assignmentOrigin: CrmAssignmentOrigin?
    public let priorityReclaimDueAt: String?
    public let previousAssignedAppUserId: String?
    public let lastReclaimReason: String?
    public let reclaimedToPoolCount: Int
    public let firstAttemptAt: String?
    public let lastAttemptAt: String?
    public let lastMeaningfulTouchAt: String?
    public let lastOutcomeCode: String?
    public let nextActionDueAt: String?
    public let latestSourceChannel: CrmSourceChannel?
    public let latestSourceAt: String?
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let targetIndustrialParkId: String?
    public let targetIndustrialParkName: String?
    public let targetBriefId: String?
    public let hasNewInboundTouch: Bool
    public let reappliedAfterDnc: Bool
    public let closeReasonCode: String?
    public let closeNote: String?
    public let closedAt: String?
    public let offboardingOriginKind: CrmOffboardingOriginKind?
    public let offboardingPartnerName: String?
    public let offboardingLastProjectId: String?
    public let offboardingLastProjectName: String?
    public let offboardingLastOffDate: String?
    public let daysSinceOff: Int?
    public let offboardingLeaveReason: String?
    public let stopCareProposedAt: String?
    public let stopCareProposedByAppUserId: String?
    public let stopCareProposedByDisplayName: String?
    public let stopCareProposedReasonCode: CrmStopCareReasonCode?
    public let stopCareProposedNote: String?
    public let archivedToStopCare: Bool
    public let stopCareAt: String?
    public let stopCareByAppUserId: String?
    public let stopCareByDisplayName: String?
    public let stopCareReasonCode: CrmStopCareReasonCode?
    public let stopCareNote: String?
    public let isAdsLocked: Bool
    // Multi-Fanpage / Source Branch & Ads Attribution fields (PR #139 / PR #140)
    public let sourceChannelAccountId: String?
    public let sourceChannelName: String?
    public let sourceExternalAccountId: String?
    public let sourceBranchId: String?
    public let sourceBranchCode: String?
    public let sourceBranchName: String?
    public let unconfiguredFacebookPage: Bool
    public let latestEntryType: String?
    public let latestAdId: String?
    public let latestAdName: String?
    public let latestFbCampaignName: String?
    public let version: Int
    public let createdAt: String
    public let updatedAt: String

    public var hasStopCareProposal: Bool {
        guard let stopCareProposedAt else { return false }
        return !stopCareProposedAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        careCycleId: String,
        contactId: String = "",
        queueState: CrmQueueState = .assigned,
        stage: CrmStage = .new,
        phoneMasked: Bool = false,
        tags: [CrmTagRef] = [],
        assignedAppUserId: String? = nil,
        assignedDisplayName: String? = nil,
        assignedPersonId: String? = nil,
        assignedAt: String? = nil,
        assignmentOrigin: CrmAssignmentOrigin? = nil,
        priorityReclaimDueAt: String? = nil,
        previousAssignedAppUserId: String? = nil,
        lastReclaimReason: String? = nil,
        reclaimedToPoolCount: Int = 0,
        firstAttemptAt: String? = nil,
        lastAttemptAt: String? = nil,
        lastMeaningfulTouchAt: String? = nil,
        lastOutcomeCode: String? = nil,
        nextActionDueAt: String? = nil,
        latestSourceChannel: CrmSourceChannel? = nil,
        latestSourceAt: String? = nil,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        targetIndustrialParkId: String? = nil,
        targetIndustrialParkName: String? = nil,
        targetBriefId: String? = nil,
        hasNewInboundTouch: Bool = false,
        reappliedAfterDnc: Bool = false,
        closeReasonCode: String? = nil,
        closeNote: String? = nil,
        closedAt: String? = nil,
        offboardingOriginKind: CrmOffboardingOriginKind? = nil,
        offboardingPartnerName: String? = nil,
        offboardingLastProjectId: String? = nil,
        offboardingLastProjectName: String? = nil,
        offboardingLastOffDate: String? = nil,
        daysSinceOff: Int? = nil,
        offboardingLeaveReason: String? = nil,
        stopCareProposedAt: String? = nil,
        stopCareProposedByAppUserId: String? = nil,
        stopCareProposedByDisplayName: String? = nil,
        stopCareProposedReasonCode: CrmStopCareReasonCode? = nil,
        stopCareProposedNote: String? = nil,
        archivedToStopCare: Bool = false,
        stopCareAt: String? = nil,
        stopCareByAppUserId: String? = nil,
        stopCareByDisplayName: String? = nil,
        stopCareReasonCode: CrmStopCareReasonCode? = nil,
        stopCareNote: String? = nil,
        isAdsLocked: Bool = false,
        version: Int = 1,
        createdAt: String = "",
        updatedAt: String = "",
        sourceChannelAccountId: String? = nil,
        sourceChannelName: String? = nil,
        sourceExternalAccountId: String? = nil,
        sourceBranchId: String? = nil,
        sourceBranchCode: String? = nil,
        sourceBranchName: String? = nil,
        unconfiguredFacebookPage: Bool = false,
        latestEntryType: String? = nil,
        latestAdId: String? = nil,
        latestAdName: String? = nil,
        latestFbCampaignName: String? = nil
    ) {
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.queueState = queueState
        self.stage = stage
        self.phoneMasked = phoneMasked
        self.tags = tags
        self.assignedAppUserId = assignedAppUserId
        self.assignedDisplayName = assignedDisplayName
        self.assignedPersonId = assignedPersonId
        self.assignedAt = assignedAt
        self.assignmentOrigin = assignmentOrigin
        self.priorityReclaimDueAt = priorityReclaimDueAt
        self.previousAssignedAppUserId = previousAssignedAppUserId
        self.lastReclaimReason = lastReclaimReason
        self.reclaimedToPoolCount = reclaimedToPoolCount
        self.firstAttemptAt = firstAttemptAt
        self.lastAttemptAt = lastAttemptAt
        self.lastMeaningfulTouchAt = lastMeaningfulTouchAt
        self.lastOutcomeCode = lastOutcomeCode
        self.nextActionDueAt = nextActionDueAt
        self.latestSourceChannel = latestSourceChannel
        self.latestSourceAt = latestSourceAt
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.targetIndustrialParkId = targetIndustrialParkId
        self.targetIndustrialParkName = targetIndustrialParkName
        self.targetBriefId = targetBriefId
        self.hasNewInboundTouch = hasNewInboundTouch
        self.reappliedAfterDnc = reappliedAfterDnc
        self.closeReasonCode = closeReasonCode
        self.closeNote = closeNote
        self.closedAt = closedAt
        self.offboardingOriginKind = offboardingOriginKind
        self.offboardingPartnerName = offboardingPartnerName
        self.offboardingLastProjectId = offboardingLastProjectId
        self.offboardingLastProjectName = offboardingLastProjectName
        self.offboardingLastOffDate = offboardingLastOffDate
        self.daysSinceOff = daysSinceOff
        self.offboardingLeaveReason = offboardingLeaveReason
        self.stopCareProposedAt = stopCareProposedAt
        self.stopCareProposedByAppUserId = stopCareProposedByAppUserId
        self.stopCareProposedByDisplayName = stopCareProposedByDisplayName
        self.stopCareProposedReasonCode = stopCareProposedReasonCode
        self.stopCareProposedNote = stopCareProposedNote
        self.archivedToStopCare = archivedToStopCare
        self.stopCareAt = stopCareAt
        self.stopCareByAppUserId = stopCareByAppUserId
        self.stopCareByDisplayName = stopCareByDisplayName
        self.stopCareReasonCode = stopCareReasonCode
        self.stopCareNote = stopCareNote
        self.isAdsLocked = isAdsLocked
        self.sourceChannelAccountId = sourceChannelAccountId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceChannelAccountId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceChannelName = sourceChannelName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceChannelName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceExternalAccountId = sourceExternalAccountId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceExternalAccountId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceBranchId = sourceBranchId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceBranchId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceBranchCode = sourceBranchCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceBranchCode?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.sourceBranchName = sourceBranchName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? sourceBranchName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.unconfiguredFacebookPage = unconfiguredFacebookPage
        self.latestEntryType = latestEntryType?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestEntryType?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.latestAdId = latestAdId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestAdId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.latestAdName = latestAdName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestAdName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.latestFbCampaignName = latestFbCampaignName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? latestFbCampaignName?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        self.version = version
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct CrmCareCycleDetail: Equatable, Sendable {
    public let cycle: CrmCareCycleDetailCycle
    public let protectionExpiresAt: String?
    public let contact: CrmContactDetail
    public let linkedWorkerProfile: CrmLinkedWorkerProfile?
    public let intakeStatus: CrmCycleIntakeStatus?
    public let phones: [CrmContactPhone]
    public let leadSources: [CrmLeadSource]
    public let attempts: [CrmContactAttempt]
    public let appointments: [CrmAppointment]
    public let conversions: [CrmConversionRecord]

    public var primaryPhone: String? {
        phones.first(where: { $0.isPrimary && $0.active })?.phoneNormalized
            ?? phones.first(where: { $0.active })?.phoneNormalized
            ?? phones.first?.phoneNormalized
    }

    public var hasMismatch: Bool { intakeStatus?.hasMismatch ?? false }
    public var hasOpenDispute: Bool { intakeStatus?.hasOpenDispute ?? false }

    public func sanitizedForRole(isAgentOnly: Bool) -> CrmCareCycleDetail {
        guard isAgentOnly else { return self }
        let hiddenVendor = (cycle.offboardingOriginKind == .vendor)
        let vendorKeys: Set<String> = ["vendor_id", "vendor_name", "offboarding_partner_name", "partner_name", "provider_vendor_name"]
        let sanitizedSources = leadSources.map { src -> CrmLeadSource in
            let filteredCtx = src.rawContext.filter { !vendorKeys.contains($0.key.lowercased()) }
            guard filteredCtx.count != src.rawContext.count else { return src }
            return CrmLeadSource(
                leadSourceId: src.leadSourceId,
                sourceChannel: src.sourceChannel,
                campaignId: src.campaignId,
                campaignCode: src.campaignCode,
                campaignName: src.campaignName,
                briefId: src.briefId,
                applicationId: src.applicationId,
                offboardingEntryId: src.offboardingEntryId,
                externalRef: src.externalRef,
                rawContext: filteredCtx,
                capturedAt: src.capturedAt
            )
        }
        let cleanCycle = CrmCareCycleDetailCycle(
            careCycleId: cycle.careCycleId,
            contactId: cycle.contactId,
            queueState: cycle.queueState,
            stage: cycle.stage,
            phoneMasked: cycle.phoneMasked,
            tags: cycle.tags,
            assignedAppUserId: cycle.assignedAppUserId,
            assignedDisplayName: cycle.assignedDisplayName,
            assignedPersonId: cycle.assignedPersonId,
            assignedAt: cycle.assignedAt,
            assignmentOrigin: cycle.assignmentOrigin,
            priorityReclaimDueAt: cycle.priorityReclaimDueAt,
            previousAssignedAppUserId: cycle.previousAssignedAppUserId,
            lastReclaimReason: cycle.lastReclaimReason,
            reclaimedToPoolCount: cycle.reclaimedToPoolCount,
            firstAttemptAt: cycle.firstAttemptAt,
            lastAttemptAt: cycle.lastAttemptAt,
            lastMeaningfulTouchAt: cycle.lastMeaningfulTouchAt,
            lastOutcomeCode: cycle.lastOutcomeCode,
            nextActionDueAt: cycle.nextActionDueAt,
            latestSourceChannel: cycle.latestSourceChannel,
            latestSourceAt: cycle.latestSourceAt,
            targetProjectId: cycle.targetProjectId,
            targetProjectName: cycle.targetProjectName,
            targetIndustrialParkId: cycle.targetIndustrialParkId,
            targetIndustrialParkName: cycle.targetIndustrialParkName,
            targetBriefId: cycle.targetBriefId,
            hasNewInboundTouch: cycle.hasNewInboundTouch,
            reappliedAfterDnc: cycle.reappliedAfterDnc,
            closeReasonCode: cycle.closeReasonCode,
            closeNote: cycle.closeNote,
            closedAt: cycle.closedAt,
            offboardingOriginKind: hiddenVendor ? nil : cycle.offboardingOriginKind,
            offboardingPartnerName: nil,
            offboardingLastProjectId: cycle.offboardingLastProjectId,
            offboardingLastProjectName: cycle.offboardingLastProjectName,
            offboardingLastOffDate: cycle.offboardingLastOffDate,
            daysSinceOff: cycle.daysSinceOff,
            offboardingLeaveReason: cycle.offboardingLeaveReason,
            stopCareProposedAt: cycle.stopCareProposedAt,
            stopCareProposedByAppUserId: cycle.stopCareProposedByAppUserId,
            stopCareProposedByDisplayName: cycle.stopCareProposedByDisplayName,
            stopCareProposedReasonCode: cycle.stopCareProposedReasonCode,
            stopCareProposedNote: cycle.stopCareProposedNote,
            archivedToStopCare: cycle.archivedToStopCare,
            stopCareAt: cycle.stopCareAt,
            stopCareByAppUserId: cycle.stopCareByAppUserId,
            stopCareByDisplayName: cycle.stopCareByDisplayName,
            stopCareReasonCode: cycle.stopCareReasonCode,
            stopCareNote: cycle.stopCareNote,
            isAdsLocked: cycle.isAdsLocked,
            version: cycle.version,
            createdAt: cycle.createdAt,
            updatedAt: cycle.updatedAt,
            sourceChannelAccountId: cycle.sourceChannelAccountId,
            sourceChannelName: cycle.sourceChannelName,
            sourceExternalAccountId: cycle.sourceExternalAccountId,
            sourceBranchId: cycle.sourceBranchId,
            sourceBranchCode: cycle.sourceBranchCode,
            sourceBranchName: cycle.sourceBranchName,
            unconfiguredFacebookPage: cycle.unconfiguredFacebookPage,
            latestEntryType: cycle.latestEntryType,
            latestAdId: cycle.latestAdId,
            latestAdName: cycle.latestAdName,
            latestFbCampaignName: cycle.latestFbCampaignName
        )
        return CrmCareCycleDetail(
            cycle: cleanCycle,
            protectionExpiresAt: protectionExpiresAt,
            contact: contact,
            linkedWorkerProfile: linkedWorkerProfile,
            intakeStatus: intakeStatus,
            phones: phones,
            leadSources: sanitizedSources,
            attempts: attempts,
            appointments: appointments,
            conversions: conversions
        )
    }

    public init(
        cycle: CrmCareCycleDetailCycle,
        protectionExpiresAt: String? = nil,
        contact: CrmContactDetail,
        linkedWorkerProfile: CrmLinkedWorkerProfile? = nil,
        intakeStatus: CrmCycleIntakeStatus? = nil,
        phones: [CrmContactPhone] = [],
        leadSources: [CrmLeadSource] = [],
        attempts: [CrmContactAttempt] = [],
        appointments: [CrmAppointment] = [],
        conversions: [CrmConversionRecord] = []
    ) {
        self.cycle = cycle
        self.protectionExpiresAt = protectionExpiresAt
        self.contact = contact
        self.linkedWorkerProfile = linkedWorkerProfile
        self.intakeStatus = intakeStatus
        self.phones = phones
        self.leadSources = leadSources
        self.attempts = attempts
        self.appointments = appointments
        self.conversions = conversions
    }
}

public struct CrmTodayCounts: Equatable, Hashable, Sendable {
    public let overdueCallbacks: Int
    public let dueTodayCallbacks: Int
    public let newInboundTouches: Int
    public let todayInterviews: Int
    public let myAssignedOpen: Int
    public let commonPoolQueued: Int
    public let queuedAvailable: Int
    public let vendorQueuedAvailable: Int
    public let stopCareProposedCount: Int
    public let stopCareArchived: Int
    public let pendingReconcile: Int

    public init(
        overdueCallbacks: Int = 0,
        dueTodayCallbacks: Int = 0,
        newInboundTouches: Int = 0,
        todayInterviews: Int = 0,
        myAssignedOpen: Int = 0,
        commonPoolQueued: Int = 0,
        queuedAvailable: Int = 0,
        vendorQueuedAvailable: Int = 0,
        stopCareProposedCount: Int = 0,
        stopCareArchived: Int = 0,
        pendingReconcile: Int = 0
    ) {
        self.overdueCallbacks = overdueCallbacks
        self.dueTodayCallbacks = dueTodayCallbacks
        self.newInboundTouches = newInboundTouches
        self.todayInterviews = todayInterviews
        self.myAssignedOpen = myAssignedOpen
        self.commonPoolQueued = commonPoolQueued
        self.queuedAvailable = queuedAvailable
        self.vendorQueuedAvailable = vendorQueuedAvailable
        self.stopCareProposedCount = stopCareProposedCount
        self.stopCareArchived = stopCareArchived
        self.pendingReconcile = pendingReconcile
    }
}

public struct CrmTodayDueCycle: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { careCycleId }
    public let careCycleId: String
    public let contactId: String
    public let fullName: String
    public let primaryPhone: String?
    public let stage: CrmStage
    public let assignmentOrigin: CrmAssignmentOrigin?
    public let priorityReclaimDueAt: String?
    public let lastOutcomeCode: String?
    public let nextActionDueAt: String?
    public let hasNewInboundTouch: Bool
    public let reappliedAfterDnc: Bool
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let tags: [CrmTagRef]
    public let version: Int

    public init(
        careCycleId: String,
        contactId: String = "",
        fullName: String = "",
        primaryPhone: String? = nil,
        stage: CrmStage = .new,
        assignmentOrigin: CrmAssignmentOrigin? = nil,
        priorityReclaimDueAt: String? = nil,
        lastOutcomeCode: String? = nil,
        nextActionDueAt: String? = nil,
        hasNewInboundTouch: Bool = false,
        reappliedAfterDnc: Bool = false,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        tags: [CrmTagRef] = [],
        version: Int = 1
    ) {
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.fullName = fullName
        self.primaryPhone = primaryPhone
        self.stage = stage
        self.assignmentOrigin = assignmentOrigin
        self.priorityReclaimDueAt = priorityReclaimDueAt
        self.lastOutcomeCode = lastOutcomeCode
        self.nextActionDueAt = nextActionDueAt
        self.hasNewInboundTouch = hasNewInboundTouch
        self.reappliedAfterDnc = reappliedAfterDnc
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.tags = tags
        self.version = version
    }
}

public struct CrmTodayAppointment: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { appointmentId }
    public let appointmentId: String
    public let careCycleId: String
    public let contactId: String
    public let fullName: String
    public let appointmentKind: CrmAppointmentKind
    public let status: CrmAppointmentStatus
    public let scheduledAt: String
    public let scheduledDateVn: String
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let handoffPhoneNormalized: String?
    public let note: String?
    public let version: Int

    public init(
        appointmentId: String,
        careCycleId: String,
        contactId: String = "",
        fullName: String = "",
        appointmentKind: CrmAppointmentKind = .interview,
        status: CrmAppointmentStatus = .scheduled,
        scheduledAt: String = "",
        scheduledDateVn: String = "",
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        handoffPhoneNormalized: String? = nil,
        note: String? = nil,
        version: Int = 1
    ) {
        self.appointmentId = appointmentId
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.fullName = fullName
        self.appointmentKind = appointmentKind
        self.status = status
        self.scheduledAt = scheduledAt
        self.scheduledDateVn = scheduledDateVn
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.handoffPhoneNormalized = handoffPhoneNormalized
        self.note = note
        self.version = version
    }
}

public struct CrmManagedProjectAppointment: Identifiable, Equatable, Hashable, Sendable {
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
    public let note: String?

    public init(
        appointmentId: String,
        careCycleId: String,
        contactId: String = "",
        fullName: String = "",
        phoneNormalized: String? = nil,
        workerCode: String? = nil,
        scheduledAt: String = "",
        projectId: String? = nil,
        projectName: String? = nil,
        assignedAppUserId: String? = nil,
        assignedDisplayName: String? = nil,
        locationText: String? = nil,
        note: String? = nil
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
        self.note = note
    }
}

public struct CrmTodayWorkspace: Equatable, Sendable {
    public let todayVn: String
    public let counts: CrmTodayCounts
    public let dueCycles: [CrmTodayDueCycle]
    public let todayAppointments: [CrmTodayAppointment]
    public let managedProjectAppointments: [CrmManagedProjectAppointment]

    public init(
        todayVn: String = "",
        counts: CrmTodayCounts = CrmTodayCounts(),
        dueCycles: [CrmTodayDueCycle] = [],
        todayAppointments: [CrmTodayAppointment] = [],
        managedProjectAppointments: [CrmManagedProjectAppointment] = []
    ) {
        self.todayVn = todayVn
        self.counts = counts
        self.dueCycles = dueCycles
        self.todayAppointments = todayAppointments
        self.managedProjectAppointments = managedProjectAppointments
    }
}

public struct CrmTier1CccdConvertResult: Equatable, Hashable, Sendable {
    public let workerId: String
    public let workerCode: String?
    public let createdNewWorker: Bool
    public let conversionId: String?
    public let conversionStatus: CrmConversionStatus?
    public let targetProjectId: String?
    public let protectionExpiresAt: String?
    public let replayed: Bool

    public init(
        workerId: String,
        workerCode: String? = nil,
        createdNewWorker: Bool = false,
        conversionId: String? = nil,
        conversionStatus: CrmConversionStatus? = nil,
        targetProjectId: String? = nil,
        protectionExpiresAt: String? = nil,
        replayed: Bool = false
    ) {
        self.workerId = workerId
        self.workerCode = workerCode
        self.createdNewWorker = createdNewWorker
        self.conversionId = conversionId
        self.conversionStatus = conversionStatus
        self.targetProjectId = targetProjectId
        self.protectionExpiresAt = protectionExpiresAt
        self.replayed = replayed
    }
}

public struct CrmLogAttemptResult: Equatable, Hashable, Sendable {
    public let attemptId: String
    public let careCycleId: String
    public let queueState: CrmQueueState
    public let stage: CrmStage
    public let version: Int
    public let doNotContact: Bool
    public let replayed: Bool

    public init(
        attemptId: String,
        careCycleId: String,
        queueState: CrmQueueState = .assigned,
        stage: CrmStage = .contacting,
        version: Int = 1,
        doNotContact: Bool = false,
        replayed: Bool = false
    ) {
        self.attemptId = attemptId
        self.careCycleId = careCycleId
        self.queueState = queueState
        self.stage = stage
        self.version = version
        self.doNotContact = doNotContact
        self.replayed = replayed
    }
}

public struct CrmSaveAppointmentResult: Equatable, Hashable, Sendable {
    public let appointmentId: String
    public let careCycleId: String
    public let conversionId: String?
    public let conversionStatus: CrmConversionStatus?
    public let cycleStage: CrmStage?
    public let cycleQueueState: CrmQueueState?
    public let version: Int
    public let replayed: Bool

    public init(
        appointmentId: String,
        careCycleId: String,
        conversionId: String? = nil,
        conversionStatus: CrmConversionStatus? = nil,
        cycleStage: CrmStage? = nil,
        cycleQueueState: CrmQueueState? = nil,
        version: Int = 1,
        replayed: Bool = false
    ) {
        self.appointmentId = appointmentId
        self.careCycleId = careCycleId
        self.conversionId = conversionId
        self.conversionStatus = conversionStatus
        self.cycleStage = cycleStage
        self.cycleQueueState = cycleQueueState
        self.version = version
        self.replayed = replayed
    }
}

public struct CrmUpdateTagsResult: Equatable, Hashable, Sendable {
    public let updatedCount: Int
    public let careCycleIds: [String]
    public let replayed: Bool

    public init(updatedCount: Int = 0, careCycleIds: [String] = [], replayed: Bool = false) {
        self.updatedCount = updatedCount
        self.careCycleIds = careCycleIds
        self.replayed = replayed
    }
}

public struct CrmStopCareResult: Equatable, Hashable, Sendable {
    public let action: CrmStopCareAction
    public let processedCount: Int
    public let processedCycleIds: [String]
    public let skippedCount: Int
    public let skippedCycleIds: [String]
    public let replayed: Bool

    public init(
        action: CrmStopCareAction,
        processedCount: Int = 0,
        processedCycleIds: [String] = [],
        skippedCount: Int = 0,
        skippedCycleIds: [String] = [],
        replayed: Bool = false
    ) {
        self.action = action
        self.processedCount = processedCount
        self.processedCycleIds = processedCycleIds
        self.skippedCount = skippedCount
        self.skippedCycleIds = skippedCycleIds
        self.replayed = replayed
    }
}

public struct CrmAssignLeadsResult: Equatable, Hashable, Sendable {
    public let processedCount: Int
    public let careCycleIds: [String]
    public let replayed: Bool

    public init(processedCount: Int = 0, careCycleIds: [String] = [], replayed: Bool = false) {
        self.processedCount = processedCount
        self.careCycleIds = careCycleIds
        self.replayed = replayed
    }
}

// MARK: - Mismatch, Handoffs & Disputes DTOs (PR #99)

public struct CrmAcknowledgeMismatchResult: Equatable, Hashable, Sendable {
    public let conversionId: String
    public let careCycleId: String
    public let entryId: String?
    public let conversionStatus: CrmConversionStatus
    public let cycleQueueState: CrmQueueState
    public let cycleStage: CrmStage
    public let acknowledgedByAppUserId: String
    public let replayed: Bool

    public init(
        conversionId: String,
        careCycleId: String,
        entryId: String? = nil,
        conversionStatus: CrmConversionStatus = .confirmed,
        cycleQueueState: CrmQueueState = .closed,
        cycleStage: CrmStage = .converted,
        acknowledgedByAppUserId: String = "",
        replayed: Bool = false
    ) {
        self.conversionId = conversionId
        self.careCycleId = careCycleId
        self.entryId = entryId
        self.conversionStatus = conversionStatus
        self.cycleQueueState = cycleQueueState
        self.cycleStage = cycleStage
        self.acknowledgedByAppUserId = acknowledgedByAppUserId
        self.replayed = replayed
    }
}

public struct CrmRecheckDisputeResult: Equatable, Hashable, Sendable {
    public let settled: Bool
    public let outcome: CrmRecheckDisputeOutcome
    public let autoFixed: Bool
    public let careCycleId: String
    public let queueState: CrmQueueState
    public let stage: CrmStage
    public let intakeStatus: CrmCycleIntakeStatus?
    public let replayed: Bool

    public init(
        settled: Bool = false,
        outcome: CrmRecheckDisputeOutcome = .stillPending,
        autoFixed: Bool = false,
        careCycleId: String,
        queueState: CrmQueueState = .assigned,
        stage: CrmStage = .pendingIntake,
        intakeStatus: CrmCycleIntakeStatus? = nil,
        replayed: Bool = false
    ) {
        self.settled = settled
        self.outcome = outcome
        self.autoFixed = autoFixed
        self.careCycleId = careCycleId
        self.queueState = queueState
        self.stage = stage
        self.intakeStatus = intakeStatus
        self.replayed = replayed
    }
}

public struct CrmPendingHandoffItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { conversionId }
    public let conversionId: String
    public let careCycleId: String
    public let workerId: String
    public let workerCode: String
    public let fullName: String
    public let nationalId: String?
    public let nationalIdMasked: String?
    public let phone: String?
    public let targetProjectId: String
    public let targetProjectName: String
    public let advisorAppUserId: String?
    public let advisorDisplayName: String
    public let advisorRecruiterId: String?
    public let handoffNote: String?
    public let createdAt: String
    public let protectionExpiresAt: String?

    public init(
        conversionId: String,
        careCycleId: String,
        workerId: String = "",
        workerCode: String = "",
        fullName: String = "",
        nationalId: String? = nil,
        nationalIdMasked: String? = nil,
        phone: String? = nil,
        targetProjectId: String = "",
        targetProjectName: String = "",
        advisorAppUserId: String? = nil,
        advisorDisplayName: String = "",
        advisorRecruiterId: String? = nil,
        handoffNote: String? = nil,
        createdAt: String = "",
        protectionExpiresAt: String? = nil
    ) {
        self.conversionId = conversionId
        self.careCycleId = careCycleId
        self.workerId = workerId
        self.workerCode = workerCode
        self.fullName = fullName
        self.nationalId = nationalId
        self.nationalIdMasked = nationalIdMasked
        self.phone = phone
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.advisorAppUserId = advisorAppUserId
        self.advisorDisplayName = advisorDisplayName
        self.advisorRecruiterId = advisorRecruiterId
        self.handoffNote = handoffNote
        self.createdAt = createdAt
        self.protectionExpiresAt = protectionExpiresAt
    }
}

public struct CrmQldaPendingDisputeItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { disputeId }
    public let disputeId: String
    public let entryId: String
    public let careCycleId: String?
    public let workerId: String?
    public let workerCode: String?
    public let employeeCode: String
    public let fullName: String
    public let nationalIdMasked: String?
    public let phone: String?
    public let projectId: String
    public let projectName: String
    public let firstWorkDate: String?
    public let liveEntryRecruiterName: String?
    public let entryCreatedByDisplayName: String?
    public let claimantAppUserId: String
    public let claimantDisplayName: String
    public let reason: String
    public let qldaResponseStatus: CrmQldaDisputeResponseStatus
    public let version: Int
    public let createdAt: String

    public init(
        disputeId: String,
        entryId: String,
        careCycleId: String? = nil,
        workerId: String? = nil,
        workerCode: String? = nil,
        employeeCode: String = "",
        fullName: String = "",
        nationalIdMasked: String? = nil,
        phone: String? = nil,
        projectId: String = "",
        projectName: String = "",
        firstWorkDate: String? = nil,
        liveEntryRecruiterName: String? = nil,
        entryCreatedByDisplayName: String? = nil,
        claimantAppUserId: String = "",
        claimantDisplayName: String = "",
        reason: String = "",
        qldaResponseStatus: CrmQldaDisputeResponseStatus = .pending,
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
        self.nationalIdMasked = nationalIdMasked
        self.phone = phone
        self.projectId = projectId
        self.projectName = projectName
        self.firstWorkDate = firstWorkDate
        self.liveEntryRecruiterName = liveEntryRecruiterName
        self.entryCreatedByDisplayName = entryCreatedByDisplayName
        self.claimantAppUserId = claimantAppUserId
        self.claimantDisplayName = claimantDisplayName
        self.reason = reason
        self.qldaResponseStatus = qldaResponseStatus
        self.version = version
        self.createdAt = createdAt
    }
}

public struct CrmPendingHandoffsResponse: Equatable, Sendable {
    public let totalCount: Int
    public let items: [CrmPendingHandoffItem]
    public let qldaDisputesCount: Int
    public let qldaDisputes: [CrmQldaPendingDisputeItem]
    public let actionableTotalCount: Int

    public static let empty = CrmPendingHandoffsResponse()

    public init(
        totalCount: Int = 0,
        items: [CrmPendingHandoffItem] = [],
        qldaDisputesCount: Int = 0,
        qldaDisputes: [CrmQldaPendingDisputeItem] = [],
        actionableTotalCount: Int? = nil
    ) {
        self.totalCount = totalCount
        self.items = items
        self.qldaDisputesCount = qldaDisputesCount
        self.qldaDisputes = qldaDisputes
        self.actionableTotalCount = actionableTotalCount ?? (totalCount + qldaDisputesCount)
    }
}

public struct CrmRejectHandoffResult: Equatable, Hashable, Sendable {
    public let conversionId: String
    public let careCycleId: String
    public let status: CrmConversionStatus
    public let reason: String
    public let cycleStage: CrmStage
    public let replayed: Bool

    public init(
        conversionId: String,
        careCycleId: String,
        status: CrmConversionStatus = .rejected,
        reason: String = "",
        cycleStage: CrmStage = .contacting,
        replayed: Bool = false
    ) {
        self.conversionId = conversionId
        self.careCycleId = careCycleId
        self.status = status
        self.reason = reason
        self.cycleStage = cycleStage
        self.replayed = replayed
    }
}

public struct CrmDisputeLookupItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { entryId }
    public let entryId: String
    public let workerCode: String?
    public let employeeCode: String
    public let workerName: String?
    public let projectId: String
    public let projectName: String
    public let firstWorkDate: String
    public let entryRecruiterId: String
    public let entryRecruiterName: String
    public let crmConversionId: String?
    public let crmConversionStatus: CrmConversionStatus?
    public let crmOwnerAppUserId: String?
    public let crmOwnerName: String?
    public let hasOpenDisputeByMe: Bool

    public init(
        entryId: String,
        workerCode: String? = nil,
        employeeCode: String = "",
        workerName: String? = nil,
        projectId: String = "",
        projectName: String = "",
        firstWorkDate: String = "",
        entryRecruiterId: String = "",
        entryRecruiterName: String = "",
        crmConversionId: String? = nil,
        crmConversionStatus: CrmConversionStatus? = nil,
        crmOwnerAppUserId: String? = nil,
        crmOwnerName: String? = nil,
        hasOpenDisputeByMe: Bool = false
    ) {
        self.entryId = entryId
        self.workerCode = workerCode
        self.employeeCode = employeeCode
        self.workerName = workerName
        self.projectId = projectId
        self.projectName = projectName
        self.firstWorkDate = firstWorkDate
        self.entryRecruiterId = entryRecruiterId
        self.entryRecruiterName = entryRecruiterName
        self.crmConversionId = crmConversionId
        self.crmConversionStatus = crmConversionStatus
        self.crmOwnerAppUserId = crmOwnerAppUserId
        self.crmOwnerName = crmOwnerName
        self.hasOpenDisputeByMe = hasOpenDisputeByMe
    }
}

public struct CrmDisputeEvidenceEntrySummary: Equatable, Hashable, Sendable {
    public let entryId: String
    public let employeeCode: String
    public let workerCode: String?
    public let workerName: String?
    public let projectId: String
    public let projectName: String
    public let firstWorkDate: String
    public let recruiterId: String?
    public let recruiterName: String?

    public init(
        entryId: String = "",
        employeeCode: String = "",
        workerCode: String? = nil,
        workerName: String? = nil,
        projectId: String = "",
        projectName: String = "",
        firstWorkDate: String = "",
        recruiterId: String? = nil,
        recruiterName: String? = nil
    ) {
        self.entryId = entryId
        self.employeeCode = employeeCode
        self.workerCode = workerCode
        self.workerName = workerName
        self.projectId = projectId
        self.projectName = projectName
        self.firstWorkDate = firstWorkDate
        self.recruiterId = recruiterId
        self.recruiterName = recruiterName
    }
}

public struct CrmDisputeEvidenceAttempt: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { attemptId }
    public let attemptId: String
    public let actorAppUserId: String
    public let actorDisplayName: String
    public let channel: CrmAttemptChannel
    public let direction: CrmAttemptDirection
    public let outcomeCode: String
    public let isMeaningfulTwoWay: Bool
    public let summaryNote: String?
    public let createdAt: String

    public var outcomeLabelVi: String {
        CrmLabels.attemptOutcomeLabel(raw: outcomeCode)
    }

    public init(
        attemptId: String,
        actorAppUserId: String = "",
        actorDisplayName: String = "",
        channel: CrmAttemptChannel = .call,
        direction: CrmAttemptDirection = .outbound,
        outcomeCode: String = CrmAttemptOutcome.other.rawValue,
        isMeaningfulTwoWay: Bool = false,
        summaryNote: String? = nil,
        createdAt: String = ""
    ) {
        self.attemptId = attemptId
        self.actorAppUserId = actorAppUserId
        self.actorDisplayName = actorDisplayName
        self.channel = channel
        self.direction = direction
        self.outcomeCode = outcomeCode
        self.isMeaningfulTwoWay = isMeaningfulTwoWay
        self.summaryNote = summaryNote
        self.createdAt = createdAt
    }
}

public struct CrmDisputeEvidenceAppointment: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { appointmentId }
    public let appointmentId: String
    public let appointmentKind: CrmAppointmentKind
    public let status: CrmAppointmentStatus
    public let scheduledAt: String
    public let targetProjectId: String?
    public let handoffPhoneNormalized: String?
    public let note: String?
    public let createdByAppUserId: String?

    public init(
        appointmentId: String,
        appointmentKind: CrmAppointmentKind = .interview,
        status: CrmAppointmentStatus = .scheduled,
        scheduledAt: String = "",
        targetProjectId: String? = nil,
        handoffPhoneNormalized: String? = nil,
        note: String? = nil,
        createdByAppUserId: String? = nil
    ) {
        self.appointmentId = appointmentId
        self.appointmentKind = appointmentKind
        self.status = status
        self.scheduledAt = scheduledAt
        self.targetProjectId = targetProjectId
        self.handoffPhoneNormalized = handoffPhoneNormalized
        self.note = note
        self.createdByAppUserId = createdByAppUserId
    }
}

public struct CrmDisputeEvidenceChatMessage: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { messageId }
    public let messageId: String
    public let conversationId: String
    public let senderKind: String
    public let senderAppUserId: String?
    public let senderDisplayName: String?
    public let contentType: String
    public let bodyText: String?
    public let createdAt: String

    public var senderLabelVi: String {
        if let name = senderDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return CrmLabels.chatSenderLabel(raw: senderKind)
    }

    public init(
        messageId: String,
        conversationId: String = "",
        senderKind: String = "",
        senderAppUserId: String? = nil,
        senderDisplayName: String? = nil,
        contentType: String = "TEXT",
        bodyText: String? = nil,
        createdAt: String = ""
    ) {
        self.messageId = messageId
        self.conversationId = conversationId
        self.senderKind = senderKind
        self.senderAppUserId = senderAppUserId
        self.senderDisplayName = senderDisplayName
        self.contentType = contentType
        self.bodyText = bodyText
        self.createdAt = createdAt
    }
}

public struct CrmDisputeEvidenceSnapshot: Equatable, Hashable, Sendable {
    public let capturedAt: String?
    public let entrySummary: CrmDisputeEvidenceEntrySummary?
    public let contactAttemptsCount: Int
    public let recentAttempts: [CrmDisputeEvidenceAttempt]
    public let appointmentsCount: Int
    public let appointments: [CrmDisputeEvidenceAppointment]
    public let chatMessagesCount: Int
    public let recentChatMessages: [CrmDisputeEvidenceChatMessage]

    public init(
        capturedAt: String? = nil,
        entrySummary: CrmDisputeEvidenceEntrySummary? = nil,
        contactAttemptsCount: Int = 0,
        recentAttempts: [CrmDisputeEvidenceAttempt] = [],
        appointmentsCount: Int = 0,
        appointments: [CrmDisputeEvidenceAppointment] = [],
        chatMessagesCount: Int = 0,
        recentChatMessages: [CrmDisputeEvidenceChatMessage] = []
    ) {
        self.capturedAt = capturedAt
        self.entrySummary = entrySummary
        self.contactAttemptsCount = contactAttemptsCount
        self.recentAttempts = recentAttempts
        self.appointmentsCount = appointmentsCount
        self.appointments = appointments
        self.chatMessagesCount = chatMessagesCount
        self.recentChatMessages = recentChatMessages
    }
}

public struct CrmAttributionDisputeItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { disputeId }
    public let disputeId: String
    public let entryId: String
    public let workerCode: String?
    public let employeeCode: String
    public let workerName: String?
    public let projectId: String
    public let projectName: String
    public let firstWorkDate: String
    public let careCycleId: String?
    public let conversionId: String?
    public let claimantAppUserId: String
    public let claimantDisplayName: String
    public let currentEntryRecruiterId: String?
    public let currentEntryRecruiterName: String?
    public let liveEntryRecruiterId: String?
    public let liveEntryRecruiterName: String?
    public let entryCreatedByAppUserId: String?
    public let entryCreatedByDisplayName: String?
    public let currentCrmOwnerAppUserId: String?
    public let currentCrmOwnerDisplayName: String?
    public let status: CrmAttributionDisputeStatus
    public let reason: String
    public let evidenceSnapshot: CrmDisputeEvidenceSnapshot
    public let qldaResponseStatus: CrmQldaDisputeResponseStatus?
    public let qldaResponseNote: String?
    public let qldaRespondedByAppUserId: String?
    public let qldaRespondedByDisplayName: String?
    public let qldaRespondedAt: String?
    public let resolutionNote: String?
    public let resolvedByAppUserId: String?
    public let resolvedByDisplayName: String?
    public let resolvedAt: String?
    public let version: Int
    public let createdAt: String
    public let updatedAt: String

    public init(
        disputeId: String,
        entryId: String,
        workerCode: String? = nil,
        employeeCode: String = "",
        workerName: String? = nil,
        projectId: String = "",
        projectName: String = "",
        firstWorkDate: String = "",
        careCycleId: String? = nil,
        conversionId: String? = nil,
        claimantAppUserId: String = "",
        claimantDisplayName: String = "",
        currentEntryRecruiterId: String? = nil,
        currentEntryRecruiterName: String? = nil,
        liveEntryRecruiterId: String? = nil,
        liveEntryRecruiterName: String? = nil,
        entryCreatedByAppUserId: String? = nil,
        entryCreatedByDisplayName: String? = nil,
        currentCrmOwnerAppUserId: String? = nil,
        currentCrmOwnerDisplayName: String? = nil,
        status: CrmAttributionDisputeStatus = .open,
        reason: String = "",
        evidenceSnapshot: CrmDisputeEvidenceSnapshot = CrmDisputeEvidenceSnapshot(),
        qldaResponseStatus: CrmQldaDisputeResponseStatus? = nil,
        qldaResponseNote: String? = nil,
        qldaRespondedByAppUserId: String? = nil,
        qldaRespondedByDisplayName: String? = nil,
        qldaRespondedAt: String? = nil,
        resolutionNote: String? = nil,
        resolvedByAppUserId: String? = nil,
        resolvedByDisplayName: String? = nil,
        resolvedAt: String? = nil,
        version: Int = 1,
        createdAt: String = "",
        updatedAt: String = ""
    ) {
        self.disputeId = disputeId
        self.entryId = entryId
        self.workerCode = workerCode
        self.employeeCode = employeeCode
        self.workerName = workerName
        self.projectId = projectId
        self.projectName = projectName
        self.firstWorkDate = firstWorkDate
        self.careCycleId = careCycleId
        self.conversionId = conversionId
        self.claimantAppUserId = claimantAppUserId
        self.claimantDisplayName = claimantDisplayName
        self.currentEntryRecruiterId = currentEntryRecruiterId
        self.currentEntryRecruiterName = currentEntryRecruiterName
        self.liveEntryRecruiterId = liveEntryRecruiterId
        self.liveEntryRecruiterName = liveEntryRecruiterName
        self.entryCreatedByAppUserId = entryCreatedByAppUserId
        self.entryCreatedByDisplayName = entryCreatedByDisplayName
        self.currentCrmOwnerAppUserId = currentCrmOwnerAppUserId
        self.currentCrmOwnerDisplayName = currentCrmOwnerDisplayName
        self.status = status
        self.reason = reason
        self.evidenceSnapshot = evidenceSnapshot
        self.qldaResponseStatus = qldaResponseStatus
        self.qldaResponseNote = qldaResponseNote
        self.qldaRespondedByAppUserId = qldaRespondedByAppUserId
        self.qldaRespondedByDisplayName = qldaRespondedByDisplayName
        self.qldaRespondedAt = qldaRespondedAt
        self.resolutionNote = resolutionNote
        self.resolvedByAppUserId = resolvedByAppUserId
        self.resolvedByDisplayName = resolvedByDisplayName
        self.resolvedAt = resolvedAt
        self.version = version
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Flat disputes response `{ page, page_size, total, items }` — NO nested `pagination` object.
public struct CrmDisputesPage: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let total: Int
    public let items: [CrmAttributionDisputeItem]

    public var totalPages: Int {
        guard pageSize > 0 else { return 0 }
        return (total + pageSize - 1) / pageSize
    }

    public init(
        page: Int = 1,
        pageSize: Int = 20,
        total: Int = 0,
        items: [CrmAttributionDisputeItem] = []
    ) {
        self.page = page
        self.pageSize = pageSize
        self.total = total
        self.items = items
    }
}

public struct CrmCreateDisputeResult: Equatable, Hashable, Sendable {
    public let disputeId: String
    public let entryId: String
    public let careCycleId: String?
    public let conversionId: String?
    public let claimantAppUserId: String
    public let status: CrmAttributionDisputeStatus
    public let reason: String
    public let version: Int
    public let createdAt: String
    public let replayed: Bool

    public init(
        disputeId: String,
        entryId: String,
        careCycleId: String? = nil,
        conversionId: String? = nil,
        claimantAppUserId: String = "",
        status: CrmAttributionDisputeStatus = .open,
        reason: String = "",
        version: Int = 1,
        createdAt: String = "",
        replayed: Bool = false
    ) {
        self.disputeId = disputeId
        self.entryId = entryId
        self.careCycleId = careCycleId
        self.conversionId = conversionId
        self.claimantAppUserId = claimantAppUserId
        self.status = status
        self.reason = reason
        self.version = version
        self.createdAt = createdAt
        self.replayed = replayed
    }
}

public struct CrmQldaRespondDisputeResult: Equatable, Hashable, Sendable {
    public let disputeId: String
    public let entryId: String
    public let careCycleId: String?
    public let conversionId: String?
    public let status: CrmAttributionDisputeStatus
    public let qldaResponseStatus: CrmQldaDisputeResponseStatus
    public let qldaResponseNote: String?
    public let qldaRespondedByAppUserId: String?
    public let qldaRespondedAt: String?
    public let entryRecruiterUpdated: Bool
    public let updatedRecruiterId: String?
    public let version: Int
    public let replayed: Bool

    public init(
        disputeId: String,
        entryId: String,
        careCycleId: String? = nil,
        conversionId: String? = nil,
        status: CrmAttributionDisputeStatus = .open,
        qldaResponseStatus: CrmQldaDisputeResponseStatus = .handled,
        qldaResponseNote: String? = nil,
        qldaRespondedByAppUserId: String? = nil,
        qldaRespondedAt: String? = nil,
        entryRecruiterUpdated: Bool = false,
        updatedRecruiterId: String? = nil,
        version: Int = 1,
        replayed: Bool = false
    ) {
        self.disputeId = disputeId
        self.entryId = entryId
        self.careCycleId = careCycleId
        self.conversionId = conversionId
        self.status = status
        self.qldaResponseStatus = qldaResponseStatus
        self.qldaResponseNote = qldaResponseNote
        self.qldaRespondedByAppUserId = qldaRespondedByAppUserId
        self.qldaRespondedAt = qldaRespondedAt
        self.entryRecruiterUpdated = entryRecruiterUpdated
        self.updatedRecruiterId = updatedRecruiterId
        self.version = version
        self.replayed = replayed
    }
}

public struct CrmResolveDisputeResult: Equatable, Hashable, Sendable {
    public let disputeId: String
    public let entryId: String
    public let careCycleId: String?
    public let conversionId: String?
    public let claimantAppUserId: String
    public let previousCrmOwnerAppUserId: String?
    public let status: CrmAttributionDisputeStatus
    public let resolutionNote: String?
    public let resolvedByAppUserId: String?
    public let resolvedAt: String?
    public let entryRecruiterUpdated: Bool
    public let updatedRecruiterId: String?
    public let version: Int
    public let replayed: Bool

    public init(
        disputeId: String,
        entryId: String,
        careCycleId: String? = nil,
        conversionId: String? = nil,
        claimantAppUserId: String = "",
        previousCrmOwnerAppUserId: String? = nil,
        status: CrmAttributionDisputeStatus = .approvedForClaimant,
        resolutionNote: String? = nil,
        resolvedByAppUserId: String? = nil,
        resolvedAt: String? = nil,
        entryRecruiterUpdated: Bool = false,
        updatedRecruiterId: String? = nil,
        version: Int = 1,
        replayed: Bool = false
    ) {
        self.disputeId = disputeId
        self.entryId = entryId
        self.careCycleId = careCycleId
        self.conversionId = conversionId
        self.claimantAppUserId = claimantAppUserId
        self.previousCrmOwnerAppUserId = previousCrmOwnerAppUserId
        self.status = status
        self.resolutionNote = resolutionNote
        self.resolvedByAppUserId = resolvedByAppUserId
        self.resolvedAt = resolvedAt
        self.entryRecruiterUpdated = entryRecruiterUpdated
        self.updatedRecruiterId = updatedRecruiterId
        self.version = version
        self.replayed = replayed
    }
}

// MARK: - Policy, Presets & Notifications DTOs

public struct CrmPolicySettings: Equatable, Hashable, Sendable {
    public let policyKey: String
    public let leadProtectionWindowDays: Int
    public let appointmentProtectionGraceDays: Int
    public let handoffAutoMatchDays: Int
    public let unworkedReclaimHours: Int
    public let defaultOffboardingCooldownDays: Int
    public let recareCooldownAfterClosedCycleDays: Int
    public let excludedLeaveReasonKeywords: [String]
    public let allowAgentSelfClaimQueue: Bool
    public let autoAssignOffboardingToRecruiter: Bool
    public let recruiterOffboardingPriorityDays: Int
    public let autoAssignWebLeadToPm: Bool
    public let webLeadPmPriorityDays: Int
    public let autoWeightedDispatchEnabled: Bool
    public let version: Int
    public let updatedByAppUserId: String?
    public let updatedAt: String

    public init(
        policyKey: String = "DEFAULT",
        leadProtectionWindowDays: Int = 14,
        appointmentProtectionGraceDays: Int = 3,
        handoffAutoMatchDays: Int = 14,
        unworkedReclaimHours: Int = 24,
        defaultOffboardingCooldownDays: Int = 30,
        recareCooldownAfterClosedCycleDays: Int = 30,
        excludedLeaveReasonKeywords: [String] = [],
        allowAgentSelfClaimQueue: Bool = false,
        autoAssignOffboardingToRecruiter: Bool = true,
        recruiterOffboardingPriorityDays: Int = 7,
        autoAssignWebLeadToPm: Bool = true,
        webLeadPmPriorityDays: Int = 3,
        autoWeightedDispatchEnabled: Bool = false,
        version: Int = 1,
        updatedByAppUserId: String? = nil,
        updatedAt: String = ""
    ) {
        self.policyKey = policyKey
        self.leadProtectionWindowDays = leadProtectionWindowDays
        self.appointmentProtectionGraceDays = appointmentProtectionGraceDays
        self.handoffAutoMatchDays = handoffAutoMatchDays
        self.unworkedReclaimHours = unworkedReclaimHours
        self.defaultOffboardingCooldownDays = defaultOffboardingCooldownDays
        self.recareCooldownAfterClosedCycleDays = recareCooldownAfterClosedCycleDays
        self.excludedLeaveReasonKeywords = excludedLeaveReasonKeywords
        self.allowAgentSelfClaimQueue = allowAgentSelfClaimQueue
        self.autoAssignOffboardingToRecruiter = autoAssignOffboardingToRecruiter
        self.recruiterOffboardingPriorityDays = recruiterOffboardingPriorityDays
        self.autoAssignWebLeadToPm = autoAssignWebLeadToPm
        self.webLeadPmPriorityDays = webLeadPmPriorityDays
        self.autoWeightedDispatchEnabled = autoWeightedDispatchEnabled
        self.version = version
        self.updatedByAppUserId = updatedByAppUserId
        self.updatedAt = updatedAt
    }
}

public struct CrmFilterPreset: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { presetId }
    public let presetId: String
    public let name: String
    public let scopeKind: CrmPresetScope
    public let ownerAppUserId: String
    public let filterPayload: [String: CrmJsonValue]
    public let version: Int
    public let updatedAt: String

    public init(
        presetId: String,
        name: String,
        scopeKind: CrmPresetScope = .personal,
        ownerAppUserId: String = "",
        filterPayload: [String: CrmJsonValue] = [:],
        version: Int = 1,
        updatedAt: String = ""
    ) {
        self.presetId = presetId
        self.name = name
        self.scopeKind = scopeKind
        self.ownerAppUserId = ownerAppUserId
        self.filterPayload = filterPayload
        self.version = version
        self.updatedAt = updatedAt
    }
}

public struct CrmPolicyAndPresets: Equatable, Sendable {
    public let policy: CrmPolicySettings
    public let presets: [CrmFilterPreset]

    public init(policy: CrmPolicySettings = CrmPolicySettings(), presets: [CrmFilterPreset] = []) {
        self.policy = policy
        self.presets = presets
    }
}

public struct CrmDeletePresetResult: Equatable, Hashable, Sendable {
    public let presetId: String
    public let deleted: Bool
    public let version: Int
    public let replayed: Bool

    public init(presetId: String, deleted: Bool = true, version: Int = 1, replayed: Bool = false) {
        self.presetId = presetId
        self.deleted = deleted
        self.version = version
        self.replayed = replayed
    }
}

public struct CrmNotificationItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { notificationId }
    public let notificationId: String
    public let kind: CrmNotificationKind
    public let careCycleId: String?
    public let appointmentId: String?
    public let disputeId: String?
    public let projectId: String?
    public let title: String
    public let body: String
    public let deepLinkPath: String
    public let isRead: Bool
    public let readAt: String?
    public let createdAt: String

    public var kindLabelVi: String {
        CrmLabels.notificationKindLabel(kind)
    }

    public var resolvedDeepLink: CrmNotificationDeepLinkTarget {
        CrmContract.parseNotificationDeepLink(
            path: deepLinkPath,
            careCycleId: careCycleId,
            appointmentId: appointmentId,
            disputeId: disputeId,
            projectId: projectId
        )
    }

    public var isHandoffTabDeepLink: Bool {
        if case .handoffInbox = resolvedDeepLink {
            return true
        }
        return false
    }

    public init(
        notificationId: String,
        kind: CrmNotificationKind = .projectAppointment,
        careCycleId: String? = nil,
        appointmentId: String? = nil,
        disputeId: String? = nil,
        projectId: String? = nil,
        title: String = "",
        body: String = "",
        deepLinkPath: String = "",
        isRead: Bool = false,
        readAt: String? = nil,
        createdAt: String = ""
    ) {
        self.notificationId = notificationId
        self.kind = kind
        self.careCycleId = careCycleId
        self.appointmentId = appointmentId
        self.disputeId = disputeId
        self.projectId = projectId
        self.title = title
        self.body = body
        self.deepLinkPath = deepLinkPath
        self.isRead = isRead
        self.readAt = readAt
        self.createdAt = createdAt
    }
}

public struct CrmNotificationsResponse: Equatable, Sendable {
    public let unreadCount: Int
    public let items: [CrmNotificationItem]

    public static let empty = CrmNotificationsResponse()

    public init(unreadCount: Int = 0, items: [CrmNotificationItem] = []) {
        self.unreadCount = unreadCount
        self.items = items
    }
}

public struct CrmMarkNotificationsReadResult: Equatable, Hashable, Sendable {
    public let updatedCount: Int
    public let unreadCount: Int

    public init(updatedCount: Int = 0, unreadCount: Int = 0) {
        self.updatedCount = updatedCount
        self.unreadCount = unreadCount
    }
}

// MARK: - 4. CrmContract (Deterministic Validators, Request Builders & Parsers)

public struct CrmValidationFailure: Error, Equatable, Hashable, Sendable {
    public let code: String
    public let message: String

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }
}

public enum CrmContract {
    public static let managementWebBridgePath = "/crm/management"

    // MARK: Validators

    /// Validates an RFC 4122 UUID string and returns its lowercased canonical form.
    public static func normalizeUuid(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 36 else { return nil }
        let scalars = Array(trimmed.unicodeScalars)
        for (idx, scalar) in scalars.enumerated() {
            if idx == 8 || idx == 13 || idx == 18 || idx == 23 {
                guard scalar.value == 0x2D else { return nil } // '-'
            } else {
                let v = scalar.value
                let isHex = (v >= 0x30 && v <= 0x39)
                    || (v >= 0x41 && v <= 0x46)
                    || (v >= 0x61 && v <= 0x66)
                guard isHex else { return nil }
            }
        }
        return trimmed.lowercased()
    }

    public static func isValidUuid(_ raw: String?) -> Bool {
        normalizeUuid(raw) != nil
    }

    /// Generates a new UUID v4 `Idempotency-Key` header value (36 printable ASCII chars).
    public static func newIdempotencyKey() -> String {
        UUID().uuidString.lowercased()
    }

    /// Ensures a valid `1..128` printable ASCII `Idempotency-Key` header value.
    public static func sanitizeIdempotencyKey(_ raw: String?) -> String {
        let filtered = (raw ?? "")
            .unicodeScalars
            .filter { $0.value >= 0x20 && $0.value <= 0x7E }
            .map(String.init)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if filtered.isEmpty {
            return newIdempotencyKey()
        }
        return String(filtered.prefix(128))
    }

    /// Mirrors backend `normalizeCrmPhone` (`^0[0-9]{9,10}$`, supporting `+84` / `84`, spaces, dots, hyphens, parens).
    public static func normalizePhone(_ raw: String?) -> String? {
        guard let raw else { return nil }
        if containsSingleLineControlChar(raw) { return nil }
        var cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "-", with: "")
        if cleaned.hasPrefix("+84") {
            cleaned = "0" + String(cleaned.dropFirst(3))
        } else if cleaned.hasPrefix("84") && (cleaned.count == 10 || cleaned.count == 11 || cleaned.count == 12) {
            let rest = String(cleaned.dropFirst(2))
            if rest.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }) {
                cleaned = "0" + rest
            }
        }
        guard cleaned.hasPrefix("0"),
              cleaned.count == 10 || cleaned.count == 11,
              cleaned.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 })
        else {
            return nil
        }
        return cleaned
    }

    /// Normalizes a 12-digit Vietnamese CCCD string preserving leading zeros and rejecting `000000000000`.
    public static func normalizeCccd12(_ raw: String?) -> String? {
        DirectEntryContract.normalizeCccd12(raw)
    }

    /// Normalizes an exact VN phone or 12-digit CCCD lookup key, rejecting wildcard chars (`%`, `_`, `*`).
    public static func normalizeDisputeLookupKey(_ raw: String?) -> String? {
        guard let raw, !containsSingleLineControlChar(raw) else { return nil }
        if raw.contains("%") || raw.contains("_") || raw.contains("*") {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let cccd = normalizeCccd12(trimmed) {
            return cccd
        }
        return normalizePhone(trimmed)
    }

    /// Mirrors `PROJECT_ID_PATTERN = /^[a-zA-Z0-9][a-zA-Z0-9._:-]{0,127}$/`.
    public static func normalizeProjectId(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 128 else { return nil }
        let scalars = Array(trimmed.unicodeScalars)
        guard let first = scalars.first, isAsciiAlnum(first) else { return nil }
        for scalar in scalars {
            let v = scalar.value
            let ok = isAsciiAlnum(scalar) || v == 0x2E || v == 0x5F || v == 0x3A || v == 0x2D
            if !ok { return nil }
        }
        return trimmed
    }

    public static func isValidProjectId(_ raw: String?) -> Bool {
        normalizeProjectId(raw) != nil
    }

    public static func sanitizeSingleLine(_ raw: String?, maxLength: Int, collapseSpaces: Bool = false) -> String? {
        guard let raw, !containsSingleLineControlChar(raw) else { return nil }
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if collapseSpaces {
            trimmed = trimmed.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        }
        guard !trimmed.isEmpty, trimmed.count <= maxLength else { return nil }
        return trimmed
    }

    public static func sanitizeMultiline(_ raw: String?, maxLength: Int) -> String? {
        guard let raw, !containsMultilineControlChar(raw) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxLength else { return nil }
        return trimmed
    }

    public static func normalizeIsoDatetime(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let isoWithFrac = ISO8601DateFormatter()
        isoWithFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = isoWithFrac.date(from: trimmed) {
            return isoWithFrac.string(from: parsed)
        }
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]
        if let parsed = isoPlain.date(from: trimmed) {
            return isoPlain.string(from: parsed)
        }
        return nil
    }

    public static func canMutateCycleTags(
        canManageCrm: Bool,
        queueState: CrmQueueState,
        phoneMasked: Bool
    ) -> Bool {
        if canManageCrm { return true }
        return !phoneMasked && queueState == .assigned
    }

    public static func canQuickMoveCycleStage(
        canManageCrm: Bool,
        queueState: CrmQueueState,
        phoneMasked: Bool,
        stage: CrmStage
    ) -> Bool {
        if queueState == .closed { return false }
        if stage.isQuickMoveLocked { return false }
        if canManageCrm { return true }
        return !phoneMasked && queueState == .assigned
    }

    private static func containsSingleLineControlChar(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }

    private static func containsMultilineControlChar(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            ($0.value < 0x20 && $0.value != 0x09 && $0.value != 0x0A && $0.value != 0x0D) || $0.value == 0x7F
        }
    }

    private static func isAsciiAlnum(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A)
    }

    // MARK: Request Query & Payload Builders (NEVER put `idempotency_key` in body!)

    public static func buildLeadsQueryItems(
        _ query: CrmLeadsQuery,
        isAgentOnly: Bool = false
    ) -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        let safePage = min(max(query.page, 1), 10_000)
        let safePageSize = min(max(query.pageSize, 1), 100)
        items.append(URLQueryItem(name: "page", value: String(safePage)))
        items.append(URLQueryItem(name: "page_size", value: String(safePageSize)))

        if isAgentOnly {
            // Agent-only ALWAYS forces `pool_view=MINE` and never requests vendor bucket/origin.
            items.append(URLQueryItem(name: "pool_view", value: CrmPoolView.mine.rawValue))
        } else {
            if let poolView = query.poolView {
                items.append(URLQueryItem(name: "pool_view", value: poolView.rawValue))
            }
            if let poolBucket = query.poolBucket {
                items.append(URLQueryItem(name: "pool_bucket", value: poolBucket.rawValue))
            }
            if let originKind = query.offboardingOriginKind {
                items.append(URLQueryItem(name: "offboarding_origin_kind", value: originKind.rawValue))
            }
        }

        if let queueState = query.queueState {
            items.append(URLQueryItem(name: "queue_state", value: queueState.rawValue))
        }
        if let stage = query.stage {
            items.append(URLQueryItem(name: "stage", value: stage.rawValue))
        }
        if let sourceChannel = query.sourceChannel {
            items.append(URLQueryItem(name: "source_channel", value: sourceChannel.rawValue))
        }
        if !isAgentOnly, let assignedId = normalizeUuid(query.assignedAppUserId) {
            items.append(URLQueryItem(name: "assigned_app_user_id", value: assignedId))
        }
        if let projectId = normalizeProjectId(query.targetProjectId) {
            items.append(URLQueryItem(name: "target_project_id", value: projectId))
        }
        if let parkId = normalizeUuid(query.targetIndustrialParkId) {
            items.append(URLQueryItem(name: "target_industrial_park_id", value: parkId))
        }
        if let campaignId = normalizeUuid(query.campaignId) {
            items.append(URLQueryItem(name: "campaign_id", value: campaignId))
        }
        if let search = sanitizeSingleLine(query.search, maxLength: 120) {
            items.append(URLQueryItem(name: "search", value: search))
        }
        if query.onlyOverdue {
            items.append(URLQueryItem(name: "only_overdue", value: "true"))
        }
        if query.onlyNewInbound {
            items.append(URLQueryItem(name: "only_new_inbound", value: "true"))
        }
        if query.onlyReappliedDnc {
            items.append(URLQueryItem(name: "only_reapplied_dnc", value: "true"))
        }
        let validTagIds = Array(Set(query.tagIds.compactMap { normalizeUuid($0) })).sorted()
        if !validTagIds.isEmpty {
            items.append(URLQueryItem(name: "tag_ids", value: validTagIds.prefix(50).joined(separator: ",")))
        }
        if let scheduleFilter = query.scheduleFilter {
            items.append(URLQueryItem(name: "schedule_filter", value: scheduleFilter.rawValue))
        }
        if let minOffDays = query.minOffDays, minOffDays >= 0, minOffDays <= 3650 {
            items.append(URLQueryItem(name: "min_off_days", value: String(minOffDays)))
        }
        if let onlyWithPhone = query.onlyWithPhone {
            items.append(URLQueryItem(name: "only_with_phone", value: onlyWithPhone ? "true" : "false"))
        }
        if query.onlyStopCareProposed {
            items.append(URLQueryItem(name: "only_stop_care_proposed", value: "true"))
        }
        if let stopCareReason = query.stopCareReasonCode {
            items.append(URLQueryItem(name: "stop_care_reason_code", value: stopCareReason.rawValue))
        }
        if let sourceBranchId = sanitizeSingleLine(query.sourceBranchId, maxLength: 128) {
            items.append(URLQueryItem(name: "source_branch_id", value: sourceBranchId))
        }
        if let sourceChannelAccountId = sanitizeSingleLine(query.sourceChannelAccountId, maxLength: 128) {
            items.append(URLQueryItem(name: "source_channel_account_id", value: sourceChannelAccountId))
        }
        return items
    }

    /// Strict body for `POST /api/crm/leads/phone-check` (`z.strictObject({ phone })`, NO `idempotency_key`).
    public static func buildPhoneCheckPayload(phone: String) -> [String: Any]? {
        guard let normalized = normalizePhone(phone) else { return nil }
        return ["phone": normalized]
    }

    /// Strict body for `POST /api/crm/leads` (Header-only `Idempotency-Key`).
    public static func buildCreateLeadPayload(_ input: CrmCreateLeadInput) -> Result<[String: Any], CrmValidationFailure> {
        guard let cleanName = sanitizeSingleLine(input.fullName, maxLength: 160, collapseSpaces: true) else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Vui lòng nhập họ tên ứng viên hợp lệ."))
        }
        guard let cleanPhone = normalizePhone(input.phone) else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Số điện thoại chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0)."))
        }
        let safeChannel = CrmSourceChannel.manualCreateChannels.contains(input.sourceChannel)
            ? input.sourceChannel
            : .manual

        var body: [String: Any] = [
            "full_name": cleanName,
            "phone": cleanPhone,
            "source_channel": safeChannel.rawValue,
            "assign_to_self": input.assignToSelf,
            "is_shared_phone": input.isSharedPhone
        ]
        if let campaignId = normalizeUuid(input.campaignId) {
            body["campaign_id"] = campaignId
        }
        if let desiredProjectId = normalizeProjectId(input.desiredProjectId) {
            body["desired_project_id"] = desiredProjectId
        }
        if let desiredParkId = normalizeUuid(input.desiredIndustrialParkId) {
            body["desired_industrial_park_id"] = desiredParkId
        }
        if let desiredProvinceId = normalizeUuid(input.desiredProvinceId) {
            body["desired_province_id"] = desiredProvinceId
        }
        if let areaText = sanitizeSingleLine(input.areaText, maxLength: 200) {
            body["area_text"] = areaText
        }
        if let demandNote = sanitizeMultiline(input.demandNote, maxLength: 1000) {
            body["demand_note"] = demandNote
        }
        if let birthYear = input.birthYear {
            guard (1940...2020).contains(birthYear) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Năm sinh phải trong khoảng 1940–2020."))
            }
            body["birth_year"] = birthYear
        }
        if let gender = sanitizeSingleLine(input.gender, maxLength: 32) {
            body["gender"] = gender
        }
        return .success(body)
    }

    /// Validates strict digits-only 12-digit CCCD (`^[0-9]{12}$` and `!= "000000000000"`).
    public static func normalizeStrictDigitsCccd12(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 12,
              trimmed.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }),
              trimmed != "000000000000" else {
            return nil
        }
        return trimmed
    }

    /// Normalizes Vietnamese/English gender input for CRM Step 4 (`MALE` | `FEMALE` | `OTHER`).
    public static func normalizeStep4Gender(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let folded = trimmed
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .uppercased()
        switch folded {
        case "MALE", "NAM":
            return "MALE"
        case "FEMALE", "NU":
            return "FEMALE"
        case "OTHER", "KHAC":
            return "OTHER"
        default:
            return nil
        }
    }

    /// Builds Vietnamese notice text for CRM Step 4 phone handling when `!hasLinkedCccd12`.
    public static func formatStep4PrimaryPhoneNotice(primaryPhone: String?, phoneMasked: Bool) -> String {
        let trimmed = (primaryPhone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !HrpMaskedPhone.isMasked(trimmed, phoneMaskedFlag: phoneMasked) {
            return "Mặc định dùng SĐT hiện có (\(trimmed))"
        }
        return "Mặc định dùng SĐT chính đang lưu trên hồ sơ CRM"
    }

    /// Shared Facebook / Fanpage Ads attribution formatter wrapper on `CrmContract`.
    public static func formatCrmAdsSummary(
        entryType: String? = nil,
        fbCampaignName: String? = nil,
        adName: String? = nil,
        quangCao: String? = nil,
        adId: String? = nil,
        quangCaoId: String? = nil
    ) -> CrmAdsSummary {
        HRPBI.formatCrmAdsSummary(
            entryType: entryType,
            fbCampaignName: fbCampaignName,
            adName: adName,
            quangCao: quangCao,
            adId: adId,
            quangCaoId: quangCaoId
        )
    }

    /// Resolves Lead Detail header Fanpage badge & Ads headline (sorting `leadSources` newest-first by `capturedAt`, skipping empty headlines, with fallback to `cycle`).
    public static func resolveLeadDetailHeaderAttribution(
        cycle: CrmCareCycleDetailCycle,
        leadSources: [CrmLeadSource]
    ) -> (fanpageName: String?, adsHeadline: String?) {
        let sorted: [CrmLeadSource] = leadSources.sorted { $0.capturedAt > $1.capturedAt }
        let cycleChannelTrimmed: String = (cycle.sourceChannelName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cycleChannelFallback: String? = cycleChannelTrimmed.isEmpty ? nil : cycleChannelTrimmed
        let fanpageName: String? = sorted.compactMap { $0.parsedContext.resolvedPageName }.first ?? cycleChannelFallback

        let sourceHeadline: String? = sorted.compactMap { $0.adsSummary.headline }.first
        let adsHeadline: String?
        if let sourceHeadline {
            adsHeadline = sourceHeadline
        } else {
            adsHeadline = HRPBI.formatCrmAdsSummary(
                entryType: cycle.latestEntryType,
                fbCampaignName: cycle.latestFbCampaignName,
                adName: cycle.latestAdName,
                adId: cycle.latestAdId
            ).headline
        }
        return (fanpageName, adsHeadline)
    }

    /// Formats Timeline (`Nguồn`) item subtitle: `Trang: <pageName> · <entryTypeLabel> · Quảng cáo: <headline>`.
    public static func formatLeadSourceTimelineSubtitle(_ source: CrmLeadSource) -> String? {
        let summary = source.adsSummary
        var parts: [String] = []
        if let pageName = source.parsedContext.resolvedPageName {
            parts.append("Trang: \(pageName)")
        }
        if let entryLabel = summary.entryTypeLabel {
            parts.append(entryLabel)
        }
        if let headline = summary.headline {
            parts.append("Quảng cáo: \(headline)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Body builder for `POST /api/crm/leads/{careCycleId}/convert-tier1`.
    /// - When `useLinkedWorkerCccd == true` (`hasLinkedCccd12 == true`): preserves linked-profile contract (`target_project_id`, `use_linked_worker_cccd: true`, optional `note`).
    /// - When `useLinkedWorkerCccd == false` (`!hasLinkedCccd12`): validates required root profile fields (`cccd`, `display_name`, `date_of_birth`, `gender`, `target_project_id`) and encodes explicit `NSNull()` for blank `phone`, `address`, `note` + `idempotency_key`.
    public static func buildConvertTier1Payload(
        targetProjectId: String,
        useLinkedWorkerCccd: Bool,
        cccd: String? = nil,
        displayName: String? = nil,
        dateOfBirth: String? = nil,
        gender: String? = nil,
        phone: String? = nil,
        address: String? = nil,
        note: String? = nil,
        idempotencyKey: String? = nil
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard let cleanProjectId = normalizeProjectId(targetProjectId) else {
            return .failure(CrmValidationFailure(code: "TARGET_PROJECT_REQUIRED", message: CrmLabels.errorMessage(forCode: "TARGET_PROJECT_REQUIRED")))
        }

        if useLinkedWorkerCccd {
            var body: [String: Any] = [
                "target_project_id": cleanProjectId,
                "use_linked_worker_cccd": true
            ]
            if let cleanName = sanitizeSingleLine(displayName, maxLength: 160, collapseSpaces: true) {
                body["display_name"] = cleanName
            }
            if let cleanNote = sanitizeMultiline(note, maxLength: 1000) {
                body["note"] = cleanNote
            }
            return .success(body)
        }

        guard let cleanCccd = normalizeStrictDigitsCccd12(cccd) else {
            return .failure(CrmValidationFailure(
                code: "WORKER_CCCD_12_INVALID",
                message: "Số CCCD phải chỉ gồm chữ số, đúng 12 chữ số và khác 000000000000."
            ))
        }
        guard let cleanName = sanitizeSingleLine(displayName, maxLength: 160, collapseSpaces: true) else {
            return .failure(CrmValidationFailure(
                code: "WORKER_DISPLAY_NAME_INVALID",
                message: CrmLabels.errorMessage(forCode: "WORKER_DISPLAY_NAME_INVALID")
            ))
        }
        let trimmedDob = dateOfBirth?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedDob.isEmpty,
              let isoDob = DirectEntryContract.normalizeValidCalendarIsoDate(trimmedDob) else {
            return .failure(CrmValidationFailure(
                code: "WORKER_DOB_REQUIRED",
                message: "Vui lòng chọn ngày sinh hợp lệ."
            ))
        }
        guard let normalizedGender = normalizeStep4Gender(gender) else {
            return .failure(CrmValidationFailure(
                code: "WORKER_GENDER_REQUIRED",
                message: "Vui lòng chọn giới tính (Nam, Nữ hoặc Khác)."
            ))
        }

        let trimmedPhone: String = phone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let phonePayloadValue: Any
        if trimmedPhone.isEmpty {
            phonePayloadValue = NSNull()
        } else if trimmedPhone.contains("*") || containsSingleLineControlChar(trimmedPhone) {
            return .failure(CrmValidationFailure(
                code: "WORKER_PHONE_INVALID",
                message: "Số điện thoại phụ không hợp lệ (không được gửi SĐT đang bị ẩn ***)."
            ))
        } else if let normalizedPhone = normalizePhone(trimmedPhone) {
            phonePayloadValue = normalizedPhone
        } else {
            return .failure(CrmValidationFailure(
                code: "WORKER_PHONE_INVALID",
                message: "Số điện thoại phụ chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0)."
            ))
        }

        let addressPayloadValue: Any = sanitizeSingleLine(address, maxLength: 500) ?? NSNull()
        let notePayloadValue: Any = sanitizeMultiline(note, maxLength: 1000) ?? NSNull()
        let resolvedIdemKey = sanitizeIdempotencyKey(idempotencyKey)

        let body: [String: Any] = [
            "cccd": cleanCccd,
            "display_name": cleanName,
            "date_of_birth": isoDob,
            "gender": normalizedGender,
            "phone": phonePayloadValue,
            "address": addressPayloadValue,
            "target_project_id": cleanProjectId,
            "note": notePayloadValue,
            "idempotency_key": resolvedIdemKey
        ]
        return .success(body)
    }

    /// Strict body for `POST /api/crm/leads/{careCycleId}/attempts` (Header-only `Idempotency-Key`).
    /// Strips `CLOSED_NO_CONVERT` and `mark_do_not_contact` / `dnc_reason` / `close_*` when `isAgentOnly == true`.
    public static func buildLogAttemptPayload(
        expectedVersion: Int,
        channel: CrmAttemptChannel,
        outcome: CrmAttemptOutcome,
        direction: CrmAttemptDirection = .outbound,
        isMeaningfulTwoWay: Bool? = nil,
        nextStage: CrmStage? = nil,
        nextFollowUpAt: String? = nil,
        note: String? = nil,
        closeReasonCode: String? = nil,
        closeNote: String? = nil,
        markDoNotContact: Bool = false,
        dncReason: String? = nil,
        isAgentOnly: Bool = false
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard expectedVersion >= 1 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Phiên bản hồ sơ không hợp lệ."))
        }
        if isAgentOnly && outcome == .connectedDoNotContact {
            return .failure(CrmValidationFailure(
                code: "CRM_FORBIDDEN",
                message: "Nhân viên CRM không có quyền đánh dấu Không liên hệ (DNC)."
            ))
        }

        let effectiveMarkDnc = isAgentOnly ? false : markDoNotContact
        var effectiveNextStage: CrmStage? = nextStage
        if let candidate = effectiveNextStage {
            if isAgentOnly && candidate == .closedNoConvert {
                effectiveNextStage = nil
            } else if !CrmStage.mutableStages.contains(candidate) {
                effectiveNextStage = nil
            }
        }

        var body: [String: Any] = [
            "expected_version": expectedVersion,
            "channel": channel.rawValue,
            "direction": direction.rawValue,
            "outcome_code": outcome.rawValue,
            "is_meaningful_two_way": isMeaningfulTwoWay ?? outcome.isMeaningfulTwoWayDefault,
            "mark_do_not_contact": effectiveMarkDnc
        ]

        if let cleanNote = sanitizeMultiline(note, maxLength: 2000) {
            body["summary_note"] = cleanNote
        }
        if let rawFollowUp = nextFollowUpAt?.trimmingCharacters(in: .whitespacesAndNewlines), !rawFollowUp.isEmpty {
            guard let isoFollowUp = normalizeIsoDatetime(rawFollowUp) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Thời gian hẹn gọi lại chưa đúng định dạng."))
            }
            body["next_action_due_at"] = isoFollowUp
        }
        if let effectiveNextStage {
            body["new_stage"] = effectiveNextStage.rawValue
        }
        if !isAgentOnly {
            if let cleanCloseCode = sanitizeSingleLine(closeReasonCode, maxLength: 64) {
                body["close_reason_code"] = cleanCloseCode
            }
            if let cleanCloseNote = sanitizeMultiline(closeNote, maxLength: 1000) {
                body["close_note"] = cleanCloseNote
            }
            if effectiveMarkDnc, let cleanDncReason = sanitizeSingleLine(dncReason, maxLength: 500) {
                body["dnc_reason"] = cleanDncReason
            }
        }
        return .success(body)
    }

    /// Strict body for `POST`-only `/api/crm/leads/{careCycleId}/appointments` (Header-only `Idempotency-Key`).
    /// Omits `appointment_id` and `expected_version` when creating; requires both (`expectedVersion >= 1`) when updating.
    public static func buildSaveAppointmentPayload(
        appointmentId: String? = nil,
        expectedVersion: Int? = nil,
        appointmentKind: CrmAppointmentKind = .interview,
        scheduledAt: String,
        projectId: String? = nil,
        industrialParkId: String? = nil,
        handoffPhone: String? = nil,
        note: String? = nil,
        status: CrmAppointmentStatus = .scheduled
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard let cleanScheduledAt = normalizeIsoDatetime(scheduledAt) else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Thời gian lịch hẹn chưa đúng định dạng hợp lệ."))
        }

        var body: [String: Any] = [
            "appointment_kind": appointmentKind.rawValue,
            "status": status.rawValue,
            "scheduled_at": cleanScheduledAt
        ]

        let trimmedApptId = appointmentId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedApptId.isEmpty {
            guard let cleanApptId = normalizeUuid(trimmedApptId) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã lịch hẹn không hợp lệ."))
            }
            guard let expectedVersion, expectedVersion >= 1 else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Thiếu phiên bản lịch hẹn khi cập nhật."))
            }
            body["appointment_id"] = cleanApptId
            body["expected_version"] = expectedVersion
        }

        if let rawProject = projectId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawProject.isEmpty {
            guard let cleanProject = normalizeProjectId(rawProject) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã dự án mục tiêu không hợp lệ."))
            }
            body["target_project_id"] = cleanProject
        }
        if let rawPark = industrialParkId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawPark.isEmpty {
            guard let cleanPark = normalizeUuid(rawPark) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã khu công nghiệp không hợp lệ."))
            }
            body["target_industrial_park_id"] = cleanPark
        }
        if let rawHandoffPhone = handoffPhone?.trimmingCharacters(in: .whitespacesAndNewlines), !rawHandoffPhone.isEmpty {
            guard let cleanPhone = normalizePhone(rawHandoffPhone) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Số điện thoại bàn giao lịch hẹn chưa hợp lệ."))
            }
            body["handoff_phone"] = cleanPhone
        }
        if let cleanNote = sanitizeMultiline(note, maxLength: 1000) {
            body["note"] = cleanNote
        }

        return .success(body)
    }

    /// Strict body for `POST /api/crm/leads/tags` (Header-only `Idempotency-Key`).
    public static func buildUpdateLeadTagsPayload(
        careCycleIds: [String],
        mode: CrmTagMode = .set,
        tagIds: [String]
    ) -> Result<[String: Any], CrmValidationFailure> {
        let cleanCycles = careCycleIds.compactMap { normalizeUuid($0) }
        guard !cleanCycles.isEmpty, cleanCycles.count == careCycleIds.count, cleanCycles.count <= 100 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Danh sách hồ sơ gắn nhãn không hợp lệ."))
        }
        let cleanTags = tagIds.compactMap { normalizeUuid($0) }
        guard cleanTags.count == tagIds.count, cleanTags.count <= 50 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Danh sách nhãn phân loại không hợp lệ."))
        }
        return .success([
            "care_cycle_ids": cleanCycles,
            "tag_ids": cleanTags,
            "mode": mode.rawValue
        ])
    }

    /// Strict body for `POST /api/crm/leads/stop-care` (Header-only `Idempotency-Key`).
    public static func buildStopCarePayload(
        careCycleIds: [String],
        action: CrmStopCareAction,
        reason: CrmStopCareReasonCode? = nil,
        note: String? = nil,
        isAgentOnly: Bool = false
    ) -> Result<[String: Any], CrmValidationFailure> {
        let cleanCycles = careCycleIds.compactMap { normalizeUuid($0) }
        guard !cleanCycles.isEmpty, cleanCycles.count == careCycleIds.count, cleanCycles.count <= 100 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Danh sách hồ sơ ngừng chăm sóc không hợp lệ."))
        }
        if isAgentOnly && !CrmStopCareAction.agentActions.contains(action) {
            return .failure(CrmValidationFailure(code: "CRM_FORBIDDEN", message: CrmLabels.errorMessage(forCode: "CRM_FORBIDDEN")))
        }
        if isAgentOnly, let reason, !CrmStopCareReasonCode.agentReasons.contains(reason) {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Lý do ngừng chăm sóc không thuộc phạm vi chuyên viên tư vấn."))
        }
        if action == .proposeStopCare {
            guard cleanCycles.count <= 20 else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mỗi lần đề xuất tối đa 20 hồ sơ."))
            }
            guard reason != nil else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Vui lòng chọn lý do đề xuất ngừng chăm sóc."))
            }
        }
        var body: [String: Any] = [
            "action": action.rawValue,
            "care_cycle_ids": cleanCycles
        ]
        if let reason {
            body["reason_code"] = reason.rawValue
        }
        if let cleanNote = sanitizeMultiline(note, maxLength: 500) {
            body["note"] = cleanNote
        }
        return .success(body)
    }

    /// Strict body for `POST /api/crm/leads/{careCycleId}/acknowledge-mismatch` (Header-only `Idempotency-Key`).
    public static func buildAcknowledgeMismatchPayload(note: String? = nil) -> [String: Any] {
        var body: [String: Any] = [:]
        if let cleanNote = sanitizeMultiline(note, maxLength: 500) {
            body["note"] = cleanNote
        }
        return body
    }

    /// Strict body for `POST /api/crm/disputes` (Header-only `Idempotency-Key`).
    /// Backend requires `entry_id` (UUID), `reason` (`10...1500` chars), and optional `care_cycle_id` (UUID).
    public static func buildCreateDisputePayload(
        entryId: String,
        reason: String,
        careCycleId: String? = nil
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard let cleanEntryId = normalizeUuid(entryId) else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Thiếu mã hồ sơ dự án hợp lệ để mở khiếu nại."))
        }
        guard let cleanReason = sanitizeMultiline(reason, maxLength: 1500), cleanReason.count >= 10 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Lý do khiếu nại phải từ 10 đến 1.500 ký tự."))
        }
        var body: [String: Any] = [
            "entry_id": cleanEntryId,
            "reason": cleanReason
        ]
        if let rawCycle = careCycleId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawCycle.isEmpty {
            guard let cleanCycleId = normalizeUuid(rawCycle) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã hồ sơ chăm sóc không hợp lệ."))
            }
            body["care_cycle_id"] = cleanCycleId
        }
        return .success(body)
    }

    /// Strict empty body for `POST /api/crm/leads/{careCycleId}/recheck-dispute` (Header-only `Idempotency-Key`).
    public static func buildRecheckDisputePayload() -> [String: Any] {
        [:]
    }

    /// Strict query items for `GET /api/crm/handoffs` — ONLY optional `project_id` (NEVER `status`, `page`, `page_size`).
    public static func buildHandoffsQueryItems(projectId: String? = nil) -> [URLQueryItem] {
        guard let cleanProjectId = normalizeProjectId(projectId) else {
            return []
        }
        return [URLQueryItem(name: "project_id", value: cleanProjectId)]
    }

    /// Strict body for `POST /api/crm/handoffs/{conversionId}/reject` (`reason` `3...500` chars, Header-only `Idempotency-Key`).
    public static func buildRejectHandoffPayload(reason: String) -> Result<[String: Any], CrmValidationFailure> {
        guard let cleanReason = sanitizeMultiline(reason, maxLength: 500), cleanReason.count >= 3 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Lý do từ chối tiếp nhận phải từ 3 đến 500 ký tự."))
        }
        return .success(["reason": cleanReason])
    }

    /// Strict query items for `GET /api/crm/disputes` — ONLY `page`, `page_size`, and optional `status` (NEVER `project_id`).
    public static func buildDisputesQueryItems(
        page: Int = 1,
        pageSize: Int = 20,
        status: CrmDisputeStatusFilter? = nil
    ) -> [URLQueryItem] {
        let safePage = min(max(page, 1), 10_000)
        let safePageSize = min(max(pageSize, 1), 100)
        var items: [URLQueryItem] = [
            URLQueryItem(name: "page", value: String(safePage)),
            URLQueryItem(name: "page_size", value: String(safePageSize))
        ]
        if let status {
            items.append(URLQueryItem(name: "status", value: status.rawValue))
        }
        return items
    }

    /// Strict body for `POST /api/crm/disputes/lookup` (`z.strictObject`, NO `idempotency_key`).
    public static func buildLookupDisputesPayload(
        phoneOrCccd: String? = nil,
        careCycleId: String? = nil
    ) -> Result<[String: Any], CrmValidationFailure> {
        var body: [String: Any] = [:]
        if let rawKey = phoneOrCccd?.trimmingCharacters(in: .whitespacesAndNewlines), !rawKey.isEmpty {
            guard let cleanKey = normalizeDisputeLookupKey(rawKey) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Vui lòng nhập đúng số điện thoại Việt Nam hoặc CCCD 12 chữ số (không dùng ký tự đại diện)."))
            }
            body["phone_or_cccd"] = cleanKey
        }
        if let rawCycle = careCycleId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawCycle.isEmpty {
            guard let cleanCycleId = normalizeUuid(rawCycle) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã hồ sơ chăm sóc không hợp lệ."))
            }
            body["care_cycle_id"] = cleanCycleId
        }
        guard !body.isEmpty else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Vui lòng nhập số điện thoại/CCCD hoặc chọn hồ sơ chăm sóc để tra cứu."))
        }
        return .success(body)
    }

    /// Strict body for `POST /api/crm/disputes/{disputeId}/qlda-respond` (Header-only `Idempotency-Key`).
    /// Requires `note` (`3...1000` chars) when `decision == .declined`.
    public static func buildQldaRespondDisputePayload(
        decision: CrmQldaDisputeDecision,
        note: String? = nil
    ) -> Result<[String: Any], CrmValidationFailure> {
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if decision == .declined {
            guard let cleanNote = sanitizeMultiline(trimmedNote, maxLength: 1000), cleanNote.count >= 3 else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Khi không đồng ý, vui lòng nhập lý do từ 3 đến 1.000 ký tự."))
            }
            return .success([
                "decision": decision.rawValue,
                "note": cleanNote
            ])
        }
        var body: [String: Any] = ["decision": decision.rawValue]
        if !trimmedNote.isEmpty {
            guard let cleanNote = sanitizeMultiline(trimmedNote, maxLength: 1000) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Ghi chú phản hồi không hợp lệ hoặc vượt quá 1.000 ký tự."))
            }
            body["note"] = cleanNote
        }
        return .success(body)
    }

    /// Strict body for `POST /api/crm/disputes/{disputeId}/resolve` (Header-only `Idempotency-Key`).
    /// Uses strictly `APPROVE_CLAIMANT` | `REJECT`, `expected_version >= 1`, and `resolution_note` (`3...1500` chars).
    public static func buildResolveDisputePayload(
        expectedVersion: Int,
        decision: CrmDisputeResolveDecision,
        note: String
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard expectedVersion >= 1 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Phiên bản khiếu nại không hợp lệ."))
        }
        guard let cleanNote = sanitizeMultiline(note, maxLength: 1500), cleanNote.count >= 3 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Ghi chú quyết định phải từ 3 đến 1.500 ký tự."))
        }
        return .success([
            "expected_version": expectedVersion,
            "decision": decision.rawValue,
            "resolution_note": cleanNote
        ])
    }

    /// Strict body for `POST /api/crm/presets` (Header-only `Idempotency-Key`).
    public static func buildSavePresetPayload(
        name: String,
        filters: [String: CrmJsonValue],
        presetId: String? = nil,
        expectedVersion: Int? = nil,
        scopeKind: CrmPresetScope = .personal
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard let cleanName = sanitizeSingleLine(name, maxLength: 120) else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Tên bộ lọc phải từ 1 đến 120 ký tự."))
        }
        var payloadObj: [String: Any] = [:]
        for (k, v) in filters {
            payloadObj[k] = v.toAny()
        }
        var body: [String: Any] = [
            "name": cleanName,
            "scope_kind": scopeKind.rawValue,
            "filter_payload": payloadObj
        ]
        let trimmedPresetId = presetId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedPresetId.isEmpty {
            guard let cleanId = normalizeUuid(trimmedPresetId) else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã bộ lọc không hợp lệ."))
            }
            guard let expectedVersion, expectedVersion >= 1 else {
                return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Thiếu phiên bản bộ lọc khi cập nhật."))
            }
            body["preset_id"] = cleanId
            body["expected_version"] = expectedVersion
        }
        return .success(body)
    }

    public static func buildDeletePresetQueryItems(expectedVersion: Int) -> [URLQueryItem] {
        [URLQueryItem(name: "expected_version", value: String(expectedVersion))]
    }

    public static func buildNotificationsQueryItems(limit: Int = 30) -> [URLQueryItem] {
        let safeLimit = min(max(limit, 1), 100)
        return [URLQueryItem(name: "limit", value: String(safeLimit))]
    }

    /// Strict body for `POST /api/crm/notifications` (`z.strictObject`, NO `idempotency_key`).
    public static func buildMarkNotificationsReadPayload(
        notificationIds: [String]
    ) -> Result<[String: Any], CrmValidationFailure> {
        let cleanIds = notificationIds.compactMap { normalizeUuid($0) }
        guard !cleanIds.isEmpty, cleanIds.count == notificationIds.count, cleanIds.count <= 200 else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Danh sách thông báo cần đánh dấu không hợp lệ."))
        }
        return .success(["notification_ids": cleanIds])
    }

    /// Strict body for `POST /api/crm/notifications` mark-all (`z.strictObject`, NO `idempotency_key`).
    public static func buildMarkAllNotificationsReadPayload() -> [String: Any] {
        ["mark_all": true]
    }

    // MARK: Deep-Link Parser

    public static func parseNotificationDeepLink(
        path: String,
        careCycleId: String? = nil,
        appointmentId: String? = nil,
        disputeId: String? = nil,
        projectId: String? = nil
    ) -> CrmNotificationDeepLinkTarget {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let components = URLComponents(string: trimmed)
        let cleanPath = (components?.path ?? trimmed).lowercased()
        var queryMap: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            if let value = item.value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                queryMap[item.name.lowercased()] = value
            }
        }
        let tabParam = queryMap["tab"]?.lowercased()
        let queryProjectId = normalizeProjectId(queryMap["project_id"] ?? projectId)

        // Direct handoff inbox links: `/workforce/workers?tab=crm-handoff` or `/direct-entry/workers?tab=crm-handoff`
        if (cleanPath == "/workforce/workers" || cleanPath == "/direct-entry/workers")
            && tabParam == "crm-handoff" {
            return .handoffInbox(projectId: queryProjectId)
        }
        if tabParam == "crm-handoff" || cleanPath.contains("/crm/handoffs") {
            return .handoffInbox(projectId: queryProjectId)
        }

        if let resolvedDisputeId = normalizeUuid(queryMap["dispute_id"] ?? disputeId) {
            return .dispute(disputeId: resolvedDisputeId)
        }
        if tabParam == "disputes" || cleanPath.contains("/crm/disputes") {
            return .dispute(disputeId: normalizeUuid(disputeId))
        }

        if let resolvedApptId = normalizeUuid(queryMap["appointment_id"] ?? appointmentId),
           cleanPath.contains("appointment") {
            return .appointment(
                careCycleId: normalizeUuid(queryMap["care_cycle_id"] ?? careCycleId),
                appointmentId: resolvedApptId
            )
        }

        // `/crm/inbox`, `/crm/inbox/<uuid>`, `?conversation_id=<uuid>`, or `/crm/inbox?care_cycle_id=<uuid>&contact_id=<uuid>`
        if cleanPath == "/crm/inbox" || cleanPath.hasPrefix("/crm/inbox/") || tabParam == "inbox" {
            var convId = normalizeUuid(queryMap["conversation_id"] ?? queryMap["conversationid"])
            if convId == nil, cleanPath.hasPrefix("/crm/inbox/") {
                let suffix = String(cleanPath.dropFirst("/crm/inbox/".count))
                    .split(separator: "/")
                    .first
                    .map(String.init)
                convId = normalizeUuid(suffix)
            }
            let cycleFromInbox = normalizeUuid(queryMap["care_cycle_id"] ?? queryMap["carecycleid"] ?? careCycleId)
            let contactFromInbox = normalizeUuid(queryMap["contact_id"] ?? queryMap["contactid"])
            return .inbox(
                conversationId: convId,
                careCycleId: cycleFromInbox,
                contactId: contactFromInbox
            )
        }
        if let convFromQuery = normalizeUuid(queryMap["conversation_id"]) {
            return .inbox(
                conversationId: convFromQuery,
                careCycleId: normalizeUuid(queryMap["care_cycle_id"] ?? careCycleId),
                contactId: normalizeUuid(queryMap["contact_id"])
            )
        }

        // `/crm/leads/<uuid>` or `?care_cycle_id=<uuid>`
        if let cycleFromQuery = normalizeUuid(queryMap["care_cycle_id"] ?? queryMap["lead_id"]) {
            return .leadDetail(careCycleId: cycleFromQuery)
        }
        if cleanPath.hasPrefix("/crm/leads/") {
            let suffix = String(cleanPath.dropFirst("/crm/leads/".count))
                .split(separator: "/")
                .first
                .map(String.init)
            if let uuid = normalizeUuid(suffix) {
                return .leadDetail(careCycleId: uuid)
            }
        }
        if let resolvedCycleId = normalizeUuid(careCycleId) {
            return .leadDetail(careCycleId: resolvedCycleId)
        }
        if cleanPath == "/crm" || cleanPath.hasPrefix("/crm/") {
            return .crmHome
        }
        return .unknown(path: trimmed)
    }

    // MARK: Response Parsers

    private static func unwrapData(_ root: [String: Any]) -> [String: Any] {
        (root["data"] as? [String: Any]) ?? root
    }

    private static func parseOptionalBool(_ dict: [String: Any], _ key: String) -> Bool? {
        guard let raw = dict[key], !(raw is NSNull) else { return nil }
        if let b = raw as? Bool { return b }
        if let n = raw as? NSNumber { return n.boolValue }
        if let s = raw as? String {
            let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if ["true", "1", "yes"].contains(lower) { return true }
            if ["false", "0", "no"].contains(lower) { return false }
        }
        return nil
    }

    public static func formatHcmShortDateTime(_ iso: String?) -> String? {
        guard let raw = iso?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let epochMs = AttendanceTimeAnchorManager.parseIso8601ToEpochMs(raw) else {
            return nil
        }
        let date = Date(timeIntervalSince1970: Double(epochMs) / 1000.0)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        df.dateFormat = "dd/MM HH:mm"
        return df.string(from: date)
    }

    public static func formatHcmRelativeAge(_ iso: String?, now: Date = Date()) -> String? {
        guard let raw = iso?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let epochMs = AttendanceTimeAnchorManager.parseIso8601ToEpochMs(raw) else {
            return nil
        }
        let diffSeconds = max(0, Int64(now.timeIntervalSince1970) - (epochMs / 1000))
        if diffSeconds < 60 {
            return "vừa xong"
        }
        let diffMinutes = diffSeconds / 60
        if diffMinutes < 60 {
            return "\(diffMinutes) phút trước"
        }
        let diffHours = diffMinutes / 60
        if diffHours < 24 {
            return "\(diffHours) giờ trước"
        }
        let diffDays = diffHours / 24
        return "\(diffDays) ngày trước"
    }

    public static func parseAccessContext(_ root: [String: Any]) -> CrmAccessContext {
        let data = unwrapData(root)
        let canManage = data.optBool("can_manage_crm")
        let canResolve = parseOptionalBool(data, "can_resolve_disputes") ?? canManage
        let roles = data.optStringArray("roles").compactMap { CrmRoleCode.fromRaw($0) }
        let managedBranchIds = data.optStringArray("managed_branch_ids")
        let managedBranches: [CrmBranchRef] = data.optObjectArray("managed_branches").compactMap { obj in
            let id = obj.optString("branch_id", "id")
            guard !id.isEmpty else { return nil }
            let code = obj.optString("branch_code", "code")
            let name = obj.optString("display_name", "name", defaultValue: id)
            return CrmBranchRef(branchId: id, branchCode: code, displayName: name)
        }
        return CrmAccessContext(
            canAccess: data.optBool("can_access"),
            isFullAdmin: data.optBool("is_full_admin"),
            roles: roles,
            canOperateLeads: data.optBool("can_operate_leads"),
            canSelfClaimQueue: data.optBool("can_self_claim_queue"),
            canManageCrm: canManage,
            canResolveDisputes: canResolve,
            canAdminCrm: data.optBool("can_admin_crm"),
            canViewBodAnalytics: data.optBool("can_view_bod_analytics"),
            isBranchScopedManager: data.optBool("is_branch_scoped_manager", defaultValue: false),
            managedBranchIds: managedBranchIds,
            managedBranches: managedBranches,
            actorPersonId: data.optNullableString("actor_person_id")
        )
    }

    public static func parseTagRef(_ dict: [String: Any]) -> CrmTagRef? {
        let tagId = dict.optString("tag_id", "id")
        guard !tagId.isEmpty else { return nil }
        return CrmTagRef(
            tagId: tagId,
            code: dict.optString("code"),
            label: dict.optString("label", "name"),
            colorKey: CrmTagColorKey.fromRaw(dict.optNullableString("color_key")),
            stageHint: CrmStage.fromRaw(dict.optNullableString("stage_hint"))
        )
    }

    public static func parseCatalogs(_ root: [String: Any]) -> CrmCatalogs {
        let data = unwrapData(root)

        let projects: [CrmReferenceProject] = data.optObjectArray("projects").compactMap { obj in
            let id = obj.optString("project_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmReferenceProject(
                projectId: id,
                displayName: obj.optString("display_name", "name", defaultValue: id),
                active: obj.optBool("active", defaultValue: true)
            )
        }

        let parks: [CrmReferenceIndustrialPark] = data.optObjectArray("industrial_parks").compactMap { obj in
            let id = obj.optString("industrial_park_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmReferenceIndustrialPark(
                industrialParkId: id,
                industrialParkCode: obj.optNullableString("industrial_park_code"),
                displayName: obj.optString("display_name", "name", defaultValue: id),
                provinceId: obj.optNullableString("province_id"),
                provinceName: obj.optNullableString("province_name"),
                active: obj.optBool("active", defaultValue: true)
            )
        }

        let provinces: [CrmReferenceProvince] = data.optObjectArray("provinces").compactMap { obj in
            let id = obj.optString("province_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmReferenceProvince(
                provinceId: id,
                provinceCode: obj.optNullableString("province_code"),
                displayName: obj.optString("display_name", "name", defaultValue: id),
                active: obj.optBool("active", defaultValue: true)
            )
        }

        let campaigns: [CrmCampaignItem] = data.optObjectArray("active_campaigns").compactMap { obj in
            let id = obj.optString("campaign_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmCampaignItem(
                campaignId: id,
                code: obj.optString("code"),
                name: obj.optString("name", "display_name", defaultValue: id),
                channelHint: CrmSourceChannel.fromRaw(obj.optNullableString("channel_hint")),
                targetProjectId: obj.optNullableString("target_project_id"),
                targetIndustrialParkId: obj.optNullableString("target_industrial_park_id"),
                active: obj.optBool("active", defaultValue: true),
                version: obj.optInt("version", defaultValue: 1),
                updatedAt: obj.optNullableString("updated_at")
            )
        }

        let tags: [CrmCatalogTag] = data.optObjectArray("tags").compactMap { obj in
            let id = obj.optString("tag_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmCatalogTag(
                tagId: id,
                code: obj.optString("code"),
                label: obj.optString("label", "name"),
                colorKey: CrmTagColorKey.fromRaw(obj.optNullableString("color_key")),
                stageHint: CrmStage.fromRaw(obj.optNullableString("stage_hint")),
                sortOrder: obj.optInt("sort_order", defaultValue: 100),
                isSystemSeed: obj.optBool("is_system_seed", defaultValue: false),
                active: obj.optBool("active", defaultValue: true)
            )
        }

        let assignees: [CrmAssignee] = data.optObjectArray("crm_assignees").compactMap { obj in
            let id = obj.optString("app_user_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmAssignee(
                appUserId: id,
                displayName: obj.optString("display_name", "name", defaultValue: id),
                roles: obj.optStringArray("roles").compactMap { CrmRoleCode.fromRaw($0) }
            )
        }

        let branches: [CrmCatalogBranch] = data.optObjectArray("branches").compactMap { obj in
            let id = obj.optString("branch_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmCatalogBranch(
                branchId: id,
                branchCode: obj.optString("branch_code"),
                displayName: obj.optString("display_name", "name", defaultValue: id)
            )
        }

        let channels: [CrmCatalogChannel] = data.optObjectArray("channels").compactMap { obj in
            let id = obj.optString("channel_account_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmCatalogChannel(
                channelAccountId: id,
                displayName: obj.optString("display_name", "name", defaultValue: id),
                branchCode: obj.optNullableString("branch_code"),
                channelKind: obj.optNullableString("channel_kind"),
                active: obj.optBool("active", defaultValue: true)
            )
        }

        return CrmCatalogs(
            projects: projects,
            industrialParks: parks,
            provinces: provinces,
            activeCampaigns: campaigns,
            tags: tags,
            crmAssignees: assignees,
            branches: branches,
            channels: channels
        )
    }

    public static func parseLinkedWorkerProfile(_ dict: [String: Any]?) -> CrmLinkedWorkerProfile? {
        guard let dict else { return nil }
        let workerId = dict.optString("worker_id", "id")
        guard !workerId.isEmpty else { return nil }
        return CrmLinkedWorkerProfile(
            workerId: workerId,
            workerCode: dict.optNullableString("worker_code"),
            hasCccd12: dict.optBool("has_cccd_12", defaultValue: false),
            nationalId12: dict.optNullableString("national_id_12"),
            displayName: dict.optNullableString("display_name"),
            dateOfBirth: dict.optNullableString("date_of_birth"),
            gender: dict.optNullableString("gender"),
            address: dict.optNullableString("address")
        )
    }

    public static func parseCycleIntakeStatus(_ dict: [String: Any]?) -> CrmCycleIntakeStatus? {
        guard let dict else { return nil }
        let conversionId = dict.optString("conversion_id")
        guard !conversionId.isEmpty else { return nil }
        return CrmCycleIntakeStatus(
            conversionId: conversionId,
            conversionStatus: CrmConversionStatus.fromRaw(dict.optNullableString("conversion_status")) ?? .waitingEntry,
            matchTier: CrmMatchTier.fromRaw(dict.optNullableString("match_tier")) ?? .tier1WorkerId,
            targetProjectId: dict.optNullableString("target_project_id"),
            targetProjectName: dict.optNullableString("target_project_name"),
            advisorAppUserId: dict.optNullableString("advisor_app_user_id"),
            advisorDisplayName: dict.optNullableString("advisor_display_name"),
            advisorRecruiterId: dict.optNullableString("advisor_recruiter_id"),
            handoffNote: dict.optNullableString("handoff_note"),
            candidateEntryId: dict.optNullableString("candidate_entry_id"),
            actualEmployeeCode: dict.optNullableString("actual_employee_code"),
            actualProjectId: dict.optNullableString("actual_project_id"),
            actualProjectName: dict.optNullableString("actual_project_name"),
            actualProviderType: dict.optNullableString("actual_provider_type"),
            actualRecruiterId: dict.optNullableString("actual_recruiter_id"),
            actualRecruiterName: dict.optNullableString("actual_recruiter_name"),
            intakeConfirmationStatus: dict.optNullableString("intake_confirmation_status"),
            firstWorkDate: dict.optNullableString("first_work_date"),
            projectMismatch: dict.optBool("project_mismatch", defaultValue: false),
            sourceMismatch: dict.optBool("source_mismatch", defaultValue: false),
            hasMismatch: dict.optBool("has_mismatch", defaultValue: false),
            matchConfidenceNote: dict.optNullableString("match_confidence_note"),
            openDisputeId: dict.optNullableString("open_dispute_id"),
            openDisputeQldaStatus: CrmQldaDisputeResponseStatus.fromRaw(dict.optNullableString("open_dispute_qlda_status")),
            openDisputeQldaNote: dict.optNullableString("open_dispute_qlda_note"),
            openDisputeQldaResponderName: dict.optNullableString("open_dispute_qlda_responder_name"),
            canAcknowledgeOrDispute: dict.optBool("can_acknowledge_or_dispute", defaultValue: false)
        )
    }

    public static func parseCareCycleItem(_ obj: [String: Any], isAgentOnly: Bool = false) -> CrmCareCycleItem? {
        let cycleId = obj.optString("care_cycle_id", "id")
        guard !cycleId.isEmpty else { return nil }
        let linkedWorker = parseLinkedWorkerProfile(obj["linked_worker_profile"] as? [String: Any])
        let intake = parseCycleIntakeStatus(obj["intake_status"] as? [String: Any])
        let tags = obj.optObjectArray("tags").compactMap { parseTagRef($0) }

        let item = CrmCareCycleItem(
            careCycleId: cycleId,
            contactId: obj.optString("contact_id"),
            fullName: obj.optString("full_name"),
            primaryPhone: obj.optNullableString("primary_phone"),
            phoneMasked: obj.optBool("phone_masked", defaultValue: false),
            doNotContact: obj.optBool("do_not_contact", defaultValue: false),
            workerId: obj.optNullableString("worker_id") ?? linkedWorker?.workerId,
            workerCode: obj.optNullableString("worker_code") ?? linkedWorker?.workerCode,
            queueState: CrmQueueState.fromRaw(obj.optNullableString("queue_state")) ?? .assigned,
            stage: CrmStage.fromRaw(obj.optNullableString("stage")) ?? .new,
            assignedAppUserId: obj.optNullableString("assigned_app_user_id"),
            assignedDisplayName: obj.optNullableString("assigned_display_name"),
            assignedPersonId: obj.optNullableString("assigned_person_id"),
            assignedAt: obj.optNullableString("assigned_at"),
            assignmentOrigin: CrmAssignmentOrigin.fromRaw(obj.optNullableString("assignment_origin")),
            priorityReclaimDueAt: obj.optNullableString("priority_reclaim_due_at"),
            previousAssignedAppUserId: obj.optNullableString("previous_assigned_app_user_id"),
            lastReclaimReason: obj.optNullableString("last_reclaim_reason"),
            reclaimedToPoolCount: obj.optInt("reclaimed_to_pool_count", defaultValue: 0),
            firstAttemptAt: obj.optNullableString("first_attempt_at"),
            lastAttemptAt: obj.optNullableString("last_attempt_at"),
            lastMeaningfulTouchAt: obj.optNullableString("last_meaningful_touch_at"),
            lastOutcomeCode: obj.optNullableString("last_outcome_code"),
            nextActionDueAt: obj.optNullableString("next_action_due_at"),
            latestAppointmentKind: obj.optNullableString("latest_appointment_kind").flatMap { CrmAppointmentKind.fromRaw($0) },
            latestAppointmentStatus: CrmAppointmentStatus.fromRaw(obj.optNullableString("latest_appointment_status")),
            latestAppointmentAt: obj.optNullableString("latest_appointment_at"),
            latestSourceChannel: CrmSourceChannel.fromRaw(obj.optNullableString("latest_source_channel")),
            latestSourceAt: obj.optNullableString("latest_source_at"),
            targetProjectId: obj.optNullableString("target_project_id"),
            targetProjectName: obj.optNullableString("target_project_name"),
            targetIndustrialParkId: obj.optNullableString("target_industrial_park_id"),
            targetIndustrialParkName: obj.optNullableString("target_industrial_park_name"),
            targetBriefId: obj.optNullableString("target_brief_id"),
            hasNewInboundTouch: obj.optBool("has_new_inbound_touch", defaultValue: false),
            reappliedAfterDnc: obj.optBool("reapplied_after_dnc", defaultValue: false),
            closeReasonCode: obj.optNullableString("close_reason_code"),
            closedAt: obj.optNullableString("closed_at"),
            offboardingOriginKind: CrmOffboardingOriginKind.fromRaw(obj.optNullableString("offboarding_origin_kind")),
            offboardingPartnerName: obj.optNullableString("offboarding_partner_name"),
            offboardingLastProjectId: obj.optNullableString("offboarding_last_project_id"),
            offboardingLastProjectName: obj.optNullableString("offboarding_last_project_name"),
            offboardingLastOffDate: obj.optNullableString("offboarding_last_off_date"),
            daysSinceOff: obj.optNullableInt("days_since_off"),
            offboardingLeaveReason: obj.optNullableString("offboarding_leave_reason"),
            stopCareProposedAt: obj.optNullableString("stop_care_proposed_at"),
            stopCareProposedByAppUserId: obj.optNullableString("stop_care_proposed_by_app_user_id"),
            stopCareProposedByDisplayName: obj.optNullableString("stop_care_proposed_by_display_name"),
            stopCareProposedReasonCode: CrmStopCareReasonCode.fromRaw(obj.optNullableString("stop_care_proposed_reason_code")),
            stopCareProposedNote: obj.optNullableString("stop_care_proposed_note"),
            archivedToStopCare: obj.optBool("archived_to_stop_care", defaultValue: false),
            stopCareAt: obj.optNullableString("stop_care_at"),
            stopCareByAppUserId: obj.optNullableString("stop_care_by_app_user_id"),
            stopCareByDisplayName: obj.optNullableString("stop_care_by_display_name"),
            stopCareReasonCode: CrmStopCareReasonCode.fromRaw(obj.optNullableString("stop_care_reason_code")),
            stopCareNote: obj.optNullableString("stop_care_note"),
            linkedWorkerProfile: linkedWorker,
            intakeStatus: intake,
            isAdsLocked: obj.optBool("is_ads_locked", defaultValue: false),
            tags: tags,
            version: obj.optInt("version", defaultValue: 1),
            createdAt: obj.optString("created_at"),
            sourceChannelAccountId: obj.optNullableString("source_channel_account_id"),
            sourceChannelName: obj.optNullableString("source_channel_name"),
            sourceExternalAccountId: CrmJsonValue.fromAny(obj["source_external_account_id"]).scalarStringValue,
            sourceBranchId: obj.optNullableString("source_branch_id"),
            sourceBranchCode: obj.optNullableString("source_branch_code"),
            sourceBranchName: obj.optNullableString("source_branch_name"),
            unconfiguredFacebookPage: obj.optBool("unconfigured_facebook_page", defaultValue: false),
            latestEntryType: obj.optNullableString("latest_entry_type"),
            latestAdId: CrmJsonValue.fromAny(obj["latest_ad_id"]).scalarStringValue,
            latestAdName: obj.optNullableString("latest_ad_name"),
            latestFbCampaignName: obj.optNullableString("latest_fb_campaign_name")
        )
        return item.sanitizedForRole(isAgentOnly: isAgentOnly)
    }

    public static func parseLeadsPage(_ root: [String: Any], isAgentOnly: Bool = false) -> CrmLeadsPage {
        let data = unwrapData(root)
        let items = data.optObjectArray("items").compactMap { parseCareCycleItem($0, isAgentOnly: isAgentOnly) }
        let pagObj = (data["pagination"] as? [String: Any]) ?? [:]
        let pagination = CrmPagination(
            page: pagObj.optInt("page", defaultValue: 1),
            pageSize: pagObj.optInt("page_size", defaultValue: 20),
            totalCount: pagObj.optInt("total_count", defaultValue: items.count),
            totalPages: pagObj.optInt("total_pages", defaultValue: items.isEmpty ? 0 : 1)
        )
        var poolCounts: CrmPoolCounts? = nil
        if let countsObj = data["pool_counts"] as? [String: Any] {
            poolCounts = CrmPoolCounts(
                commonPoolQueued: countsObj.optInt("common_pool_queued", defaultValue: 0),
                generalQueued: countsObj.optInt("general_queued", defaultValue: 0),
                vendorOffboardingQueued: isAgentOnly ? 0 : countsObj.optInt("vendor_offboarding_queued", defaultValue: 0),
                assignedActive: countsObj.optInt("assigned_active", defaultValue: 0),
                stopCareProposedCount: countsObj.optInt("stop_care_proposed_count", defaultValue: 0),
                stopCareArchived: countsObj.optInt("stop_care_archived", defaultValue: 0)
            )
        }
        return CrmLeadsPage(items: items, pagination: pagination, poolCounts: poolCounts)
    }

    public static func parsePhoneCheckResult(_ root: [String: Any]) -> CrmPhoneCheckResult {
        let data = unwrapData(root)
        var existing: CrmPhoneCheckExisting? = nil
        if let existObj = data["existing_crm"] as? [String: Any] {
            existing = CrmPhoneCheckExisting(
                exists: existObj.optBool("exists", defaultValue: false),
                isSharedPhone: existObj.optBool("is_shared_phone", defaultValue: false),
                doNotContact: existObj.optBool("do_not_contact", defaultValue: false),
                openQueueState: CrmQueueState.fromRaw(existObj.optNullableString("open_queue_state")),
                isProtected: existObj.optBool("is_protected", defaultValue: false),
                assignedDisplayName: existObj.optNullableString("assigned_display_name"),
                protectionExpiresAt: existObj.optNullableString("protection_expires_at")
            )
        }
        var former: CrmPhoneCheckFormerWorker? = nil
        if let fwObj = data["former_worker"] as? [String: Any] {
            let wid = fwObj.optString("worker_id")
            if !wid.isEmpty {
                former = CrmPhoneCheckFormerWorker(
                    workerId: wid,
                    workerCode: fwObj.optNullableString("worker_code"),
                    displayName: fwObj.optString("display_name"),
                    currentStatus: fwObj.optNullableString("current_status"),
                    lastProjectName: fwObj.optNullableString("last_project_name"),
                    lastOffDate: fwObj.optNullableString("last_off_date"),
                    daysSinceOff: fwObj.optNullableInt("days_since_off")
                )
            }
        }
        return CrmPhoneCheckResult(
            phoneNormalized: data.optString("phone_normalized"),
            existingCrm: existing,
            formerWorker: former
        )
    }

    public static func parseCreateLeadResult(_ root: [String: Any]) -> CrmCreateLeadResult {
        let data = unwrapData(root)
        let cycleObj = data["cycle"] as? [String: Any]
        let contactObj = data["contact"] as? [String: Any]
        return CrmCreateLeadResult(
            careCycleId: data.optString("care_cycle_id", defaultValue: cycleObj?.optString("care_cycle_id") ?? ""),
            contactId: data.optString("contact_id", defaultValue: contactObj?.optString("contact_id") ?? ""),
            leadSourceId: data.optNullableString("lead_source_id"),
            deduped: data.optBool("deduped", "is_duplicate", defaultValue: false),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseLeadDetail(_ root: [String: Any], isAgentOnly: Bool = false) -> CrmCareCycleDetail? {
        let data = unwrapData(root)
        guard let cycleObj = data["cycle"] as? [String: Any] else { return nil }
        let cycleId = cycleObj.optString("care_cycle_id")
        guard !cycleId.isEmpty else { return nil }

        let contactObj = (data["contact"] as? [String: Any]) ?? [:]
        let cycle = CrmCareCycleDetailCycle(
            careCycleId: cycleId,
            contactId: cycleObj.optString("contact_id", defaultValue: contactObj.optString("contact_id")),
            queueState: CrmQueueState.fromRaw(cycleObj.optNullableString("queue_state")) ?? .assigned,
            stage: CrmStage.fromRaw(cycleObj.optNullableString("stage")) ?? .new,
            phoneMasked: cycleObj.optBool("phone_masked", defaultValue: false),
            tags: cycleObj.optObjectArray("tags").compactMap { parseTagRef($0) },
            assignedAppUserId: cycleObj.optNullableString("assigned_app_user_id"),
            assignedDisplayName: cycleObj.optNullableString("assigned_display_name"),
            assignedPersonId: cycleObj.optNullableString("assigned_person_id"),
            assignedAt: cycleObj.optNullableString("assigned_at"),
            assignmentOrigin: CrmAssignmentOrigin.fromRaw(cycleObj.optNullableString("assignment_origin")),
            priorityReclaimDueAt: cycleObj.optNullableString("priority_reclaim_due_at"),
            previousAssignedAppUserId: cycleObj.optNullableString("previous_assigned_app_user_id"),
            lastReclaimReason: cycleObj.optNullableString("last_reclaim_reason"),
            reclaimedToPoolCount: cycleObj.optInt("reclaimed_to_pool_count", defaultValue: 0),
            firstAttemptAt: cycleObj.optNullableString("first_attempt_at"),
            lastAttemptAt: cycleObj.optNullableString("last_attempt_at"),
            lastMeaningfulTouchAt: cycleObj.optNullableString("last_meaningful_touch_at"),
            lastOutcomeCode: cycleObj.optNullableString("last_outcome_code"),
            nextActionDueAt: cycleObj.optNullableString("next_action_due_at"),
            latestSourceChannel: CrmSourceChannel.fromRaw(cycleObj.optNullableString("latest_source_channel")),
            latestSourceAt: cycleObj.optNullableString("latest_source_at"),
            targetProjectId: cycleObj.optNullableString("target_project_id"),
            targetProjectName: cycleObj.optNullableString("target_project_name"),
            targetIndustrialParkId: cycleObj.optNullableString("target_industrial_park_id"),
            targetIndustrialParkName: cycleObj.optNullableString("target_industrial_park_name"),
            targetBriefId: cycleObj.optNullableString("target_brief_id"),
            hasNewInboundTouch: cycleObj.optBool("has_new_inbound_touch", defaultValue: false),
            reappliedAfterDnc: cycleObj.optBool("reapplied_after_dnc", defaultValue: false),
            closeReasonCode: cycleObj.optNullableString("close_reason_code"),
            closeNote: cycleObj.optNullableString("close_note"),
            closedAt: cycleObj.optNullableString("closed_at"),
            offboardingOriginKind: CrmOffboardingOriginKind.fromRaw(cycleObj.optNullableString("offboarding_origin_kind")),
            offboardingPartnerName: cycleObj.optNullableString("offboarding_partner_name"),
            offboardingLastProjectId: cycleObj.optNullableString("offboarding_last_project_id"),
            offboardingLastProjectName: cycleObj.optNullableString("offboarding_last_project_name"),
            offboardingLastOffDate: cycleObj.optNullableString("offboarding_last_off_date"),
            daysSinceOff: cycleObj.optNullableInt("days_since_off"),
            offboardingLeaveReason: cycleObj.optNullableString("offboarding_leave_reason"),
            stopCareProposedAt: cycleObj.optNullableString("stop_care_proposed_at"),
            stopCareProposedByAppUserId: cycleObj.optNullableString("stop_care_proposed_by_app_user_id"),
            stopCareProposedByDisplayName: cycleObj.optNullableString("stop_care_proposed_by_display_name"),
            stopCareProposedReasonCode: CrmStopCareReasonCode.fromRaw(cycleObj.optNullableString("stop_care_proposed_reason_code")),
            stopCareProposedNote: cycleObj.optNullableString("stop_care_proposed_note"),
            archivedToStopCare: cycleObj.optBool("archived_to_stop_care", defaultValue: false),
            stopCareAt: cycleObj.optNullableString("stop_care_at"),
            stopCareByAppUserId: cycleObj.optNullableString("stop_care_by_app_user_id"),
            stopCareByDisplayName: cycleObj.optNullableString("stop_care_by_display_name"),
            stopCareReasonCode: CrmStopCareReasonCode.fromRaw(cycleObj.optNullableString("stop_care_reason_code")),
            stopCareNote: cycleObj.optNullableString("stop_care_note"),
            isAdsLocked: cycleObj.optBool("is_ads_locked", defaultValue: false),
            version: cycleObj.optInt("version", defaultValue: 1),
            createdAt: cycleObj.optString("created_at"),
            updatedAt: cycleObj.optString("updated_at"),
            sourceChannelAccountId: cycleObj.optNullableString("source_channel_account_id"),
            sourceChannelName: cycleObj.optNullableString("source_channel_name"),
            sourceExternalAccountId: CrmJsonValue.fromAny(cycleObj["source_external_account_id"]).scalarStringValue,
            sourceBranchId: cycleObj.optNullableString("source_branch_id"),
            sourceBranchCode: cycleObj.optNullableString("source_branch_code"),
            sourceBranchName: cycleObj.optNullableString("source_branch_name"),
            unconfiguredFacebookPage: cycleObj.optBool("unconfigured_facebook_page", defaultValue: false),
            latestEntryType: cycleObj.optNullableString("latest_entry_type"),
            latestAdId: CrmJsonValue.fromAny(cycleObj["latest_ad_id"]).scalarStringValue,
            latestAdName: cycleObj.optNullableString("latest_ad_name"),
            latestFbCampaignName: cycleObj.optNullableString("latest_fb_campaign_name")
        )

        let contact = CrmContactDetail(
            contactId: contactObj.optString("contact_id", defaultValue: cycle.contactId),
            fullName: contactObj.optString("full_name"),
            birthYear: contactObj.optNullableInt("birth_year"),
            gender: contactObj.optNullableString("gender"),
            desiredProvinceId: contactObj.optNullableString("desired_province_id"),
            desiredIndustrialParkId: contactObj.optNullableString("desired_industrial_park_id"),
            desiredProjectId: contactObj.optNullableString("desired_project_id"),
            areaText: contactObj.optNullableString("area_text"),
            demandNote: contactObj.optNullableString("demand_note"),
            doNotContact: contactObj.optBool("do_not_contact", defaultValue: false),
            dncReason: contactObj.optNullableString("dnc_reason"),
            dncMarkedAt: contactObj.optNullableString("dnc_marked_at"),
            workerId: contactObj.optNullableString("worker_id"),
            workerCode: contactObj.optNullableString("worker_code"),
            version: contactObj.optInt("version", defaultValue: 1)
        )

        let phones: [CrmContactPhone] = data.optObjectArray("phones").compactMap { obj in
            let id = obj.optString("contact_phone_id", "id")
            let phone = obj.optString("phone_normalized")
            guard !id.isEmpty || !phone.isEmpty else { return nil }
            return CrmContactPhone(
                contactPhoneId: id.isEmpty ? phone : id,
                phoneNormalized: phone,
                isPrimary: obj.optBool("is_primary", defaultValue: false),
                isSharedPhone: obj.optBool("is_shared_phone", defaultValue: false),
                active: obj.optBool("active", defaultValue: true)
            )
        }

        let sources: [CrmLeadSource] = data.optObjectArray("lead_sources").compactMap { obj in
            let id = obj.optString("lead_source_id", "id")
            guard !id.isEmpty else { return nil }
            var ctxMap: [String: CrmJsonValue] = [:]
            if let rawCtx = obj["raw_context"] as? [String: Any] {
                for (k, v) in rawCtx {
                    ctxMap[k] = CrmJsonValue.fromAny(v)
                }
            }
            return CrmLeadSource(
                leadSourceId: id,
                sourceChannel: CrmSourceChannel.fromRaw(obj.optNullableString("source_channel")) ?? .other,
                campaignId: obj.optNullableString("campaign_id"),
                campaignCode: obj.optNullableString("campaign_code"),
                campaignName: obj.optNullableString("campaign_name"),
                briefId: obj.optNullableString("brief_id"),
                applicationId: obj.optNullableString("application_id"),
                offboardingEntryId: obj.optNullableString("offboarding_entry_id"),
                externalRef: obj.optNullableString("external_ref"),
                rawContext: ctxMap,
                capturedAt: obj.optString("captured_at")
            )
        }

        let attempts: [CrmContactAttempt] = data.optObjectArray("attempts").compactMap { obj in
            let id = obj.optString("attempt_id", "id")
            guard !id.isEmpty else { return nil }
            let rawOutcome = obj.optString("outcome_code", defaultValue: CrmAttemptOutcome.other.rawValue)
            return CrmContactAttempt(
                attemptId: id,
                actorAppUserId: obj.optString("actor_app_user_id"),
                actorDisplayName: obj.optString("actor_display_name"),
                channel: CrmAttemptChannel.fromRaw(obj.optNullableString("channel")) ?? .other,
                direction: CrmAttemptDirection.fromRaw(obj.optNullableString("direction")) ?? .outbound,
                outcomeCode: rawOutcome,
                outcome: CrmAttemptOutcome.fromRaw(rawOutcome) ?? .other,
                isMeaningfulTwoWay: obj.optBool("is_meaningful_two_way", defaultValue: false),
                summaryNote: obj.optNullableString("summary_note"),
                nextActionDueAt: obj.optNullableString("next_action_due_at"),
                createdAt: obj.optString("created_at")
            )
        }

        let appointments: [CrmAppointment] = data.optObjectArray("appointments").compactMap { obj in
            let id = obj.optString("appointment_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmAppointment(
                appointmentId: id,
                appointmentKind: CrmAppointmentKind.fromRaw(obj.optNullableString("appointment_kind")) ?? .interview,
                status: CrmAppointmentStatus.fromRaw(obj.optNullableString("status")) ?? .scheduled,
                scheduledAt: obj.optString("scheduled_at"),
                scheduledDateVn: obj.optString("scheduled_date_vn"),
                targetProjectId: obj.optNullableString("target_project_id"),
                targetIndustrialParkId: obj.optNullableString("target_industrial_park_id"),
                handoffPhoneNormalized: obj.optNullableString("handoff_phone_normalized"),
                note: obj.optNullableString("note"),
                version: obj.optInt("version", defaultValue: 1)
            )
        }

        let conversions: [CrmConversionRecord] = data.optObjectArray("conversions").compactMap { obj in
            let id = obj.optString("conversion_id", "id")
            guard !id.isEmpty else { return nil }
            return CrmConversionRecord(
                conversionId: id,
                marketingOwnerAppUserId: obj.optString("marketing_owner_app_user_id"),
                marketingOwnerPersonId: obj.optNullableString("marketing_owner_person_id"),
                matchTier: CrmMatchTier.fromRaw(obj.optNullableString("match_tier")) ?? .tier1WorkerId,
                status: CrmConversionStatus.fromRaw(obj.optNullableString("status")) ?? .waitingEntry,
                protectionExpiresAt: obj.optString("protection_expires_at"),
                workerId: obj.optNullableString("worker_id"),
                entryId: obj.optNullableString("entry_id"),
                candidateEntryId: obj.optNullableString("candidate_entry_id"),
                targetProjectId: obj.optNullableString("target_project_id"),
                handoffNote: obj.optNullableString("handoff_note"),
                matchConfidenceNote: obj.optNullableString("match_confidence_note"),
                reconcileReason: obj.optNullableString("reconcile_reason"),
                reconciledAt: obj.optNullableString("reconciled_at"),
                confirmedAt: obj.optNullableString("confirmed_at"),
                version: obj.optInt("version", defaultValue: 1)
            )
        }

        let detail = CrmCareCycleDetail(
            cycle: cycle,
            protectionExpiresAt: data.optNullableString("protection_expires_at"),
            contact: contact,
            linkedWorkerProfile: parseLinkedWorkerProfile(data["linked_worker_profile"] as? [String: Any]),
            intakeStatus: parseCycleIntakeStatus(data["intake_status"] as? [String: Any]),
            phones: phones,
            leadSources: sources,
            attempts: attempts,
            appointments: appointments,
            conversions: conversions
        )
        return detail.sanitizedForRole(isAgentOnly: isAgentOnly)
    }

    public static func parseTodayWorkspace(_ root: [String: Any], isAgentOnly: Bool = false) -> CrmTodayWorkspace {
        let data = unwrapData(root)
        let countsObj = (data["counts"] as? [String: Any]) ?? [:]
        let counts = CrmTodayCounts(
            overdueCallbacks: countsObj.optInt("overdue_callbacks"),
            dueTodayCallbacks: countsObj.optInt("due_today_callbacks"),
            newInboundTouches: countsObj.optInt("new_inbound_touches"),
            todayInterviews: countsObj.optInt("today_interviews"),
            myAssignedOpen: countsObj.optInt("my_assigned_open"),
            commonPoolQueued: countsObj.optInt("common_pool_queued"),
            queuedAvailable: countsObj.optInt("queued_available"),
            vendorQueuedAvailable: isAgentOnly ? 0 : countsObj.optInt("vendor_queued_available"),
            stopCareProposedCount: countsObj.optInt("stop_care_proposed_count"),
            stopCareArchived: countsObj.optInt("stop_care_archived"),
            pendingReconcile: countsObj.optInt("pending_reconcile")
        )
        let dueCycles: [CrmTodayDueCycle] = data.optObjectArray("due_cycles").compactMap { obj in
            let id = obj.optString("care_cycle_id")
            guard !id.isEmpty else { return nil }
            return CrmTodayDueCycle(
                careCycleId: id,
                contactId: obj.optString("contact_id"),
                fullName: obj.optString("full_name"),
                primaryPhone: obj.optNullableString("primary_phone"),
                stage: CrmStage.fromRaw(obj.optNullableString("stage")) ?? .new,
                assignmentOrigin: CrmAssignmentOrigin.fromRaw(obj.optNullableString("assignment_origin")),
                priorityReclaimDueAt: obj.optNullableString("priority_reclaim_due_at"),
                lastOutcomeCode: obj.optNullableString("last_outcome_code"),
                nextActionDueAt: obj.optNullableString("next_action_due_at"),
                hasNewInboundTouch: obj.optBool("has_new_inbound_touch"),
                reappliedAfterDnc: obj.optBool("reapplied_after_dnc"),
                targetProjectId: obj.optNullableString("target_project_id"),
                targetProjectName: obj.optNullableString("target_project_name"),
                tags: obj.optObjectArray("tags").compactMap { parseTagRef($0) },
                version: obj.optInt("version", defaultValue: 1)
            )
        }
        let todayAppts: [CrmTodayAppointment] = data.optObjectArray("today_appointments").compactMap { obj in
            let id = obj.optString("appointment_id")
            let cycleId = obj.optString("care_cycle_id")
            guard !id.isEmpty, !cycleId.isEmpty else { return nil }
            return CrmTodayAppointment(
                appointmentId: id,
                careCycleId: cycleId,
                contactId: obj.optString("contact_id"),
                fullName: obj.optString("full_name"),
                appointmentKind: CrmAppointmentKind.fromRaw(obj.optNullableString("appointment_kind")) ?? .interview,
                status: CrmAppointmentStatus.fromRaw(obj.optNullableString("status")) ?? .scheduled,
                scheduledAt: obj.optString("scheduled_at"),
                scheduledDateVn: obj.optString("scheduled_date_vn"),
                targetProjectId: obj.optNullableString("target_project_id"),
                targetProjectName: obj.optNullableString("target_project_name"),
                handoffPhoneNormalized: obj.optNullableString("handoff_phone_normalized"),
                note: obj.optNullableString("note"),
                version: obj.optInt("version", defaultValue: 1)
            )
        }
        let managedAppts: [CrmManagedProjectAppointment] = data.optObjectArray("managed_project_appointments").compactMap { obj in
            let id = obj.optString("appointment_id")
            let cycleId = obj.optString("care_cycle_id")
            guard !id.isEmpty, !cycleId.isEmpty else { return nil }
            return CrmManagedProjectAppointment(
                appointmentId: id,
                careCycleId: cycleId,
                contactId: obj.optString("contact_id"),
                fullName: obj.optString("full_name"),
                phoneNormalized: obj.optNullableString("phone_normalized"),
                workerCode: obj.optNullableString("worker_code"),
                scheduledAt: obj.optString("scheduled_at"),
                projectId: obj.optNullableString("project_id"),
                projectName: obj.optNullableString("project_name"),
                assignedAppUserId: obj.optNullableString("assigned_app_user_id"),
                assignedDisplayName: obj.optNullableString("assigned_display_name"),
                locationText: obj.optNullableString("location_text"),
                note: obj.optNullableString("note")
            )
        }
        return CrmTodayWorkspace(
            todayVn: data.optString("today_vn"),
            counts: counts,
            dueCycles: dueCycles,
            todayAppointments: todayAppts,
            managedProjectAppointments: managedAppts
        )
    }

    public static func parseConvertTier1Result(_ root: [String: Any]) -> CrmTier1CccdConvertResult {
        let data = unwrapData(root)
        let convObj = data["conversion"] as? [String: Any]
        return CrmTier1CccdConvertResult(
            workerId: data.optString("worker_id"),
            workerCode: data.optNullableString("worker_code"),
            createdNewWorker: data.optBool("created_new_worker", defaultValue: false),
            conversionId: convObj?.optNullableString("conversion_id") ?? data.optNullableString("conversion_id"),
            conversionStatus: CrmConversionStatus.fromRaw(convObj?.optNullableString("status") ?? data.optNullableString("conversion_status")),
            targetProjectId: convObj?.optNullableString("target_project_id") ?? data.optNullableString("target_project_id"),
            protectionExpiresAt: convObj?.optNullableString("protection_expires_at") ?? data.optNullableString("protection_expires_at"),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseLogAttemptResult(_ root: [String: Any], fallbackCareCycleId: String = "") -> CrmLogAttemptResult {
        let data = unwrapData(root)
        return CrmLogAttemptResult(
            attemptId: data.optString("attempt_id"),
            careCycleId: data.optString("care_cycle_id", defaultValue: fallbackCareCycleId),
            queueState: CrmQueueState.fromRaw(data.optNullableString("queue_state")) ?? .assigned,
            stage: CrmStage.fromRaw(data.optNullableString("stage")) ?? .contacting,
            version: data.optInt("version", defaultValue: 1),
            doNotContact: data.optBool("do_not_contact", defaultValue: false),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseSaveAppointmentResult(_ root: [String: Any], fallbackCareCycleId: String = "") -> CrmSaveAppointmentResult {
        let data = unwrapData(root)
        return CrmSaveAppointmentResult(
            appointmentId: data.optString("appointment_id"),
            careCycleId: data.optString("care_cycle_id", defaultValue: fallbackCareCycleId),
            conversionId: data.optNullableString("conversion_id"),
            conversionStatus: CrmConversionStatus.fromRaw(data.optNullableString("conversion_status")),
            cycleStage: CrmStage.fromRaw(data.optNullableString("cycle_stage")),
            cycleQueueState: CrmQueueState.fromRaw(data.optNullableString("cycle_queue_state")),
            version: data.optInt("version", defaultValue: 1),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseUpdateTagsResult(_ root: [String: Any]) -> CrmUpdateTagsResult {
        let data = unwrapData(root)
        return CrmUpdateTagsResult(
            updatedCount: data.optInt("updated_count", defaultValue: 0),
            careCycleIds: data.optStringArray("care_cycle_ids"),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseStopCareResult(_ root: [String: Any], fallbackAction: CrmStopCareAction) -> CrmStopCareResult {
        let data = unwrapData(root)
        return CrmStopCareResult(
            action: CrmStopCareAction.fromRaw(data.optNullableString("action")) ?? fallbackAction,
            processedCount: data.optInt("processed_count", defaultValue: 0),
            processedCycleIds: data.optStringArray("processed_cycle_ids"),
            skippedCount: data.optInt("skipped_count", defaultValue: 0),
            skippedCycleIds: data.optStringArray("skipped_cycle_ids"),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseAssignLeadsResult(_ root: [String: Any]) -> CrmAssignLeadsResult {
        let data = unwrapData(root)
        let ids = data.optStringArray("care_cycle_ids", "assigned_cycle_ids", "processed_cycle_ids")
        let count = data.optInt("processed_count", "assigned_count", "updated_count", defaultValue: ids.count)
        return CrmAssignLeadsResult(
            processedCount: count,
            careCycleIds: ids,
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseAcknowledgeMismatchResult(_ root: [String: Any], fallbackCareCycleId: String = "") -> CrmAcknowledgeMismatchResult {
        let data = unwrapData(root)
        return CrmAcknowledgeMismatchResult(
            conversionId: data.optString("conversion_id"),
            careCycleId: data.optString("care_cycle_id", defaultValue: fallbackCareCycleId),
            entryId: data.optNullableString("entry_id"),
            conversionStatus: CrmConversionStatus.fromRaw(data.optNullableString("conversion_status")) ?? .confirmed,
            cycleQueueState: CrmQueueState.fromRaw(data.optNullableString("cycle_queue_state")) ?? .closed,
            cycleStage: CrmStage.fromRaw(data.optNullableString("cycle_stage")) ?? .converted,
            acknowledgedByAppUserId: data.optString("acknowledged_by_app_user_id"),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseRecheckDisputeResult(_ root: [String: Any], fallbackCareCycleId: String = "") -> CrmRecheckDisputeResult {
        let data = unwrapData(root)
        return CrmRecheckDisputeResult(
            settled: data.optBool("settled", defaultValue: false),
            outcome: CrmRecheckDisputeOutcome.fromRaw(data.optNullableString("outcome")) ?? .stillPending,
            autoFixed: data.optBool("auto_fixed", defaultValue: false),
            careCycleId: data.optString("care_cycle_id", defaultValue: fallbackCareCycleId),
            queueState: CrmQueueState.fromRaw(data.optNullableString("queue_state")) ?? .assigned,
            stage: CrmStage.fromRaw(data.optNullableString("stage")) ?? .pendingIntake,
            intakeStatus: parseCycleIntakeStatus(data["intake_status"] as? [String: Any]),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parsePendingHandoffsResponse(_ root: [String: Any]) -> CrmPendingHandoffsResponse {
        let data = unwrapData(root)
        let items: [CrmPendingHandoffItem] = data.optObjectArray("items").compactMap { obj in
            let convId = obj.optString("conversion_id")
            let cycleId = obj.optString("care_cycle_id")
            guard !convId.isEmpty else { return nil }
            return CrmPendingHandoffItem(
                conversionId: convId,
                careCycleId: cycleId,
                workerId: obj.optString("worker_id"),
                workerCode: obj.optString("worker_code"),
                fullName: obj.optString("full_name"),
                nationalId: obj.optNullableString("national_id"),
                nationalIdMasked: obj.optNullableString("national_id_masked"),
                phone: obj.optNullableString("phone"),
                targetProjectId: obj.optString("target_project_id"),
                targetProjectName: obj.optString("target_project_name"),
                advisorAppUserId: obj.optNullableString("advisor_app_user_id"),
                advisorDisplayName: obj.optString("advisor_display_name"),
                advisorRecruiterId: obj.optNullableString("advisor_recruiter_id"),
                handoffNote: obj.optNullableString("handoff_note"),
                createdAt: obj.optString("created_at"),
                protectionExpiresAt: obj.optNullableString("protection_expires_at")
            )
        }
        let qldaDisputes: [CrmQldaPendingDisputeItem] = data.optObjectArray("qlda_disputes").compactMap { obj in
            let dispId = obj.optString("dispute_id")
            guard !dispId.isEmpty else { return nil }
            return CrmQldaPendingDisputeItem(
                disputeId: dispId,
                entryId: obj.optString("entry_id"),
                careCycleId: obj.optNullableString("care_cycle_id"),
                workerId: obj.optNullableString("worker_id"),
                workerCode: obj.optNullableString("worker_code"),
                employeeCode: obj.optString("employee_code"),
                fullName: obj.optString("full_name"),
                nationalIdMasked: obj.optNullableString("national_id_masked"),
                phone: obj.optNullableString("phone"),
                projectId: obj.optString("project_id"),
                projectName: obj.optString("project_name"),
                firstWorkDate: obj.optNullableString("first_work_date"),
                liveEntryRecruiterName: obj.optNullableString("live_entry_recruiter_name"),
                entryCreatedByDisplayName: obj.optNullableString("entry_created_by_display_name"),
                claimantAppUserId: obj.optString("claimant_app_user_id"),
                claimantDisplayName: obj.optString("claimant_display_name"),
                reason: obj.optString("reason"),
                qldaResponseStatus: CrmQldaDisputeResponseStatus.fromRaw(obj.optNullableString("qlda_response_status")) ?? .pending,
                version: obj.optInt("version", defaultValue: 1),
                createdAt: obj.optString("created_at")
            )
        }
        let totalCount = data.optInt("total_count", defaultValue: items.count)
        let qldaCount = data.optInt("qlda_disputes_count", defaultValue: qldaDisputes.count)
        let actionable = data.optNullableInt("actionable_total_count") ?? (totalCount + qldaCount)
        return CrmPendingHandoffsResponse(
            totalCount: totalCount,
            items: items,
            qldaDisputesCount: qldaCount,
            qldaDisputes: qldaDisputes,
            actionableTotalCount: actionable
        )
    }

    public static func parseRejectHandoffResult(_ root: [String: Any], fallbackConversionId: String = "") -> CrmRejectHandoffResult {
        let data = unwrapData(root)
        return CrmRejectHandoffResult(
            conversionId: data.optString("conversion_id", defaultValue: fallbackConversionId),
            careCycleId: data.optString("care_cycle_id"),
            status: CrmConversionStatus.fromRaw(data.optNullableString("status")) ?? .rejected,
            reason: data.optString("reason"),
            cycleStage: CrmStage.fromRaw(data.optNullableString("cycle_stage")) ?? .contacting,
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseDisputeEvidenceSnapshot(_ dict: [String: Any]?) -> CrmDisputeEvidenceSnapshot {
        guard let dict else { return CrmDisputeEvidenceSnapshot() }
        var entrySummary: CrmDisputeEvidenceEntrySummary? = nil
        if let entryObj = dict["entry_summary"] as? [String: Any] {
            entrySummary = CrmDisputeEvidenceEntrySummary(
                entryId: entryObj.optString("entry_id"),
                employeeCode: entryObj.optString("employee_code"),
                workerCode: entryObj.optNullableString("worker_code"),
                workerName: entryObj.optNullableString("worker_name"),
                projectId: entryObj.optString("project_id"),
                projectName: entryObj.optString("project_name"),
                firstWorkDate: entryObj.optString("first_work_date"),
                recruiterId: entryObj.optNullableString("recruiter_id"),
                recruiterName: entryObj.optNullableString("recruiter_name")
            )
        }
        let attempts: [CrmDisputeEvidenceAttempt] = dict.optObjectArray("recent_attempts").compactMap { obj in
            let id = obj.optString("attempt_id")
            guard !id.isEmpty else { return nil }
            return CrmDisputeEvidenceAttempt(
                attemptId: id,
                actorAppUserId: obj.optString("actor_app_user_id"),
                actorDisplayName: obj.optString("actor_display_name"),
                channel: CrmAttemptChannel.fromRaw(obj.optNullableString("channel")) ?? .other,
                direction: CrmAttemptDirection.fromRaw(obj.optNullableString("direction")) ?? .outbound,
                outcomeCode: obj.optString("outcome_code", defaultValue: CrmAttemptOutcome.other.rawValue),
                isMeaningfulTwoWay: obj.optBool("is_meaningful_two_way", defaultValue: false),
                summaryNote: obj.optNullableString("summary_note"),
                createdAt: obj.optString("created_at")
            )
        }
        let appointments: [CrmDisputeEvidenceAppointment] = dict.optObjectArray("appointments").compactMap { obj in
            let id = obj.optString("appointment_id")
            guard !id.isEmpty else { return nil }
            return CrmDisputeEvidenceAppointment(
                appointmentId: id,
                appointmentKind: CrmAppointmentKind.fromRaw(obj.optNullableString("appointment_kind")) ?? .interview,
                status: CrmAppointmentStatus.fromRaw(obj.optNullableString("status")) ?? .scheduled,
                scheduledAt: obj.optString("scheduled_at"),
                targetProjectId: obj.optNullableString("target_project_id"),
                handoffPhoneNormalized: obj.optNullableString("handoff_phone_normalized"),
                note: obj.optNullableString("note"),
                createdByAppUserId: obj.optNullableString("created_by_app_user_id")
            )
        }
        let chatMessages: [CrmDisputeEvidenceChatMessage] = dict.optObjectArray("recent_chat_messages").compactMap { obj in
            let id = obj.optString("message_id")
            guard !id.isEmpty else { return nil }
            return CrmDisputeEvidenceChatMessage(
                messageId: id,
                conversationId: obj.optString("conversation_id"),
                senderKind: obj.optString("sender_kind"),
                senderAppUserId: obj.optNullableString("sender_app_user_id"),
                senderDisplayName: obj.optNullableString("sender_display_name"),
                contentType: obj.optString("content_type", defaultValue: "TEXT"),
                bodyText: obj.optNullableString("body_text"),
                createdAt: obj.optString("created_at")
            )
        }
        return CrmDisputeEvidenceSnapshot(
            capturedAt: dict.optNullableString("captured_at"),
            entrySummary: entrySummary,
            contactAttemptsCount: dict.optInt("contact_attempts_count", defaultValue: attempts.count),
            recentAttempts: attempts,
            appointmentsCount: dict.optInt("appointments_count", defaultValue: appointments.count),
            appointments: appointments,
            chatMessagesCount: dict.optInt("chat_messages_count", defaultValue: chatMessages.count),
            recentChatMessages: chatMessages
        )
    }

    public static func parseDisputeItem(_ obj: [String: Any]) -> CrmAttributionDisputeItem? {
        let disputeId = obj.optString("dispute_id", "id")
        guard !disputeId.isEmpty else { return nil }
        return CrmAttributionDisputeItem(
            disputeId: disputeId,
            entryId: obj.optString("entry_id"),
            workerCode: obj.optNullableString("worker_code"),
            employeeCode: obj.optString("employee_code"),
            workerName: obj.optNullableString("worker_name"),
            projectId: obj.optString("project_id"),
            projectName: obj.optString("project_name"),
            firstWorkDate: obj.optString("first_work_date"),
            careCycleId: obj.optNullableString("care_cycle_id"),
            conversionId: obj.optNullableString("conversion_id"),
            claimantAppUserId: obj.optString("claimant_app_user_id"),
            claimantDisplayName: obj.optString("claimant_display_name"),
            currentEntryRecruiterId: obj.optNullableString("current_entry_recruiter_id"),
            currentEntryRecruiterName: obj.optNullableString("current_entry_recruiter_name"),
            liveEntryRecruiterId: obj.optNullableString("live_entry_recruiter_id"),
            liveEntryRecruiterName: obj.optNullableString("live_entry_recruiter_name"),
            entryCreatedByAppUserId: obj.optNullableString("entry_created_by_app_user_id"),
            entryCreatedByDisplayName: obj.optNullableString("entry_created_by_display_name"),
            currentCrmOwnerAppUserId: obj.optNullableString("current_crm_owner_app_user_id"),
            currentCrmOwnerDisplayName: obj.optNullableString("current_crm_owner_display_name"),
            status: CrmAttributionDisputeStatus.fromRaw(obj.optNullableString("status")) ?? .open,
            reason: obj.optString("reason"),
            evidenceSnapshot: parseDisputeEvidenceSnapshot(obj["evidence_snapshot"] as? [String: Any]),
            qldaResponseStatus: CrmQldaDisputeResponseStatus.fromRaw(obj.optNullableString("qlda_response_status")),
            qldaResponseNote: obj.optNullableString("qlda_response_note"),
            qldaRespondedByAppUserId: obj.optNullableString("qlda_responded_by_app_user_id"),
            qldaRespondedByDisplayName: obj.optNullableString("qlda_responded_by_display_name"),
            qldaRespondedAt: obj.optNullableString("qlda_responded_at"),
            resolutionNote: obj.optNullableString("resolution_note"),
            resolvedByAppUserId: obj.optNullableString("resolved_by_app_user_id"),
            resolvedByDisplayName: obj.optNullableString("resolved_by_display_name"),
            resolvedAt: obj.optNullableString("resolved_at"),
            version: obj.optInt("version", defaultValue: 1),
            createdAt: obj.optString("created_at"),
            updatedAt: obj.optString("updated_at")
        )
    }

    /// Parses flat `{ page, page_size, total, items }` — NO nested `pagination`.
    public static func parseDisputesPage(_ root: [String: Any], filterProjectId: String? = nil) -> CrmDisputesPage {
        let data = unwrapData(root)
        var items = data.optObjectArray("items").compactMap { parseDisputeItem($0) }
        if let cleanProject = normalizeProjectId(filterProjectId) {
            items = items.filter { $0.projectId.caseInsensitiveCompare(cleanProject) == .orderedSame }
        }
        return CrmDisputesPage(
            page: data.optInt("page", defaultValue: 1),
            pageSize: data.optInt("page_size", defaultValue: 20),
            total: data.optInt("total", defaultValue: items.count),
            items: items
        )
    }

    public static func parseLookupDisputesResponse(_ root: [String: Any]) -> [CrmDisputeLookupItem] {
        let data = unwrapData(root)
        return data.optObjectArray("items").compactMap { obj in
            let entryId = obj.optString("entry_id")
            guard !entryId.isEmpty else { return nil }
            return CrmDisputeLookupItem(
                entryId: entryId,
                workerCode: obj.optNullableString("worker_code"),
                employeeCode: obj.optString("employee_code"),
                workerName: obj.optNullableString("worker_name"),
                projectId: obj.optString("project_id"),
                projectName: obj.optString("project_name"),
                firstWorkDate: obj.optString("first_work_date"),
                entryRecruiterId: obj.optString("entry_recruiter_id"),
                entryRecruiterName: obj.optString("entry_recruiter_name"),
                crmConversionId: obj.optNullableString("crm_conversion_id"),
                crmConversionStatus: CrmConversionStatus.fromRaw(obj.optNullableString("crm_conversion_status")),
                crmOwnerAppUserId: obj.optNullableString("crm_owner_app_user_id"),
                crmOwnerName: obj.optNullableString("crm_owner_name"),
                hasOpenDisputeByMe: obj.optBool("has_open_dispute_by_me", defaultValue: false)
            )
        }
    }

    public static func parseCreateDisputeResult(_ root: [String: Any]) -> CrmCreateDisputeResult {
        let data = unwrapData(root)
        return CrmCreateDisputeResult(
            disputeId: data.optString("dispute_id"),
            entryId: data.optString("entry_id"),
            careCycleId: data.optNullableString("care_cycle_id"),
            conversionId: data.optNullableString("conversion_id"),
            claimantAppUserId: data.optString("claimant_app_user_id"),
            status: CrmAttributionDisputeStatus.fromRaw(data.optNullableString("status")) ?? .open,
            reason: data.optString("reason"),
            version: data.optInt("version", defaultValue: 1),
            createdAt: data.optString("created_at"),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseQldaRespondDisputeResult(_ root: [String: Any], fallbackDisputeId: String = "") -> CrmQldaRespondDisputeResult {
        let data = unwrapData(root)
        return CrmQldaRespondDisputeResult(
            disputeId: data.optString("dispute_id", defaultValue: fallbackDisputeId),
            entryId: data.optString("entry_id"),
            careCycleId: data.optNullableString("care_cycle_id"),
            conversionId: data.optNullableString("conversion_id"),
            status: CrmAttributionDisputeStatus.fromRaw(data.optNullableString("status")) ?? .open,
            qldaResponseStatus: CrmQldaDisputeResponseStatus.fromRaw(data.optNullableString("qlda_response_status")) ?? .handled,
            qldaResponseNote: data.optNullableString("qlda_response_note"),
            qldaRespondedByAppUserId: data.optNullableString("qlda_responded_by_app_user_id"),
            qldaRespondedAt: data.optNullableString("qlda_responded_at"),
            entryRecruiterUpdated: data.optBool("entry_recruiter_updated", defaultValue: false),
            updatedRecruiterId: data.optNullableString("updated_recruiter_id"),
            version: data.optInt("version", defaultValue: 1),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseResolveDisputeResult(_ root: [String: Any], fallbackDisputeId: String = "") -> CrmResolveDisputeResult {
        let data = unwrapData(root)
        return CrmResolveDisputeResult(
            disputeId: data.optString("dispute_id", defaultValue: fallbackDisputeId),
            entryId: data.optString("entry_id"),
            careCycleId: data.optNullableString("care_cycle_id"),
            conversionId: data.optNullableString("conversion_id"),
            claimantAppUserId: data.optString("claimant_app_user_id"),
            previousCrmOwnerAppUserId: data.optNullableString("previous_crm_owner_app_user_id"),
            status: CrmAttributionDisputeStatus.fromRaw(data.optNullableString("status")) ?? .approvedForClaimant,
            resolutionNote: data.optNullableString("resolution_note"),
            resolvedByAppUserId: data.optNullableString("resolved_by_app_user_id"),
            resolvedAt: data.optNullableString("resolved_at"),
            entryRecruiterUpdated: data.optBool("entry_recruiter_updated", defaultValue: false),
            updatedRecruiterId: data.optNullableString("updated_recruiter_id"),
            version: data.optInt("version", defaultValue: 1),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseFilterPreset(_ dict: [String: Any]) -> CrmFilterPreset? {
        let data = (dict["preset"] as? [String: Any]) ?? unwrapData(dict)
        let id = data.optString("preset_id", "id")
        guard !id.isEmpty else { return nil }
        var payloadMap: [String: CrmJsonValue] = [:]
        if let rawPayload = data["filter_payload"] as? [String: Any] {
            for (k, v) in rawPayload {
                payloadMap[k] = CrmJsonValue.fromAny(v)
            }
        }
        return CrmFilterPreset(
            presetId: id,
            name: data.optString("name"),
            scopeKind: CrmPresetScope.fromRaw(data.optNullableString("scope_kind")) ?? .personal,
            ownerAppUserId: data.optString("owner_app_user_id"),
            filterPayload: payloadMap,
            version: data.optInt("version", defaultValue: 1),
            updatedAt: data.optString("updated_at")
        )
    }

    public static func parsePolicyAndPresets(_ root: [String: Any]) -> CrmPolicyAndPresets {
        let data = unwrapData(root)
        let policyObj = (data["policy"] as? [String: Any]) ?? [:]
        let policy = CrmPolicySettings(
            policyKey: policyObj.optString("policy_key", defaultValue: "DEFAULT"),
            leadProtectionWindowDays: policyObj.optInt("lead_protection_window_days", defaultValue: 14),
            appointmentProtectionGraceDays: policyObj.optInt("appointment_protection_grace_days", defaultValue: 3),
            handoffAutoMatchDays: policyObj.optInt("handoff_auto_match_days", defaultValue: 14),
            unworkedReclaimHours: policyObj.optInt("unworked_reclaim_hours", defaultValue: 24),
            defaultOffboardingCooldownDays: policyObj.optInt("default_offboarding_cooldown_days", defaultValue: 30),
            recareCooldownAfterClosedCycleDays: policyObj.optInt("recare_cooldown_after_closed_cycle_days", defaultValue: 30),
            excludedLeaveReasonKeywords: policyObj.optStringArray("excluded_leave_reason_keywords"),
            allowAgentSelfClaimQueue: policyObj.optBool("allow_agent_self_claim_queue", defaultValue: false),
            autoAssignOffboardingToRecruiter: policyObj.optBool("auto_assign_offboarding_to_recruiter", defaultValue: true),
            recruiterOffboardingPriorityDays: policyObj.optInt("recruiter_offboarding_priority_days", defaultValue: 7),
            autoAssignWebLeadToPm: policyObj.optBool("auto_assign_web_lead_to_pm", defaultValue: true),
            webLeadPmPriorityDays: policyObj.optInt("web_lead_pm_priority_days", defaultValue: 3),
            autoWeightedDispatchEnabled: policyObj.optBool("auto_weighted_dispatch_enabled", defaultValue: false),
            version: policyObj.optInt("version", defaultValue: 1),
            updatedByAppUserId: policyObj.optNullableString("updated_by_app_user_id"),
            updatedAt: policyObj.optString("updated_at")
        )
        let presets = data.optObjectArray("presets").compactMap { parseFilterPreset($0) }
        return CrmPolicyAndPresets(policy: policy, presets: presets)
    }

    public static func parseDeletePresetResult(_ root: [String: Any], fallbackPresetId: String = "") -> CrmDeletePresetResult {
        let data = unwrapData(root)
        return CrmDeletePresetResult(
            presetId: data.optString("preset_id", defaultValue: fallbackPresetId),
            deleted: data.optBool("deleted", defaultValue: true),
            version: data.optInt("version", defaultValue: 1),
            replayed: data.optBool("replayed", defaultValue: false)
        )
    }

    public static func parseNotificationsResponse(_ root: [String: Any]) -> CrmNotificationsResponse {
        let data = unwrapData(root)
        let items: [CrmNotificationItem] = data.optObjectArray("items").compactMap { obj in
            let id = obj.optString("notification_id", "id")
            guard !id.isEmpty else { return nil }
            let readAt = obj.optNullableString("read_at")
            let isRead = obj.optBool("is_read", defaultValue: readAt != nil)
            return CrmNotificationItem(
                notificationId: id,
                kind: CrmNotificationKind.fromRaw(obj.optNullableString("kind")) ?? .projectAppointment,
                careCycleId: obj.optNullableString("care_cycle_id"),
                appointmentId: obj.optNullableString("appointment_id"),
                disputeId: obj.optNullableString("dispute_id"),
                projectId: obj.optNullableString("project_id"),
                title: obj.optString("title", defaultValue: "Thông báo CRM"),
                body: obj.optString("body"),
                deepLinkPath: obj.optString("deep_link_path"),
                isRead: isRead,
                readAt: readAt,
                createdAt: obj.optString("created_at")
            )
        }
        let unreadCount = data.optInt("unread_count", defaultValue: items.filter { !$0.isRead }.count)
        return CrmNotificationsResponse(unreadCount: max(0, unreadCount), items: items)
    }

    public static func parseMarkNotificationsReadResult(_ root: [String: Any]) -> CrmMarkNotificationsReadResult {
        let data = unwrapData(root)
        return CrmMarkNotificationsReadResult(
            updatedCount: max(0, data.optInt("updated_count", defaultValue: 0)),
            unreadCount: max(0, data.optInt("unread_count", defaultValue: 0))
        )
    }
}

// MARK: - 5. CrmService (Per-Host 404 Capability Cache + Full PR #99 HTTP Service)

public final class CrmService: @unchecked Sendable {
    public static let shared = CrmService()

    public let httpClient: BackendHttpClient

    private let capabilityLock = NSLock()
    private var unavailableHosts: Set<String> = []

    public init(httpClient: BackendHttpClient = .shared) {
        self.httpClient = httpClient
    }

    // MARK: Per-Host 404 Capability Cache

    private func normalizedHostKey(forBaseUrl rawUrl: String) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let origin = BackendHttpClient.extractOrigin(from: url) {
            return origin.lowercased()
        }
        return trimmed.lowercased()
    }

    private var currentHostKey: String {
        normalizedHostKey(forBaseUrl: httpClient.baseUrl)
    }

    /// True ONLY when a capability probe (`/api/crm/access`, `/api/crm/handoffs`, `/api/crm/notifications`)
    /// returned an endpoint-missing `404` (`response.isNotFoundEndpoint`) on the current host.
    public var crmUnavailableForHost: Bool {
        isCrmUnavailable(forBaseUrl: httpClient.baseUrl)
    }

    public func isCrmUnavailable(forBaseUrl baseUrl: String) -> Bool {
        let key = normalizedHostKey(forBaseUrl: baseUrl)
        capabilityLock.lock()
        defer { capabilityLock.unlock() }
        return unavailableHosts.contains(key)
    }

    public func resetCapabilityCache() {
        capabilityLock.lock()
        unavailableHosts.removeAll()
        capabilityLock.unlock()
    }

    public static func resetCapabilityCache() {
        shared.resetCapabilityCache()
    }

    private func markHostUnavailable(_ hostKey: String) {
        capabilityLock.lock()
        unavailableHosts.insert(hostKey)
        capabilityLock.unlock()
    }

    private func clearHostUnavailable(_ hostKey: String) {
        capabilityLock.lock()
        unavailableHosts.remove(hostKey)
        capabilityLock.unlock()
    }

    /// Updates per-host capability cache ONLY for `/api/crm/access`, `/api/crm/handoffs`, `/api/crm/notifications`.
    /// Domain 404s (`CARE_CYCLE_NOT_FOUND`, `DISPUTE_NOT_FOUND`, `PERSON_NOT_FOUND`, etc.) and `401/403/503/network` NEVER set unavailable.
    private func recordCapabilityProbeResponse(_ response: BackendHttpResponse, hostKey: String) {
        if response.isNotFoundEndpoint {
            markHostUnavailable(hostKey)
        } else if response.isSuccess {
            clearHostUnavailable(hostKey)
        }
    }

    // MARK: Internal Response Failure Helper

    private func failureFromResponse<T>(_ response: BackendHttpResponse) -> MiniBiApiResult<T> {
        let msg = CrmLabels.errorMessage(forCode: response.errorCode, fallback: response.errorMessage)
        return .failure(
            message: msg,
            httpStatus: response.statusCode,
            errorCode: response.errorCode,
            rawBody: response.rawBody
        )
    }

    private func checkOkEnvelope<T>(_ response: BackendHttpResponse) -> (root: [String: Any]?, failure: MiniBiApiResult<T>?) {
        guard response.isSuccess, let root = response.jsonObject else {
            return (nil, failureFromResponse(response))
        }
        if let ok = root["ok"] as? Bool, !ok {
            let errDict = root["error"] as? [String: Any]
            let code = errDict?.optNullableString("code", "error_code")
                ?? root.optNullableString("code", "error_code")
            let rawMsg = errDict?.optNullableString("message", "detail")
                ?? root.optNullableString("message", "detail")
            return (
                nil,
                .failure(
                    message: CrmLabels.errorMessage(forCode: code, fallback: rawMsg),
                    httpStatus: response.statusCode,
                    errorCode: code,
                    rawBody: response.rawBody
                )
            )
        }
        return (root, nil)
    }

    private func idempotencyHeader(_ rawKey: String?) -> [String: String] {
        ["Idempotency-Key": CrmContract.sanitizeIdempotencyKey(rawKey)]
    }

    // MARK: 1. Access, Catalogs & Today

    /// `GET /api/crm/access` (capability probe).
    public func fetchAccess() async -> MiniBiApiResult<CrmAccessContext> {
        let hostKey = currentHostKey
        if isCrmUnavailable(forBaseUrl: hostKey) {
            return .failure(
                message: CrmLabels.crmUnavailableOnHostMessage,
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        let response = await httpClient.request(method: "GET", path: "/api/crm/access")
        recordCapabilityProbeResponse(response, hostKey: hostKey)
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmAccessContext>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parseAccessContext(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `GET /api/crm/catalogs`
    public func fetchCatalogs() async -> MiniBiApiResult<CrmCatalogs> {
        let response = await httpClient.request(method: "GET", path: "/api/crm/catalogs")
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmCatalogs>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parseCatalogs(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `GET /api/crm/today`
    public func fetchTodayWorkspace(isAgentOnly: Bool = false) async -> MiniBiApiResult<CrmTodayWorkspace> {
        let response = await httpClient.request(method: "GET", path: "/api/crm/today")
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmTodayWorkspace>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(
            CrmContract.parseTodayWorkspace(checked.root ?? [:], isAgentOnly: isAgentOnly),
            statusCode: response.statusCode
        )
    }

    // MARK: 2. Leads List, Phone Check, Create & 360° Detail

    /// `GET /api/crm/leads` (forces `pool_view=MINE` and hides vendor source metadata when `isAgentOnly == true`).
    public func fetchLeads(
        query: CrmLeadsQuery = CrmLeadsQuery(),
        isAgentOnly: Bool = false
    ) async -> MiniBiApiResult<CrmLeadsPage> {
        let queryItems = CrmContract.buildLeadsQueryItems(query, isAgentOnly: isAgentOnly)
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/leads",
            queryItems: queryItems
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmLeadsPage>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(
            CrmContract.parseLeadsPage(checked.root ?? [:], isAgentOnly: isAgentOnly),
            statusCode: response.statusCode
        )
    }

    /// `POST /api/crm/leads/phone-check` (`z.strictObject({ phone })`, NO `idempotency_key` in body).
    public func checkPhone(phone: String) async -> MiniBiApiResult<CrmPhoneCheckResult> {
        guard let body = CrmContract.buildPhoneCheckPayload(phone: phone) else {
            return .failure(
                message: "Số điện thoại chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0).",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let response = await httpClient.request(
            method: "POST",
            path: "/api/crm/leads/phone-check",
            jsonBody: body
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmPhoneCheckResult>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parsePhoneCheckResult(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `POST /api/crm/leads` (Header-only `Idempotency-Key`, accepts `200`/`201`).
    public func createLead(
        _ input: CrmCreateLeadInput,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmCreateLeadResult> {
        switch CrmContract.buildCreateLeadPayload(input) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/leads",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmCreateLeadResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(CrmContract.parseCreateLeadResult(checked.root ?? [:]), statusCode: response.statusCode)
        }
    }

    /// `GET /api/crm/leads/{careCycleId}` (360° profile).
    public func fetchLeadDetail(
        careCycleId: String,
        isAgentOnly: Bool = false
    ) async -> MiniBiApiResult<CrmCareCycleDetail> {
        guard let cleanId = CrmContract.normalizeUuid(careCycleId) else {
            return .failure(
                message: "Mã hồ sơ chăm sóc không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/leads/\(cleanId)"
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmCareCycleDetail>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        guard let detail = CrmContract.parseLeadDetail(checked.root ?? [:], isAgentOnly: isAgentOnly) else {
            return .failure(
                message: "Dữ liệu chi tiết hồ sơ CRM không hợp lệ.",
                httpStatus: response.statusCode,
                errorCode: "CRM_UNAVAILABLE"
            )
        }
        return .success(detail, statusCode: response.statusCode)
    }

    // MARK: 3. Convert Tier 1, Attempts, Appointments, Tags, Stop-Care & Assign

    /// `POST /api/crm/leads/{careCycleId}/convert-tier1` (NEVER `/convert-cccd`; Header-only `Idempotency-Key`).
    public func convertTier1(
        careCycleId: String,
        targetProjectId: String,
        useLinkedWorkerCccd: Bool = false,
        cccd: String? = nil,
        displayName: String? = nil,
        dateOfBirth: String? = nil,
        gender: String? = nil,
        phone: String? = nil,
        address: String? = nil,
        note: String? = nil,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmTier1CccdConvertResult> {
        guard let cleanCycleId = CrmContract.normalizeUuid(careCycleId) else {
            return .failure(
                message: "Mã hồ sơ chăm sóc không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let resolvedIdemKey = CrmContract.sanitizeIdempotencyKey(idempotencyKey)
        switch CrmContract.buildConvertTier1Payload(
            targetProjectId: targetProjectId,
            useLinkedWorkerCccd: useLinkedWorkerCccd,
            cccd: cccd,
            displayName: displayName,
            dateOfBirth: dateOfBirth,
            gender: gender,
            phone: phone,
            address: address,
            note: note,
            idempotencyKey: resolvedIdemKey
        ) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/leads/\(cleanCycleId)/convert-tier1",
                jsonBody: body,
                additionalHeaders: ["Idempotency-Key": resolvedIdemKey]
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmTier1CccdConvertResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(CrmContract.parseConvertTier1Result(checked.root ?? [:]), statusCode: response.statusCode)
        }
    }

    /// `POST /api/crm/leads/{careCycleId}/attempts` (Header-only `Idempotency-Key`).
    public func logAttempt(
        careCycleId: String,
        expectedVersion: Int = 1,
        channel: CrmAttemptChannel,
        outcome: CrmAttemptOutcome,
        direction: CrmAttemptDirection = .outbound,
        isMeaningfulTwoWay: Bool? = nil,
        nextStage: CrmStage? = nil,
        nextFollowUpAt: String? = nil,
        note: String? = nil,
        closeReasonCode: String? = nil,
        closeNote: String? = nil,
        markDoNotContact: Bool = false,
        dncReason: String? = nil,
        isAgentOnly: Bool = false,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmLogAttemptResult> {
        guard let cleanCycleId = CrmContract.normalizeUuid(careCycleId) else {
            return .failure(
                message: "Mã hồ sơ chăm sóc không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmContract.buildLogAttemptPayload(
            expectedVersion: expectedVersion,
            channel: channel,
            outcome: outcome,
            direction: direction,
            isMeaningfulTwoWay: isMeaningfulTwoWay,
            nextStage: nextStage,
            nextFollowUpAt: nextFollowUpAt,
            note: note,
            closeReasonCode: closeReasonCode,
            closeNote: closeNote,
            markDoNotContact: markDoNotContact,
            dncReason: dncReason,
            isAgentOnly: isAgentOnly
        ) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/leads/\(cleanCycleId)/attempts",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmLogAttemptResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmContract.parseLogAttemptResult(checked.root ?? [:], fallbackCareCycleId: cleanCycleId),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST`-ONLY `/api/crm/leads/{careCycleId}/appointments` (NEVER `PATCH`; Header-only `Idempotency-Key`).
    public func saveAppointment(
        careCycleId: String,
        appointmentId: String? = nil,
        expectedVersion: Int? = nil,
        appointmentKind: CrmAppointmentKind = .interview,
        scheduledAt: String,
        projectId: String? = nil,
        industrialParkId: String? = nil,
        handoffPhone: String? = nil,
        note: String? = nil,
        status: CrmAppointmentStatus = .scheduled,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmSaveAppointmentResult> {
        guard let cleanCycleId = CrmContract.normalizeUuid(careCycleId) else {
            return .failure(
                message: "Mã hồ sơ chăm sóc không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmContract.buildSaveAppointmentPayload(
            appointmentId: appointmentId,
            expectedVersion: expectedVersion,
            appointmentKind: appointmentKind,
            scheduledAt: scheduledAt,
            projectId: projectId,
            industrialParkId: industrialParkId,
            handoffPhone: handoffPhone,
            note: note,
            status: status
        ) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/leads/\(cleanCycleId)/appointments",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmSaveAppointmentResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmContract.parseSaveAppointmentResult(checked.root ?? [:], fallbackCareCycleId: cleanCycleId),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST /api/crm/leads/tags` for a single care cycle (Header-only `Idempotency-Key`).
    public func updateLeadTags(
        careCycleId: String,
        mode: CrmTagMode = .set,
        tagIds: [String],
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmUpdateTagsResult> {
        await updateLeadsTags(
            careCycleIds: [careCycleId],
            mode: mode,
            tagIds: tagIds,
            idempotencyKey: idempotencyKey
        )
    }

    /// `POST /api/crm/leads/tags` batch mutation (`SET` | `ADD` | `REMOVE`; Header-only `Idempotency-Key`).
    public func updateLeadsTags(
        careCycleIds: [String],
        mode: CrmTagMode = .set,
        tagIds: [String],
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmUpdateTagsResult> {
        switch CrmContract.buildUpdateLeadTagsPayload(careCycleIds: careCycleIds, mode: mode, tagIds: tagIds) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/leads/tags",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmUpdateTagsResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(CrmContract.parseUpdateTagsResult(checked.root ?? [:]), statusCode: response.statusCode)
        }
    }

    /// `POST /api/crm/leads/stop-care` for a single care cycle (Header-only `Idempotency-Key`).
    public func submitStopCare(
        careCycleId: String,
        action: CrmStopCareAction,
        reason: CrmStopCareReasonCode? = nil,
        note: String? = nil,
        isAgentOnly: Bool = false,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmStopCareResult> {
        await submitStopCareBatch(
            careCycleIds: [careCycleId],
            action: action,
            reason: reason,
            note: note,
            isAgentOnly: isAgentOnly,
            idempotencyKey: idempotencyKey
        )
    }

    /// `POST /api/crm/leads/stop-care` batch mutation (Header-only `Idempotency-Key`).
    public func submitStopCareBatch(
        careCycleIds: [String],
        action: CrmStopCareAction,
        reason: CrmStopCareReasonCode? = nil,
        note: String? = nil,
        isAgentOnly: Bool = false,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmStopCareResult> {
        switch CrmContract.buildStopCarePayload(
            careCycleIds: careCycleIds,
            action: action,
            reason: reason,
            note: note,
            isAgentOnly: isAgentOnly
        ) {
        case .failure(let err):
            let status = err.code == "CRM_FORBIDDEN" ? 403 : 400
            return .failure(message: err.message, httpStatus: status, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/leads/stop-care",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmStopCareResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmContract.parseStopCareResult(checked.root ?? [:], fallbackAction: action),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST /api/crm/leads/assign` (Header-only `Idempotency-Key`).
    public func assignOrClaimLeads(
        action: CrmAssignAction,
        careCycleIds: [String]? = nil,
        targetAppUserId: String? = nil,
        claimCount: Int? = nil,
        poolBucket: CrmPoolBucket = .all,
        reason: String? = nil,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmAssignLeadsResult> {
        var body: [String: Any] = [
            "action": action.rawValue,
            "pool_bucket": poolBucket.rawValue
        ]
        if let careCycleIds, !careCycleIds.isEmpty {
            let cleanIds = careCycleIds.compactMap { CrmContract.normalizeUuid($0) }
            guard cleanIds.count == careCycleIds.count else {
                return .failure(message: "Danh sách hồ sơ phân công không hợp lệ.", httpStatus: 400, errorCode: "CRM_VALIDATION_ERROR")
            }
            body["care_cycle_ids"] = cleanIds
        }
        if let rawTarget = targetAppUserId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawTarget.isEmpty {
            guard let cleanTarget = CrmContract.normalizeUuid(rawTarget) else {
                return .failure(message: "Mã nhân sự phụ trách không hợp lệ.", httpStatus: 400, errorCode: "CRM_TARGET_USER_INVALID")
            }
            body["target_app_user_id"] = cleanTarget
        }
        if let claimCount {
            body["claim_count"] = claimCount
        }
        if let cleanReason = CrmContract.sanitizeSingleLine(reason, maxLength: 500) {
            body["reason"] = cleanReason
        }
        let response = await httpClient.request(
            method: "POST",
            path: "/api/crm/leads/assign",
            jsonBody: body,
            additionalHeaders: idempotencyHeader(idempotencyKey)
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmAssignLeadsResult>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parseAssignLeadsResult(checked.root ?? [:]), statusCode: response.statusCode)
    }

    // MARK: 4. Mismatch, Handoffs & Disputes (PR #99)

    /// `POST /api/crm/leads/{careCycleId}/acknowledge-mismatch` (Header-only `Idempotency-Key`).
    public func acknowledgeMismatch(
        careCycleId: String,
        note: String? = nil,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmAcknowledgeMismatchResult> {
        guard let cleanCycleId = CrmContract.normalizeUuid(careCycleId) else {
            return .failure(
                message: "Mã hồ sơ chăm sóc không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let body = CrmContract.buildAcknowledgeMismatchPayload(note: note)
        let response = await httpClient.request(
            method: "POST",
            path: "/api/crm/leads/\(cleanCycleId)/acknowledge-mismatch",
            jsonBody: body,
            additionalHeaders: idempotencyHeader(idempotencyKey)
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmAcknowledgeMismatchResult>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(
            CrmContract.parseAcknowledgeMismatchResult(checked.root ?? [:], fallbackCareCycleId: cleanCycleId),
            statusCode: response.statusCode
        )
    }

    /// `POST /api/crm/disputes` (strict body: `entry_id`, `reason` `10...1500`, optional `care_cycle_id`; Header-only `Idempotency-Key`).
    public func createDispute(
        entryId: String,
        reason: String,
        careCycleId: String? = nil,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmCreateDisputeResult> {
        switch CrmContract.buildCreateDisputePayload(
            entryId: entryId,
            reason: reason,
            careCycleId: careCycleId
        ) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/disputes",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmCreateDisputeResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(CrmContract.parseCreateDisputeResult(checked.root ?? [:]), statusCode: response.statusCode)
        }
    }

    /// `POST /api/crm/leads/{careCycleId}/recheck-dispute` (Header-only `Idempotency-Key`).
    public func recheckDispute(
        careCycleId: String,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmRecheckDisputeResult> {
        guard let cleanCycleId = CrmContract.normalizeUuid(careCycleId) else {
            return .failure(
                message: "Mã hồ sơ chăm sóc không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let response = await httpClient.request(
            method: "POST",
            path: "/api/crm/leads/\(cleanCycleId)/recheck-dispute",
            jsonBody: CrmContract.buildRecheckDisputePayload(),
            additionalHeaders: idempotencyHeader(idempotencyKey)
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmRecheckDisputeResult>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(
            CrmContract.parseRecheckDisputeResult(checked.root ?? [:], fallbackCareCycleId: cleanCycleId),
            statusCode: response.statusCode
        )
    }

    /// `GET /api/crm/handoffs` (capability probe; ONLY optional `project_id` query param — NEVER `status`, `page`, `page_size`).
    public func fetchHandoffs(projectId: String? = nil) async -> MiniBiApiResult<CrmPendingHandoffsResponse> {
        let hostKey = currentHostKey
        if isCrmUnavailable(forBaseUrl: hostKey) {
            return .failure(
                message: CrmLabels.crmUnavailableOnHostMessage,
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        let queryItems = CrmContract.buildHandoffsQueryItems(projectId: projectId)
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/handoffs",
            queryItems: queryItems
        )
        recordCapabilityProbeResponse(response, hostKey: hostKey)
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmPendingHandoffsResponse>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parsePendingHandoffsResponse(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `POST /api/crm/handoffs/{conversionId}/reject` (`reason` `3...500` chars; Header-only `Idempotency-Key`).
    public func rejectHandoff(
        conversionId: String,
        reason: String,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmRejectHandoffResult> {
        guard let cleanConversionId = CrmContract.normalizeUuid(conversionId) else {
            return .failure(
                message: "Mã phiếu bàn giao không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmContract.buildRejectHandoffPayload(reason: reason) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/handoffs/\(cleanConversionId)/reject",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmRejectHandoffResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmContract.parseRejectHandoffResult(checked.root ?? [:], fallbackConversionId: cleanConversionId),
                statusCode: response.statusCode
            )
        }
    }

    /// `GET /api/crm/disputes` (wire query accepts ONLY `status`, `page`, `page_size`; flat `{ page, page_size, total, items }`).
    /// Optional `projectId` filters parsed items client-side without emitting an unsupported wire query key.
    public func fetchDisputes(
        page: Int = 1,
        pageSize: Int = 20,
        status: CrmDisputeStatusFilter? = nil,
        projectId: String? = nil
    ) async -> MiniBiApiResult<CrmDisputesPage> {
        let queryItems = CrmContract.buildDisputesQueryItems(page: page, pageSize: pageSize, status: status)
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/disputes",
            queryItems: queryItems
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmDisputesPage>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(
            CrmContract.parseDisputesPage(checked.root ?? [:], filterProjectId: projectId),
            statusCode: response.statusCode
        )
    }

    /// `POST /api/crm/disputes/lookup` (`z.strictObject`, NO `idempotency_key` in body).
    public func lookupDisputes(
        phoneOrCccd: String? = nil,
        careCycleId: String? = nil
    ) async -> MiniBiApiResult<[CrmDisputeLookupItem]> {
        switch CrmContract.buildLookupDisputesPayload(phoneOrCccd: phoneOrCccd, careCycleId: careCycleId) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/disputes/lookup",
                jsonBody: body
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<[CrmDisputeLookupItem]>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(CrmContract.parseLookupDisputesResponse(checked.root ?? [:]), statusCode: response.statusCode)
        }
    }

    /// `POST /api/crm/disputes/{disputeId}/qlda-respond` (`HANDLED` | `DECLINED`; `note` `3...1000` required when `DECLINED`; Header-only `Idempotency-Key`).
    public func qldaRespondDispute(
        disputeId: String,
        decision: CrmQldaDisputeDecision,
        note: String? = nil,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmQldaRespondDisputeResult> {
        guard let cleanDisputeId = CrmContract.normalizeUuid(disputeId) else {
            return .failure(
                message: "Mã khiếu nại ghi công không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmContract.buildQldaRespondDisputePayload(decision: decision, note: note) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/disputes/\(cleanDisputeId)/qlda-respond",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmQldaRespondDisputeResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmContract.parseQldaRespondDisputeResult(checked.root ?? [:], fallbackDisputeId: cleanDisputeId),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST /api/crm/disputes/{disputeId}/resolve` (`APPROVE_CLAIMANT` | `REJECT`; Header-only `Idempotency-Key`).
    public func resolveDispute(
        disputeId: String,
        expectedVersion: Int = 1,
        decision: CrmDisputeResolveDecision,
        note: String,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmResolveDisputeResult> {
        guard let cleanDisputeId = CrmContract.normalizeUuid(disputeId) else {
            return .failure(
                message: "Mã khiếu nại ghi công không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmContract.buildResolveDisputePayload(
            expectedVersion: expectedVersion,
            decision: decision,
            note: note
        ) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/disputes/\(cleanDisputeId)/resolve",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmResolveDisputeResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmContract.parseResolveDisputeResult(checked.root ?? [:], fallbackDisputeId: cleanDisputeId),
                statusCode: response.statusCode
            )
        }
    }

    // MARK: 5. Policy & Saved Presets

    /// `GET /api/crm/policy` (`{ policy, presets }`).
    public func fetchPolicyAndPresets() async -> MiniBiApiResult<CrmPolicyAndPresets> {
        let response = await httpClient.request(method: "GET", path: "/api/crm/policy")
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmPolicyAndPresets>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parsePolicyAndPresets(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `POST /api/crm/presets` (Header-only `Idempotency-Key`).
    public func savePreset(
        name: String,
        filters: [String: CrmJsonValue],
        presetId: String? = nil,
        expectedVersion: Int? = nil,
        scopeKind: CrmPresetScope = .personal,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmFilterPreset> {
        switch CrmContract.buildSavePresetPayload(
            name: name,
            filters: filters,
            presetId: presetId,
            expectedVersion: expectedVersion,
            scopeKind: scopeKind
        ) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/presets",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmFilterPreset>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            guard let preset = CrmContract.parseFilterPreset(checked.root ?? [:]) else {
                return .failure(
                    message: "Không thể đọc dữ liệu bộ lọc vừa lưu.",
                    httpStatus: response.statusCode,
                    errorCode: "CRM_UNAVAILABLE"
                )
            }
            return .success(preset, statusCode: response.statusCode)
        }
    }

    /// `DELETE /api/crm/presets/{presetId}?expected_version=<v>` (empty body, no `Content-Type`, Header-only `Idempotency-Key`).
    public func deletePreset(
        presetId: String,
        expectedVersion: Int,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmDeletePresetResult> {
        guard let cleanPresetId = CrmContract.normalizeUuid(presetId) else {
            return .failure(
                message: "Mã bộ lọc đã lưu không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        guard expectedVersion >= 1 else {
            return .failure(
                message: "Phiên bản bộ lọc không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let response = await httpClient.request(
            method: "DELETE",
            path: "/api/crm/presets/\(cleanPresetId)",
            queryItems: CrmContract.buildDeletePresetQueryItems(expectedVersion: expectedVersion),
            jsonBody: nil,
            additionalHeaders: idempotencyHeader(idempotencyKey)
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmDeletePresetResult>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(
            CrmContract.parseDeletePresetResult(checked.root ?? [:], fallbackPresetId: cleanPresetId),
            statusCode: response.statusCode
        )
    }

    // MARK: 6. CRM Notifications

    /// `GET /api/crm/notifications` (capability probe).
    public func fetchNotifications(limit: Int = 30) async -> MiniBiApiResult<CrmNotificationsResponse> {
        let hostKey = currentHostKey
        if isCrmUnavailable(forBaseUrl: hostKey) {
            return .failure(
                message: CrmLabels.crmUnavailableOnHostMessage,
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/notifications",
            queryItems: CrmContract.buildNotificationsQueryItems(limit: limit)
        )
        recordCapabilityProbeResponse(response, hostKey: hostKey)
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmNotificationsResponse>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parseNotificationsResponse(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `POST /api/crm/notifications` (`z.strictObject({ notification_ids })`, NO `idempotency_key` in body).
    public func markNotificationsRead(notificationIds: [String]) async -> MiniBiApiResult<CrmMarkNotificationsReadResult> {
        switch CrmContract.buildMarkNotificationsReadPayload(notificationIds: notificationIds) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/notifications",
                jsonBody: body
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmMarkNotificationsReadResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(CrmContract.parseMarkNotificationsReadResult(checked.root ?? [:]), statusCode: response.statusCode)
        }
    }

    /// `POST /api/crm/notifications` (`z.strictObject({ mark_all: true })`, NO `idempotency_key` in body).
    public func markAllNotificationsRead() async -> MiniBiApiResult<CrmMarkNotificationsReadResult> {
        let response = await httpClient.request(
            method: "POST",
            path: "/api/crm/notifications",
            jsonBody: CrmContract.buildMarkAllNotificationsReadPayload()
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmMarkNotificationsReadResult>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmContract.parseMarkNotificationsReadResult(checked.root ?? [:]), statusCode: response.statusCode)
    }
}
