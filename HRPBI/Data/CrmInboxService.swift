import Foundation

// MARK: - CRM Mobile Đợt 2 — Omnichannel Inbox (Zalo OA & Fanpage) Wire Contracts & Service
// Strict wire invariants (Live BI Backend 875d57c2):
// - Every POST to `/api/crm/inbox/**` emits `Origin` + `Idempotency-Key` (`crm_<uuid>`) ONLY in HTTP Header — NEVER inside JSON body.
// - Body size strictly `<= 32,768` bytes (`PAYLOAD_TOO_LARGE` client guard) and 0 forbidden authority headers.
// - `GET /api/crm/inbox/conversations` emits ONLY allowed query keys (`bucket`, `channel_kind`, `assigned_app_user_id`, `only_sla_breached`, `search`, `page`, `page_size`) with zero duplicate keys.
// - Strict RBAC: `CRM_AGENT` sees ONLY 1 tab (`MY_ASSIGNED` -> "Hội thoại của tôi"); `CRM_BOD_VIEWER` & `isPartner` make 0 calls to `/api/crm/inbox/**`.
// - Strict `SEC-03` guard (`!thread.phone_masked && thread.cycle?.queue_state == "ASSIGNED"`): prevents raw 403 on send/ZNS even for Managers on unassigned conversations.

// MARK: - 1. Inbox Enums & Tab Specs

public enum CrmInboxBucket: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case all = "ALL"
    case needsAssignment = "NEEDS_ASSIGNMENT"
    case botActive = "BOT_ACTIVE"
    case humanActive = "HUMAN_ACTIVE"
    case capturedOrConverted = "CAPTURED_OR_CONVERTED"
    case myAssigned = "MY_ASSIGNED"
    case claimableQueue = "CLAIMABLE_QUEUE"

    public var id: String { rawValue }

    public static func fromRaw(_ raw: String?) -> CrmInboxBucket? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        return CrmInboxBucket(rawValue: clean)
    }
}

public struct CrmInboxTabSpec: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { bucket.rawValue }
    public let bucket: CrmInboxBucket
    public let labelVi: String

    public init(bucket: CrmInboxBucket, labelVi: String) {
        self.bucket = bucket
        self.labelVi = labelVi
    }

    public func count(from counts: CrmInboxBucketCounts) -> Int {
        switch bucket {
        case .all:
            return counts.all
        case .needsAssignment:
            return counts.needsAssignment
        case .botActive:
            return counts.botActive
        case .humanActive:
            return counts.humanActive
        case .capturedOrConverted:
            return counts.capturedOrConverted
        case .myAssigned:
            return counts.myAssigned
        case .claimableQueue:
            return counts.claimableQueue
        }
    }
}

public enum CrmInboxChannelKind: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case zaloOa = "ZALO_OA"
    case facebookPage = "FACEBOOK_PAGE"

    public var id: String { rawValue }

    public var labelVi: String {
        switch self {
        case .zaloOa:
            return "Zalo OA"
        case .facebookPage:
            return "Fanpage Facebook"
        }
    }

    public var shortLabelVi: String {
        switch self {
        case .zaloOa:
            return "Zalo OA"
        case .facebookPage:
            return "Fanpage"
        }
    }

    public static func fromRaw(_ raw: String?) -> CrmInboxChannelKind? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !clean.isEmpty else {
            return nil
        }
        if let exact = CrmInboxChannelKind(rawValue: clean) {
            return exact
        }
        if clean == "FACEBOOK" || clean == "FB" || clean == "MESSENGER" {
            return .facebookPage
        }
        if clean == "ZALO" {
            return .zaloOa
        }
        return nil
    }
}

public enum CrmInboxSenderKind: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case inboundCustomer = "INBOUND_CUSTOMER"
    case outboundAgent = "OUTBOUND_AGENT"
    case outboundBot = "OUTBOUND_BOT"
    case outboundZns = "OUTBOUND_ZNS"
    case systemEvent = "SYSTEM_EVENT"

    public var id: String { rawValue }

    public static func fromRaw(_ raw: String?, fallbackDirection: String? = nil) -> CrmInboxSenderKind {
        if let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
           let exact = CrmInboxSenderKind(rawValue: clean) {
            return exact
        }
        switch fallbackDirection?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "INBOUND":
            return .inboundCustomer
        case "OUTBOUND":
            return .outboundAgent
        default:
            return .systemEvent
        }
    }
}

public enum CrmInboxAssignAction: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable, Codable {
    case claim = "CLAIM"
    case assign = "ASSIGN"
    case reassign = "REASSIGN"

    public var id: String { rawValue }
}

public enum CrmInboxWindowStatusKind: String, Equatable, Hashable, Sendable {
    case noConversation
    case windowExpired
    case humanActive
    case freeWindowOpen
    case apiWindowOpen
}

public enum CrmInboxWindowStatusTone: String, Equatable, Hashable, Sendable {
    case neutral
    case success
    case info
    case warning
}

public struct CrmInboxWindowStatus: Equatable, Hashable, Sendable {
    public let kind: CrmInboxWindowStatusKind
    public let title: String
    public let compactTitle: String
    public let secondaryText: String?
    public let canSendMessage: Bool
    public let recommendZnsInvite: Bool
    public let tone: CrmInboxWindowStatusTone

    public init(
        kind: CrmInboxWindowStatusKind,
        title: String,
        compactTitle: String? = nil,
        secondaryText: String? = nil,
        canSendMessage: Bool,
        recommendZnsInvite: Bool,
        tone: CrmInboxWindowStatusTone
    ) {
        self.kind = kind
        self.title = title
        self.compactTitle = compactTitle ?? title
        self.secondaryText = secondaryText
        self.canSendMessage = canSendMessage
        self.recommendZnsInvite = recommendZnsInvite
        self.tone = tone
    }
}

// MARK: - 2. Pure Vietnamese Inbox Labels (`CrmInboxLabels`)

public enum CrmInboxLabels {
    public static let tabNeedsAssignment = "Chưa gán / Cần hỗ trợ"
    public static let tabBotActive = "Bot đang trả lời"
    public static let tabHumanActive = "Đang tư vấn"
    public static let tabCapturedOrConverted = "Đã có SĐT / Chốt việc"
    public static let tabMyAssigned = "Hội thoại của tôi"

    public static let slaBreachedBadge = "Quá hạn 10 phút"
    public static let slaBreachedCompactBadge = "Quá hạn >10p"
    public static let claimNextButton = "Nhận tiếp theo"
    public static let sec03HelperText = "Nhận hoặc giao phụ trách hội thoại để bắt đầu gửi tin nhắn"
    public static let sec03ClaimNowButton = "Nhận tư vấn ngay"
    public static let sec03AssignStaffButton = "Giao nhân viên"
    public static let reassignStaffMenuTitle = "Chuyển người phụ trách"

    public static let botBadgeLabel = "Bot tự động"
    public static let znsBadgeLabel = "Lời mời ZNS"
    public static let sendZnsInviteCta = "Gửi lời mời ZNS"
    public static let openProfile360Cta = "Mở hồ sơ 360°"
    public static let openProfile360CompactChip = "Hồ sơ 360°"
    public static let openChatThreadCta = "Mở khung chat"
    public static let attachPhoneManualCta = "Gắn SĐT"
    public static let attachPhoneBannerCta = "+ Gắn SĐT"

    public static let windowNoConversationTitle = "Chưa có hội thoại Zalo OA / Facebook"
    public static let windowExpiredTitle = "Đã hết cửa sổ chat tự do — Gửi lời mời ZNS để mở lại"
    public static let windowApiSecondaryText = "Phiên chat miễn phí 24h/48h đã hết · gửi theo chế độ CSKH"

    public static let protectedOwnerReassignedBanner =
        "Số điện thoại thuộc hồ sơ đang trong thời hạn bảo hộ của nhân sự khác nên hội thoại đã được chuyển về người đang phụ trách"

    public static func attachExtractedPhoneChipLabel(_ phone: String) -> String {
        "Gắn SĐT \(phone)"
    }

    public static func deliveryStatusLabel(_ raw: String?) -> String? {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "DELIVERED", "READ", "SEEN":
            return "Đã nhận"
        case "SENT":
            return "Đã gửi"
        case "FAILED", "ERROR":
            return "Gửi lỗi"
        case "PENDING", "QUEUED":
            return "Đang gửi"
        default:
            return nil
        }
    }

    public static var allUserFacingLabels: [String] {
        [
            tabNeedsAssignment,
            tabBotActive,
            tabHumanActive,
            tabCapturedOrConverted,
            tabMyAssigned,
            slaBreachedBadge,
            slaBreachedCompactBadge,
            claimNextButton,
            sec03HelperText,
            sec03ClaimNowButton,
            sec03AssignStaffButton,
            reassignStaffMenuTitle,
            botBadgeLabel,
            znsBadgeLabel,
            sendZnsInviteCta,
            openProfile360Cta,
            openProfile360CompactChip,
            openChatThreadCta,
            attachPhoneManualCta,
            attachPhoneBannerCta,
            windowNoConversationTitle,
            windowExpiredTitle,
            windowApiSecondaryText,
            protectedOwnerReassignedBanner
        ]
    }
}

// MARK: - 3. Inbox Wire DTOs

public struct CrmInboxBucketCounts: Equatable, Hashable, Sendable {
    public let all: Int
    public let needsAssignment: Int
    public let botActive: Int
    public let humanActive: Int
    public let capturedOrConverted: Int
    public let myAssigned: Int
    public let claimableQueue: Int
    public let slaBreached: Int

    public static let zero = CrmInboxBucketCounts()

    public init(
        all: Int = 0,
        needsAssignment: Int = 0,
        botActive: Int = 0,
        humanActive: Int = 0,
        capturedOrConverted: Int = 0,
        myAssigned: Int = 0,
        claimableQueue: Int = 0,
        slaBreached: Int = 0
    ) {
        self.all = max(0, all)
        self.needsAssignment = max(0, needsAssignment)
        self.botActive = max(0, botActive)
        self.humanActive = max(0, humanActive)
        self.capturedOrConverted = max(0, capturedOrConverted)
        self.myAssigned = max(0, myAssigned)
        self.claimableQueue = max(0, claimableQueue)
        self.slaBreached = max(0, slaBreached)
    }
}

public struct CrmInboxConversationsQuery: Equatable, Hashable, Sendable {
    public var bucket: CrmInboxBucket
    public var channelKind: CrmInboxChannelKind?
    public var assignedAppUserId: String?
    public var onlySlaBreached: Bool
    public var search: String?
    public var page: Int
    public var pageSize: Int

    public init(
        bucket: CrmInboxBucket = .myAssigned,
        channelKind: CrmInboxChannelKind? = nil,
        assignedAppUserId: String? = nil,
        onlySlaBreached: Bool = false,
        search: String? = nil,
        page: Int = 1,
        pageSize: Int = 20
    ) {
        self.bucket = bucket
        self.channelKind = channelKind
        self.assignedAppUserId = assignedAppUserId
        self.onlySlaBreached = onlySlaBreached
        self.search = search
        self.page = page
        self.pageSize = pageSize
    }

    public func activeFilterCount(canManageCrm: Bool) -> Int {
        var count = 0
        if channelKind != nil { count += 1 }
        if onlySlaBreached { count += 1 }
        if canManageCrm, let assignee = assignedAppUserId, !assignee.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            count += 1
        }
        return count
    }
}

public struct CrmInboxConversationSummary: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { conversationId }
    public let conversationId: String
    public let channelAccountId: String
    public let channelAccountName: String?
    public let channelKind: CrmInboxChannelKind
    public let externalThreadId: String?
    public let externalDisplayName: String?
    public let externalAvatarUrl: String?
    public let contactId: String?
    public let contactFullName: String?
    public let primaryPhone: String?
    public let phoneMasked: Bool
    public let hasPhone: Bool
    public let careCycleId: String?
    public let queueState: CrmQueueState?
    public let stage: CrmStage?
    public let assignedAppUserId: String?
    public let assignedDisplayName: String?
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let botActive: Bool
    public let humanActive: Bool
    public let humanActiveUntil: String?
    public let freeWindowOpen: Bool
    public let freeWindowExpiresAt: String?
    public let apiWindowOpen: Bool
    public let apiWindowExpiresAt: String?
    public let lastInboundAt: String?
    public let lastOutboundAt: String?
    public let lastMessageAt: String?
    public let lastMessagePreview: String?
    public let lastMessageSenderKind: String?
    public let waitingAgentReplySince: String?
    public let slaBreached: Bool
    public let unreadCount: Int
    public let needsHumanHandoff: Bool
    public let tags: [CrmTagRef]
    public let version: Int

    public var displayTitle: String {
        if let name = contactFullName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        if let ext = externalDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines), !ext.isEmpty {
            return ext
        }
        return "Khách hàng \(channelKind.shortLabelVi)"
    }

    public init(
        conversationId: String,
        channelAccountId: String = "",
        channelAccountName: String? = nil,
        channelKind: CrmInboxChannelKind = .zaloOa,
        externalThreadId: String? = nil,
        externalDisplayName: String? = nil,
        externalAvatarUrl: String? = nil,
        contactId: String? = nil,
        contactFullName: String? = nil,
        primaryPhone: String? = nil,
        phoneMasked: Bool = false,
        hasPhone: Bool = false,
        careCycleId: String? = nil,
        queueState: CrmQueueState? = nil,
        stage: CrmStage? = nil,
        assignedAppUserId: String? = nil,
        assignedDisplayName: String? = nil,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        botActive: Bool = false,
        humanActive: Bool = false,
        humanActiveUntil: String? = nil,
        freeWindowOpen: Bool = false,
        freeWindowExpiresAt: String? = nil,
        apiWindowOpen: Bool = false,
        apiWindowExpiresAt: String? = nil,
        lastInboundAt: String? = nil,
        lastOutboundAt: String? = nil,
        lastMessageAt: String? = nil,
        lastMessagePreview: String? = nil,
        lastMessageSenderKind: String? = nil,
        waitingAgentReplySince: String? = nil,
        slaBreached: Bool = false,
        unreadCount: Int = 0,
        needsHumanHandoff: Bool = false,
        tags: [CrmTagRef] = [],
        version: Int = 1
    ) {
        self.conversationId = conversationId
        self.channelAccountId = channelAccountId
        self.channelAccountName = channelAccountName
        self.channelKind = channelKind
        self.externalThreadId = externalThreadId
        self.externalDisplayName = externalDisplayName
        self.externalAvatarUrl = externalAvatarUrl
        self.contactId = contactId
        self.contactFullName = contactFullName
        self.primaryPhone = primaryPhone
        self.phoneMasked = phoneMasked
        self.hasPhone = hasPhone
        self.careCycleId = careCycleId
        self.queueState = queueState
        self.stage = stage
        self.assignedAppUserId = assignedAppUserId
        self.assignedDisplayName = assignedDisplayName
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.botActive = botActive
        self.humanActive = humanActive
        self.humanActiveUntil = humanActiveUntil
        self.freeWindowOpen = freeWindowOpen
        self.freeWindowExpiresAt = freeWindowExpiresAt
        self.apiWindowOpen = apiWindowOpen
        self.apiWindowExpiresAt = apiWindowExpiresAt
        self.lastInboundAt = lastInboundAt
        self.lastOutboundAt = lastOutboundAt
        self.lastMessageAt = lastMessageAt
        self.lastMessagePreview = lastMessagePreview
        self.lastMessageSenderKind = lastMessageSenderKind
        self.waitingAgentReplySince = waitingAgentReplySince
        self.slaBreached = slaBreached
        self.unreadCount = max(0, unreadCount)
        self.needsHumanHandoff = needsHumanHandoff
        self.tags = tags
        self.version = version
    }
}

public struct CrmInboxConversationsPage: Equatable, Sendable {
    public let items: [CrmInboxConversationSummary]
    public let pagination: CrmPagination
    public let bucketCounts: CrmInboxBucketCounts

    public init(
        items: [CrmInboxConversationSummary] = [],
        pagination: CrmPagination = CrmPagination(),
        bucketCounts: CrmInboxBucketCounts = .zero
    ) {
        self.items = items
        self.pagination = pagination
        self.bucketCounts = bucketCounts
    }
}

public struct CrmInboxAttachmentSummary: Equatable, Hashable, Sendable {
    public let kindLabelVi: String
    public let fileNameOrTitle: String?
    public let httpsUrl: URL?

    public init(kindLabelVi: String, fileNameOrTitle: String? = nil, httpsUrl: URL? = nil) {
        self.kindLabelVi = kindLabelVi
        self.fileNameOrTitle = fileNameOrTitle
        self.httpsUrl = httpsUrl
    }
}

public struct CrmInboxMessageItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { messageId }
    public let messageId: String
    public let conversationId: String
    public let senderKind: CrmInboxSenderKind
    public let senderAppUserId: String?
    public let senderDisplayName: String?
    public let contentType: String
    public let bodyText: String?
    public let attachmentMeta: [String: CrmJsonValue]?
    public let extractedPhoneNormalized: String?
    public let deliveryStatus: String?
    public let deliveryErrorCode: String?
    public let deliveryErrorMessage: String?
    public let createdAt: String

    public var isFailedDelivery: Bool {
        let s = deliveryStatus?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return s == "FAILED" || s == "ERROR"
    }

    /// Maps `deliveryErrorMessage ?? deliveryErrorCode -> BackendHttpClient.codeMessagesVi` without ever leaking raw uppercase codes.
    public var resolvedDeliveryFailureReasonVi: String? {
        guard isFailedDelivery else { return nil }
        if let explicitMsg = deliveryErrorMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
           !explicitMsg.isEmpty {
            return explicitMsg
        }
        if let rawCode = deliveryErrorCode?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawCode.isEmpty {
            if let mapped = BackendHttpClient.codeMessagesVi[rawCode.uppercased()] {
                return mapped
            }
            return BackendHttpClient.codeMessagesVi["CHANNEL_SEND_FAILED"]
                ?? "Gửi tin nhắn qua kênh thất bại. Vui lòng thử lại."
        }
        return nil
    }

    public var attachmentSummary: CrmInboxAttachmentSummary? {
        let upperType = contentType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let hasAttachmentType = ["IMAGE", "FILE", "STICKER", "POSTBACK", "AUDIO", "VIDEO"].contains(upperType)
        guard hasAttachmentType || (attachmentMeta != nil && !(attachmentMeta?.isEmpty ?? true)) else {
            return nil
        }

        let kindLabel: String = {
            switch upperType {
            case "IMAGE": return "Hình ảnh đính kèm"
            case "STICKER": return "Nhãn dán"
            case "FILE": return "Tệp đính kèm"
            case "POSTBACK": return "Thao tác nút bấm"
            case "AUDIO": return "Tin nhắn thoại"
            case "VIDEO": return "Video đính kèm"
            default: return "Đính kèm"
            }
        }()

        var candidateUrlString: String?
        var candidateTitle: String?

        func inspectMap(_ map: [String: CrmJsonValue]) {
            if candidateUrlString == nil {
                for key in ["image_url", "url", "file_url", "preview_url", "thumbnail_url", "sticker_url", "media_url"] {
                    if let s = map[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                        candidateUrlString = s
                        break
                    }
                }
            }
            if candidateTitle == nil {
                for key in ["file_name", "filename", "title", "label", "name", "caption", "payload"] {
                    if let s = map[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                        candidateTitle = s
                        break
                    }
                }
            }
        }

        if let meta = attachmentMeta {
            inspectMap(meta)
            if case .array(let arr) = meta["items"] ?? meta["attachments"] ?? .null {
                for elem in arr {
                    if case .object(let sub) = elem {
                        inspectMap(sub)
                    }
                }
            }
        }

        var safeHttpsUrl: URL?
        if let rawUrl = candidateUrlString,
           let parsed = URL(string: rawUrl),
           parsed.scheme?.lowercased() == "https" {
            safeHttpsUrl = parsed
        }

        return CrmInboxAttachmentSummary(
            kindLabelVi: kindLabel,
            fileNameOrTitle: candidateTitle,
            httpsUrl: safeHttpsUrl
        )
    }

    public init(
        messageId: String,
        conversationId: String = "",
        senderKind: CrmInboxSenderKind = .inboundCustomer,
        senderAppUserId: String? = nil,
        senderDisplayName: String? = nil,
        contentType: String = "TEXT",
        bodyText: String? = nil,
        attachmentMeta: [String: CrmJsonValue]? = nil,
        extractedPhoneNormalized: String? = nil,
        deliveryStatus: String? = nil,
        deliveryErrorCode: String? = nil,
        deliveryErrorMessage: String? = nil,
        createdAt: String = ""
    ) {
        self.messageId = messageId
        self.conversationId = conversationId
        self.senderKind = senderKind
        self.senderAppUserId = senderAppUserId
        self.senderDisplayName = senderDisplayName
        self.contentType = contentType
        self.bodyText = bodyText
        self.attachmentMeta = attachmentMeta
        self.extractedPhoneNormalized = extractedPhoneNormalized
        self.deliveryStatus = deliveryStatus
        self.deliveryErrorCode = deliveryErrorCode
        self.deliveryErrorMessage = deliveryErrorMessage
        self.createdAt = createdAt
    }
}

public struct CrmInboxThreadContact: Equatable, Hashable, Sendable {
    public let contactId: String
    public let fullName: String
    public let primaryPhone: String?
    public let phones: [CrmContactPhone]
    public let doNotContact: Bool
    public let desiredProjectId: String?
    public let workerId: String?
    public let workerCode: String?

    public init(
        contactId: String,
        fullName: String = "",
        primaryPhone: String? = nil,
        phones: [CrmContactPhone] = [],
        doNotContact: Bool = false,
        desiredProjectId: String? = nil,
        workerId: String? = nil,
        workerCode: String? = nil
    ) {
        self.contactId = contactId
        self.fullName = fullName
        self.primaryPhone = primaryPhone
        self.phones = phones
        self.doNotContact = doNotContact
        self.desiredProjectId = desiredProjectId
        self.workerId = workerId
        self.workerCode = workerCode
    }
}

public struct CrmInboxThreadCycle: Equatable, Hashable, Sendable {
    public let careCycleId: String
    public let contactId: String?
    public let queueState: CrmQueueState
    public let stage: CrmStage
    public let assignedAppUserId: String?
    public let assignedDisplayName: String?
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let version: Int
    public let tags: [CrmTagRef]

    public init(
        careCycleId: String,
        contactId: String? = nil,
        queueState: CrmQueueState = .queued,
        stage: CrmStage = .new,
        assignedAppUserId: String? = nil,
        assignedDisplayName: String? = nil,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        version: Int = 1,
        tags: [CrmTagRef] = []
    ) {
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.queueState = queueState
        self.stage = stage
        self.assignedAppUserId = assignedAppUserId
        self.assignedDisplayName = assignedDisplayName
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.version = version
        self.tags = tags
    }
}

public struct CrmInboxThreadDetail: Equatable, Sendable {
    public let conversation: CrmInboxConversationSummary?
    public let messages: [CrmInboxMessageItem]
    public let contact: CrmInboxThreadContact?
    public let linkedWorkerProfile: CrmLinkedWorkerProfile?
    public let cycle: CrmInboxThreadCycle?
    public let freeWindowOpen: Bool
    public let freeWindowExpiresAt: String?
    public let apiWindowOpen: Bool
    public let apiWindowExpiresAt: String?
    public let humanActive: Bool
    public let humanActiveUntil: String?
    public let slaBreached: Bool
    public let phoneMasked: Bool

    public var resolvedCareCycleId: String? {
        cycle?.careCycleId ?? conversation?.careCycleId
    }

    public var resolvedContactId: String? {
        contact?.contactId ?? cycle?.contactId ?? conversation?.contactId
    }

    public var resolvedDisplayTitle: String {
        if let name = contact?.fullName.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        if let conv = conversation {
            return conv.displayTitle
        }
        return "Ứng viên CRM"
    }

    public var resolvedPrimaryPhone: String? {
        if let p = contact?.primaryPhone?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            return p
        }
        if let p = contact?.phones.first(where: { $0.isPrimary })?.phoneNormalized.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            return p
        }
        if let p = contact?.phones.first?.phoneNormalized.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            return p
        }
        if let p = conversation?.primaryPhone?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            return p
        }
        return nil
    }

    /// Returns a clean normalized VN phone ONLY when `!phoneMasked` and the string contains zero `*` masking characters.
    public var dialableUnmaskedPrimaryPhone: String? {
        if let activeFirst = authorizedAttachedPhones.first {
            return activeFirst
        }
        guard let raw = resolvedPrimaryPhone,
              !HrpMaskedPhone.isMasked(raw, phoneMaskedFlag: phoneMasked) else {
            return nil
        }
        return CrmContract.normalizePhone(raw)
    }

    /// Strictly builds active attached contact phones (`contact.primaryPhone` + `contact.phones.filter(\.active)`, normalized & unmasked),
    /// excluding inactive contact phones and unattached `conversation.primaryPhone` so `SEC-03` ZNS Invite never sends an unauthorized phone.
    public var authorizedAttachedPhones: [String] {
        guard !phoneMasked, let contact else { return [] }
        let inactiveNormalized = Set(
            contact.phones
                .filter { !$0.active }
                .compactMap { CrmContract.normalizePhone($0.phoneNormalized) }
        )
        var ordered: [String] = []
        var seen: Set<String> = []

        if let rawPrimary = contact.primaryPhone?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawPrimary.isEmpty,
           !HrpMaskedPhone.isMasked(rawPrimary, phoneMaskedFlag: phoneMasked),
           let norm = CrmContract.normalizePhone(rawPrimary),
           !inactiveNormalized.contains(norm),
           seen.insert(norm).inserted {
            ordered.append(norm)
        }

        for item in contact.phones where item.active {
            let raw = item.phoneNormalized.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty,
                  !HrpMaskedPhone.isMasked(raw, phoneMaskedFlag: phoneMasked),
                  let norm = CrmContract.normalizePhone(raw),
                  seen.insert(norm).inserted else {
                continue
            }
            ordered.append(norm)
        }
        return ordered
    }

    public var preferredQuickReplyProjectId: String? {
        if let p = cycle?.targetProjectId?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            return p
        }
        if let p = contact?.desiredProjectId?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            return p
        }
        if let p = conversation?.targetProjectId?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            return p
        }
        return nil
    }

    /// Exact `SEC-03` invariant enforced by backend `crm-inbox-api.ts:661 & 921`:
    /// `!thread.phone_masked && thread.cycle?.queue_state == "ASSIGNED"`.
    public var isSec03Satisfied: Bool {
        !phoneMasked && cycle?.queueState == .assigned
    }

    /// True when a Manager opens an unassigned or masked conversation and must 1-tap `CLAIM` or `ASSIGN` before sending.
    public func requiresManagerClaimOrAssign(canManageCrm: Bool) -> Bool {
        canManageCrm && conversation != nil && (cycle == nil || cycle?.queueState != .assigned || phoneMasked)
    }

    /// True when the composer can send a free/CSKH message without triggering `403` (`SEC-03`) or `400 CRM_WINDOW_EXPIRED`.
    public func canSendComposerMessage(now: Date = Date()) -> Bool {
        guard conversation != nil, isSec03Satisfied else {
            return false
        }
        return CrmInboxContract.resolveInboxWindowStatus(thread: self, now: now).canSendMessage
    }

    /// ZNS Invite eligibility (`!phone_masked && cycle?.queue_state == "ASSIGNED" && !contact.do_not_contact && !authorizedAttachedPhones.isEmpty`).
    public var canSendZnsInvite: Bool {
        guard isSec03Satisfied,
              !(contact?.doNotContact ?? false),
              !authorizedAttachedPhones.isEmpty,
              let cycleId = resolvedCareCycleId, !cycleId.isEmpty,
              let contactId = resolvedContactId, !contactId.isEmpty else {
            return false
        }
        return true
    }

    /// True when window is expired (`recommendZnsInvite`), `isSec03Satisfied`, and `!doNotContact`,
    /// while `authorizedAttachedPhones.isEmpty` and `canAttachPhone` so the banner surfaces `"+ Gắn SĐT"` first.
    public func shouldOfferAttachPhoneBeforeZns(canManageCrm: Bool, now: Date = Date()) -> Bool {
        let status = CrmInboxContract.resolveInboxWindowStatus(thread: self, now: now)
        return status.recommendZnsInvite
            && isSec03Satisfied
            && !(contact?.doNotContact ?? false)
            && authorizedAttachedPhones.isEmpty
            && canAttachPhone(canManageCrm: canManageCrm)
    }

    /// True when 1-tap extracted-phone chip or manual attach-phone action is permitted.
    public func canAttachPhone(canManageCrm: Bool) -> Bool {
        guard let conv = conversation, !conv.hasPhone else {
            return false
        }
        return canManageCrm || isSec03Satisfied
    }

    public init(
        conversation: CrmInboxConversationSummary? = nil,
        messages: [CrmInboxMessageItem] = [],
        contact: CrmInboxThreadContact? = nil,
        linkedWorkerProfile: CrmLinkedWorkerProfile? = nil,
        cycle: CrmInboxThreadCycle? = nil,
        freeWindowOpen: Bool = false,
        freeWindowExpiresAt: String? = nil,
        apiWindowOpen: Bool = false,
        apiWindowExpiresAt: String? = nil,
        humanActive: Bool = false,
        humanActiveUntil: String? = nil,
        slaBreached: Bool = false,
        phoneMasked: Bool = false
    ) {
        self.conversation = conversation
        self.messages = messages
        self.contact = contact
        self.linkedWorkerProfile = linkedWorkerProfile
        self.cycle = cycle
        self.freeWindowOpen = freeWindowOpen
        self.freeWindowExpiresAt = freeWindowExpiresAt
        self.apiWindowOpen = apiWindowOpen
        self.apiWindowExpiresAt = apiWindowExpiresAt
        self.humanActive = humanActive
        self.humanActiveUntil = humanActiveUntil
        self.slaBreached = slaBreached
        self.phoneMasked = phoneMasked
    }
}

public struct CrmInboxQuickReply: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { snippetId }
    public let snippetId: String
    public let shortcut: String
    public let title: String
    public let body: String
    public let projectId: String?
    public let projectName: String?
    public let briefId: String?
    public let customerName: String?
    public let industrialParkName: String?
    public let provinceName: String?
    public let sortOrder: Int
    public let active: Bool

    public var displaySlashCommand: String {
        let clean = shortcut.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return clean.isEmpty ? "/" : "/\(clean)"
    }

    public init(
        snippetId: String,
        shortcut: String,
        title: String,
        body: String,
        projectId: String? = nil,
        projectName: String? = nil,
        briefId: String? = nil,
        customerName: String? = nil,
        industrialParkName: String? = nil,
        provinceName: String? = nil,
        sortOrder: Int = 100,
        active: Bool = true
    ) {
        self.snippetId = snippetId
        self.shortcut = shortcut.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        self.title = title
        self.body = body
        self.projectId = projectId
        self.projectName = projectName
        self.briefId = briefId
        self.customerName = customerName
        self.industrialParkName = industrialParkName
        self.provinceName = provinceName
        self.sortOrder = sortOrder
        self.active = active
    }
}

public struct CrmInboxSendMessageResult: Equatable, Sendable {
    public let message: CrmInboxMessageItem?
    public let conversationId: String
    public let replayed: Bool

    public init(message: CrmInboxMessageItem? = nil, conversationId: String = "", replayed: Bool = false) {
        self.message = message
        self.conversationId = conversationId
        self.replayed = replayed
    }
}

public struct CrmInboxAssignResult: Equatable, Hashable, Sendable {
    public let conversationId: String?
    public let careCycleId: String?
    public let assignedAppUserId: String?
    public let assignedDisplayName: String?
    public let queueState: CrmQueueState?
    public let claimed: Bool
    public let replayed: Bool

    public init(
        conversationId: String? = nil,
        careCycleId: String? = nil,
        assignedAppUserId: String? = nil,
        assignedDisplayName: String? = nil,
        queueState: CrmQueueState? = nil,
        claimed: Bool = true,
        replayed: Bool = false
    ) {
        self.conversationId = conversationId
        self.careCycleId = careCycleId
        self.assignedAppUserId = assignedAppUserId
        self.assignedDisplayName = assignedDisplayName
        self.queueState = queueState
        self.claimed = claimed
        self.replayed = replayed
    }
}

public struct CrmInboxAttachPhoneResult: Equatable, Hashable, Sendable {
    public let conversationId: String
    public let contactId: String?
    public let careCycleId: String?
    public let phoneNormalized: String
    public let reassignedToProtectedOwner: Bool
    public let protectedOwnerAppUserId: String?
    public let protectedOwnerDisplayName: String?
    public let replayed: Bool

    public init(
        conversationId: String,
        contactId: String? = nil,
        careCycleId: String? = nil,
        phoneNormalized: String = "",
        reassignedToProtectedOwner: Bool = false,
        protectedOwnerAppUserId: String? = nil,
        protectedOwnerDisplayName: String? = nil,
        replayed: Bool = false
    ) {
        self.conversationId = conversationId
        self.contactId = contactId
        self.careCycleId = careCycleId
        self.phoneNormalized = phoneNormalized
        self.reassignedToProtectedOwner = reassignedToProtectedOwner
        self.protectedOwnerAppUserId = protectedOwnerAppUserId
        self.protectedOwnerDisplayName = protectedOwnerDisplayName
        self.replayed = replayed
    }
}

public struct CrmInboxZnsInviteResult: Equatable, Hashable, Sendable {
    public let messageId: String?
    public let conversationId: String?
    public let careCycleId: String
    public let deliveryStatus: String?
    public let replayed: Bool

    public init(
        messageId: String? = nil,
        conversationId: String? = nil,
        careCycleId: String = "",
        deliveryStatus: String? = nil,
        replayed: Bool = false
    ) {
        self.messageId = messageId
        self.conversationId = conversationId
        self.careCycleId = careCycleId
        self.deliveryStatus = deliveryStatus
        self.replayed = replayed
    }
}

public struct CrmInboxMarkReadResult: Equatable, Hashable, Sendable {
    public let conversationId: String
    public let readThroughAt: String?
    public let unreadCount: Int?

    public init(
        conversationId: String,
        readThroughAt: String? = nil,
        unreadCount: Int? = nil
    ) {
        self.conversationId = conversationId
        self.readThroughAt = readThroughAt
        self.unreadCount = unreadCount
    }
}

// MARK: - 4. Deterministic Inbox Contract (`CrmInboxContract`)

public enum CrmInboxContract {
    public static let maxMutationBodyBytes = 32_768
    public static let maxMessageBodyLength = 4_000
    public static let maxSearchLength = 120

    private static let isoDateLock = NSLock()
    private static let isoFracFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoPlainFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let isoFracRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}:\d{2})(?:\.(\d{1,9}))?(Z|[+-]\d{2}(?::?\d{2})?)$"#,
        options: [.caseInsensitive]
    )

    public static func parseIsoEpoch(_ raw: String?) -> TimeInterval? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        if let regex = isoFracRegex {
            let ns = trimmed as NSString
            if let match = regex.firstMatch(in: trimmed, options: [], range: NSRange(location: 0, length: ns.length)) {
                let datePart = ns.substring(with: match.range(at: 1))
                let timePart = ns.substring(with: match.range(at: 2))
                var tzPart = ns.substring(with: match.range(at: 4)).uppercased()
                if tzPart != "Z" && tzPart.count == 3 {
                    tzPart += ":00"
                }
                let wholeIso = "\(datePart)T\(timePart)\(tzPart)"
                isoDateLock.lock()
                let baseDate = isoPlainFormatter.date(from: wholeIso)
                isoDateLock.unlock()
                if let baseDate {
                    var epoch = baseDate.timeIntervalSince1970
                    let fracRange = match.range(at: 3)
                    if fracRange.location != NSNotFound, fracRange.length > 0 {
                        let fracStr = ns.substring(with: fracRange)
                        if let fracVal = Double("0.\(fracStr)") {
                            epoch += fracVal
                        }
                    }
                    return epoch
                }
            }
        }
        isoDateLock.lock()
        defer { isoDateLock.unlock() }
        if let d = isoFracFormatter.date(from: trimmed) ?? isoPlainFormatter.date(from: trimmed) {
            return d.timeIntervalSince1970
        }
        return nil
    }

    public static func parseIsoDate(_ raw: String?) -> Date? {
        guard let epoch = parseIsoEpoch(raw) else { return nil }
        return Date(timeIntervalSince1970: epoch)
    }

    public static func formatIsoUtc(_ date: Date = Date()) -> String {
        isoDateLock.lock()
        defer { isoDateLock.unlock() }
        return isoFracFormatter.string(from: date)
    }

    /// Returns the original ISO-8601 string with the largest UTC epoch among valid server timestamps.
    public static func latestServerIsoTimestamp(from rawTimestamps: [String?]) -> String? {
        var bestEpoch: TimeInterval?
        var bestRaw: String?
        for candidate in rawTimestamps {
            guard let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !trimmed.isEmpty,
                  let epoch = parseIsoEpoch(trimmed) else {
                continue
            }
            if let cur = bestEpoch {
                if epoch > cur {
                    bestEpoch = epoch
                    bestRaw = trimmed
                }
            } else {
                bestEpoch = epoch
                bestRaw = trimmed
            }
        }
        return bestRaw
    }

    public static func latestServerIsoTimestamp(for thread: CrmInboxThreadDetail) -> String? {
        var candidates: [String?] = []
        if let conv = thread.conversation {
            candidates.append(conv.lastMessageAt)
            candidates.append(conv.lastInboundAt)
            candidates.append(conv.lastOutboundAt)
        }
        for msg in thread.messages {
            candidates.append(msg.createdAt)
        }
        return latestServerIsoTimestamp(from: candidates)
    }

    public static func buildMarkReadPayload(readThroughAt: String) -> Result<[String: Any], CrmValidationFailure> {
        let trimmed = readThroughAt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, parseIsoEpoch(trimmed) != nil else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mốc thời gian đã đọc không hợp lệ."))
        }
        return .success(["read_through_at": trimmed])
    }

    /// Generates an Inbox `Idempotency-Key` header value with canonical `crm_<uuid>` prefix.
    public static func newIdempotencyKey() -> String {
        "crm_\(UUID().uuidString.lowercased())"
    }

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

    // MARK: Role Bucket Tabs (`getInboxTabsForRole`)

    /// Strict RBAC bucket tabs:
    /// - `canManageCrm == true` (`CRM_MANAGER` / `CRM_ADMIN`): 4 tabs (`NEEDS_ASSIGNMENT`, `BOT_ACTIVE`, `HUMAN_ACTIVE`, `CAPTURED_OR_CONVERTED`).
    /// - `canManageCrm == false` (`CRM_AGENT`): STRICTLY 1 tab (`MY_ASSIGNED` -> `"Hội thoại của tôi"`).
    public static func getInboxTabsForRole(canManageCrm: Bool) -> [CrmInboxTabSpec] {
        if canManageCrm {
            return [
                CrmInboxTabSpec(bucket: .needsAssignment, labelVi: CrmInboxLabels.tabNeedsAssignment),
                CrmInboxTabSpec(bucket: .botActive, labelVi: CrmInboxLabels.tabBotActive),
                CrmInboxTabSpec(bucket: .humanActive, labelVi: CrmInboxLabels.tabHumanActive),
                CrmInboxTabSpec(bucket: .capturedOrConverted, labelVi: CrmInboxLabels.tabCapturedOrConverted)
            ]
        }
        return [
            CrmInboxTabSpec(bucket: .myAssigned, labelVi: CrmInboxLabels.tabMyAssigned)
        ]
    }

    // MARK: 5 Messaging Window Status Banners (`resolveInboxWindowStatus`)

    public static func resolveInboxWindowStatus(
        thread: CrmInboxThreadDetail,
        now: Date = Date()
    ) -> CrmInboxWindowStatus {
        // 1. No conversation linked yet
        guard let conv = thread.conversation else {
            return CrmInboxWindowStatus(
                kind: .noConversation,
                title: CrmInboxLabels.windowNoConversationTitle,
                compactTitle: "Chưa có hội thoại OA / Fanpage",
                secondaryText: nil,
                canSendMessage: false,
                recommendZnsInvite: true,
                tone: .neutral
            )
        }

        // 2. Both free window & 7-day CSKH API window expired
        if !thread.freeWindowOpen && !thread.apiWindowOpen {
            return CrmInboxWindowStatus(
                kind: .windowExpired,
                title: CrmInboxLabels.windowExpiredTitle,
                compactTitle: "Hết phiên chat tự do",
                secondaryText: nil,
                canSendMessage: false,
                recommendZnsInvite: true,
                tone: .warning
            )
        }

        let freeExpiresRaw = thread.freeWindowExpiresAt ?? conv.freeWindowExpiresAt
        let apiExpiresRaw = thread.apiWindowExpiresAt ?? conv.apiWindowExpiresAt
        let freeBannerTitle = formatFreeWindowBannerTitle(expiresAtRaw: freeExpiresRaw, now: now)
        let freeCompactTitle = formatFreeWindowCompactTitle(expiresAtRaw: freeExpiresRaw, now: now)
        let apiBannerTitle = formatApiWindowBannerTitle(expiresAtRaw: apiExpiresRaw, now: now)
        let apiCompactTitle = formatApiWindowCompactTitle(expiresAtRaw: apiExpiresRaw, now: now)

        // 3. Human takeover active (Bot paused)
        if thread.humanActive {
            let (title, compact): (String, String) = {
                if let untilDate = parseIsoDate(thread.humanActiveUntil ?? conv.humanActiveUntil) {
                    let diff = untilDate.timeIntervalSince(now)
                    if diff > 0 {
                        let mins = max(1, Int(ceil(diff / 60.0)))
                        return (
                            "Đang nhường nhân viên tư vấn (Bot tạm dừng · còn \(mins)p)",
                            "Nhường TVV · còn \(mins)p"
                        )
                    }
                }
                return (
                    "Đang nhường nhân viên tư vấn (Bot tạm dừng)",
                    "Nhường TVV · Bot tạm dừng"
                )
            }()
            let secondary = thread.freeWindowOpen ? freeBannerTitle : apiBannerTitle
            return CrmInboxWindowStatus(
                kind: .humanActive,
                title: title,
                compactTitle: compact,
                secondaryText: secondary,
                canSendMessage: true,
                recommendZnsInvite: false,
                tone: .info
            )
        }

        // 4. Free 24h / 48h messaging window open
        if thread.freeWindowOpen {
            return CrmInboxWindowStatus(
                kind: .freeWindowOpen,
                title: freeBannerTitle,
                compactTitle: freeCompactTitle,
                secondaryText: nil,
                canSendMessage: true,
                recommendZnsInvite: false,
                tone: .success
            )
        }

        // 5. 7-day CSKH API window open (free window expired)
        return CrmInboxWindowStatus(
            kind: .apiWindowOpen,
            title: apiBannerTitle,
            compactTitle: apiCompactTitle,
            secondaryText: CrmInboxLabels.windowApiSecondaryText,
            canSendMessage: true,
            recommendZnsInvite: false,
            tone: .info
        )
    }

    private static func formatFreeWindowCompactTitle(
        expiresAtRaw: String?,
        now: Date
    ) -> String {
        guard let until = parseIsoDate(expiresAtRaw) else {
            return "Miễn phí"
        }
        let diff = until.timeIntervalSince(now)
        if diff <= 0 {
            return "Miễn phí · sắp hết"
        }
        if diff >= 3600 {
            let hours = max(1, Int(diff / 3600.0))
            return "Miễn phí · còn \(hours)g"
        }
        let mins = max(1, Int(ceil(diff / 60.0)))
        return "Miễn phí · còn \(mins)p"
    }

    private static func formatApiWindowCompactTitle(
        expiresAtRaw: String?,
        now: Date
    ) -> String {
        guard let until = parseIsoDate(expiresAtRaw) else {
            return "CSKH 7 ngày"
        }
        if until.timeIntervalSince(now) <= 0 {
            return "Trong CSKH 7 ngày"
        }
        if let remaining = formatApiWindowRemaining(expiresAtRaw: expiresAtRaw, now: now) {
            return "CSKH 7 ngày · còn \(remaining)"
        }
        return "CSKH 7 ngày"
    }

    private static func formatFreeWindowRemaining(
        expiresAtRaw: String?,
        now: Date
    ) -> String? {
        guard let until = parseIsoDate(expiresAtRaw) else {
            return nil
        }
        let diff = until.timeIntervalSince(now)
        guard diff > 0 else {
            return nil
        }
        if diff >= 3600 {
            let hours = max(1, Int(diff / 3600.0))
            return "\(hours) giờ"
        }
        let mins = max(1, Int(ceil(diff / 60.0)))
        return "\(mins) phút"
    }

    private static func formatFreeWindowBannerTitle(
        expiresAtRaw: String?,
        now: Date
    ) -> String {
        guard let until = parseIsoDate(expiresAtRaw) else {
            return "Phiên chat miễn phí"
        }
        if until.timeIntervalSince(now) <= 0 {
            return "Phiên chat miễn phí · sắp hết"
        }
        if let remaining = formatFreeWindowRemaining(expiresAtRaw: expiresAtRaw, now: now) {
            return "Phiên chat miễn phí · còn \(remaining)"
        }
        return "Phiên chat miễn phí"
    }

    private static func formatApiWindowRemaining(
        expiresAtRaw: String?,
        now: Date
    ) -> String? {
        guard let until = parseIsoDate(expiresAtRaw) else {
            return nil
        }
        let diff = until.timeIntervalSince(now)
        guard diff > 0 else {
            return nil
        }
        let days = max(1, Int(ceil(diff / 86_400.0)))
        return "\(days) ngày"
    }

    private static func formatApiWindowBannerTitle(
        expiresAtRaw: String?,
        now: Date
    ) -> String {
        guard let until = parseIsoDate(expiresAtRaw) else {
            return "Cửa sổ CSKH 7 ngày"
        }
        if until.timeIntervalSince(now) <= 0 {
            return "Trong cửa sổ CSKH 7 ngày"
        }
        if let remaining = formatApiWindowRemaining(expiresAtRaw: expiresAtRaw, now: now) {
            return "Cửa sổ CSKH 7 ngày · còn \(remaining)"
        }
        return "Cửa sổ CSKH 7 ngày"
    }

    // MARK: `/` Quick-Reply Command Detection, Prioritization & Replacement

    /// Detects a trailing `/command` token at the end of `draftText` (only when `/` is at start of text or preceded by whitespace,
    /// avoiding false positives on URLs like `https://hrpartner.vn/jobs`).
    public static func extractTrailingSlashQuery(from draftText: String) -> String? {
        guard !draftText.isEmpty else { return nil }
        guard let slashRange = draftText.range(of: "/", options: .backwards) else {
            return nil
        }
        let slashIdx = slashRange.lowerBound
        if slashIdx != draftText.startIndex {
            let prevChar = draftText[draftText.index(before: slashIdx)]
            guard prevChar.isWhitespace else {
                return nil
            }
        }
        let afterSlash = draftText[slashRange.upperBound...]
        if afterSlash.contains(where: { $0.isWhitespace }) {
            return nil
        }
        return String(afterSlash)
    }

    /// Filters active quick replies by optional `slashQuery` (matching command, title, body, project, customer, industrial park & province)
    /// and sorts `preferredProjectId` to the top WITHOUT dropping other projects' snippets so cross-project consulting works.
    public static func filterAndPrioritizeQuickReplies(
        snippets: [CrmInboxQuickReply],
        preferredProjectId: String?,
        slashQuery: String?
    ) -> [CrmInboxQuickReply] {
        let cleanPref = preferredProjectId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasPref = (cleanPref?.isEmpty == false)
        let normalizedQuery = foldSearchToken(slashQuery ?? "")

        let eligible = snippets.filter { item in
            guard item.active else { return false }
            guard !normalizedQuery.isEmpty else { return true }
            let searchableFields = [
                item.shortcut,
                item.title,
                item.body,
                item.projectName ?? "",
                item.customerName ?? "",
                item.industrialParkName ?? "",
                item.provinceName ?? ""
            ]
            return searchableFields.contains { foldSearchToken($0).contains(normalizedQuery) }
        }

        func projectRank(_ item: CrmInboxQuickReply) -> Int {
            let proj = item.projectId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if hasPref && !proj.isEmpty && proj.caseInsensitiveCompare(cleanPref!) == .orderedSame {
                return 0
            }
            if proj.isEmpty {
                return 1
            }
            return 2
        }

        return eligible.sorted { lhs, rhs in
            let lRank = projectRank(lhs)
            let rRank = projectRank(rhs)
            if lRank != rRank {
                return lRank < rRank
            }
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            let lProj = lhs.projectName ?? ""
            let rProj = rhs.projectName ?? ""
            if lProj != rProj {
                return lProj.localizedCaseInsensitiveCompare(rProj) == .orderedAscending
            }
            return lhs.shortcut.localizedCaseInsensitiveCompare(rhs.shortcut) == .orderedAscending
        }
    }

    /// Replaces the trailing `/command` in `draftText` with `snippetBody` (or appends cleanly when triggered via button).
    public static func applyQuickReply(to draftText: String, snippetBody: String) -> String {
        let cleanSnippet = snippetBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSnippet.isEmpty else { return draftText }

        if let slashRange = draftText.range(of: "/", options: .backwards) {
            let slashIdx = slashRange.lowerBound
            let validBoundary = (slashIdx == draftText.startIndex)
                || draftText[draftText.index(before: slashIdx)].isWhitespace
            let afterSlash = draftText[slashRange.upperBound...]
            if validBoundary && !afterSlash.contains(where: { $0.isWhitespace }) {
                let prefix = String(draftText[..<slashIdx])
                return prefix + cleanSnippet
            }
        }

        let trimmedDraft = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedDraft.isEmpty {
            return cleanSnippet
        }
        return "\(trimmedDraft) \(cleanSnippet)"
    }

    private static func foldSearchToken(_ raw: String) -> String {
        raw.trimmingCharacters(in: CharacterSet(charactersIn: "/ \t\n\r"))
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
            .lowercased()
    }

    // MARK: Strict Query & Payload Builders

    /// Strips single-line control characters (`< 0x20` and `0x7F`), collapses spaces, and truncates to `<= 120` chars.
    public static func sanitizeSearchQuery(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var scalars: [UnicodeScalar] = []
        scalars.reserveCapacity(raw.unicodeScalars.count)
        for s in raw.unicodeScalars {
            if s.value < 0x20 || s.value == 0x7F {
                scalars.append(" ")
            } else {
                scalars.append(s)
            }
        }
        let collapsed = String(String.UnicodeScalarView(scalars))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !collapsed.isEmpty else { return nil }
        return String(collapsed.prefix(maxSearchLength))
    }

    /// Strips disallowed multiline control characters (preserving `\t`, `\n`, `\r`) and trims outer whitespace.
    public static func sanitizeMessageBody(_ raw: String) -> String {
        let cleanedScalars = raw.unicodeScalars.filter { scalar in
            let v = scalar.value
            if v == 0x09 || v == 0x0A || v == 0x0D { return true }
            return v >= 0x20 && v != 0x7F
        }
        return String(String.UnicodeScalarView(cleanedScalars))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Strictly emits ONLY allowed query keys (`bucket`, `channel_kind`, `assigned_app_user_id`, `only_sla_breached`, `search`, `page`, `page_size`)
    /// with zero duplicate keys and strict RBAC enforcement (`!canManageCrm` -> `bucket=MY_ASSIGNED`, omits `assigned_app_user_id`).
    public static func buildConversationsQueryItems(
        _ query: CrmInboxConversationsQuery,
        canManageCrm: Bool
    ) -> [URLQueryItem] {
        let effectiveBucket: CrmInboxBucket = canManageCrm ? query.bucket : .myAssigned
        let safePage = min(max(query.page, 1), 10_000)
        let safePageSize = min(max(query.pageSize, 1), 100)

        var items: [URLQueryItem] = [
            URLQueryItem(name: "bucket", value: effectiveBucket.rawValue)
        ]
        if let channel = query.channelKind {
            items.append(URLQueryItem(name: "channel_kind", value: channel.rawValue))
        }
        if canManageCrm, let cleanAssignee = CrmContract.normalizeUuid(query.assignedAppUserId) {
            items.append(URLQueryItem(name: "assigned_app_user_id", value: cleanAssignee))
        }
        if query.onlySlaBreached {
            items.append(URLQueryItem(name: "only_sla_breached", value: "true"))
        }
        if let cleanSearch = sanitizeSearchQuery(query.search) {
            items.append(URLQueryItem(name: "search", value: cleanSearch))
        }
        items.append(URLQueryItem(name: "page", value: String(safePage)))
        items.append(URLQueryItem(name: "page_size", value: String(safePageSize)))
        return items
    }

    public static func buildConversationDetailQueryItems(limit: Int = 60) -> [URLQueryItem] {
        let safeLimit = min(max(limit, 1), 100)
        return [URLQueryItem(name: "limit", value: String(safeLimit))]
    }

    public static func buildEmbeddedThreadQueryItems(careCycleId: String, limit: Int = 15) -> [URLQueryItem]? {
        buildThreadLookupQueryItems(careCycleId: careCycleId, contactId: nil, limit: limit)
    }

    public static func buildThreadLookupQueryItems(
        careCycleId: String? = nil,
        contactId: String? = nil,
        limit: Int = 15
    ) -> [URLQueryItem]? {
        let safeLimit = min(max(limit, 1), 100)
        if let cleanCycleId = CrmContract.normalizeUuid(careCycleId) {
            return [
                URLQueryItem(name: "care_cycle_id", value: cleanCycleId),
                URLQueryItem(name: "limit", value: String(safeLimit))
            ]
        }
        if let cleanContactId = CrmContract.normalizeUuid(contactId) {
            return [
                URLQueryItem(name: "contact_id", value: cleanContactId),
                URLQueryItem(name: "limit", value: String(safeLimit))
            ]
        }
        return nil
    }

    public static func validateJsonPayloadSize(_ body: [String: Any]) -> CrmValidationFailure? {
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: []) else {
            return CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Dữ liệu gửi lên không hợp lệ.")
        }
        if data.count > maxMutationBodyBytes {
            return CrmValidationFailure(
                code: "PAYLOAD_TOO_LARGE",
                message: BackendHttpClient.codeMessagesVi["PAYLOAD_TOO_LARGE"] ?? "Dữ liệu gửi lên vượt quá dung lượng cho phép."
            )
        }
        return nil
    }

    /// Strict body for `POST /api/crm/inbox/conversations/{id}/messages` (`{"body_text": trimmed, "content_type": "TEXT"}`, NO `idempotency_key`).
    public static func buildSendMessagePayload(bodyText: String) -> Result<[String: Any], CrmValidationFailure> {
        let trimmed = sanitizeMessageBody(bodyText)
        guard !trimmed.isEmpty else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Vui lòng nhập nội dung tin nhắn."))
        }
        guard trimmed.count <= maxMessageBodyLength else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Tin nhắn không được vượt quá 4.000 ký tự."))
        }
        let body: [String: Any] = [
            "body_text": trimmed,
            "content_type": "TEXT"
        ]
        if let sizeErr = validateJsonPayloadSize(body) {
            return .failure(sizeErr)
        }
        return .success(body)
    }

    /// Strict body for `POST /api/crm/inbox/conversations/{id}/assign` & `/next/assign` (NO `idempotency_key`).
    public static func buildAssignPayload(
        action: CrmInboxAssignAction,
        targetAppUserId: String? = nil
    ) -> Result<[String: Any], CrmValidationFailure> {
        switch action {
        case .claim:
            return .success(["action": "CLAIM"])
        case .assign, .reassign:
            guard let cleanTarget = CrmContract.normalizeUuid(targetAppUserId) else {
                return .failure(CrmValidationFailure(
                    code: "CRM_TARGET_USER_INVALID",
                    message: "Vui lòng chọn nhân sự phụ trách hợp lệ."
                ))
            }
            let body: [String: Any] = [
                "action": action.rawValue,
                "target_app_user_id": cleanTarget
            ]
            if let sizeErr = validateJsonPayloadSize(body) {
                return .failure(sizeErr)
            }
            return .success(body)
        }
    }

    /// Strict body for `POST /api/crm/inbox/conversations/{id}/attach-phone` (NO `idempotency_key`).
    public static func buildAttachPhonePayload(
        phone: String,
        isSharedPhone: Bool = false
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard !phone.contains("*"), let cleanPhone = CrmContract.normalizePhone(phone) else {
            return .failure(CrmValidationFailure(
                code: "CRM_VALIDATION_ERROR",
                message: "Số điện thoại chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0)."
            ))
        }
        let body: [String: Any] = [
            "phone": cleanPhone,
            "is_shared_phone": isSharedPhone
        ]
        if let sizeErr = validateJsonPayloadSize(body) {
            return .failure(sizeErr)
        }
        return .success(body)
    }

    /// Strict body for `POST /api/crm/inbox/zns-invite` (NO `idempotency_key`).
    public static func buildZnsInvitePayload(
        careCycleId: String,
        contactId: String,
        channelAccountId: String?,
        phone: String
    ) -> Result<[String: Any], CrmValidationFailure> {
        guard let cleanCycleId = CrmContract.normalizeUuid(careCycleId) else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã hồ sơ chăm sóc không hợp lệ."))
        }
        guard let cleanContactId = CrmContract.normalizeUuid(contactId) else {
            return .failure(CrmValidationFailure(code: "CRM_VALIDATION_ERROR", message: "Mã liên hệ ứng viên không hợp lệ."))
        }
        guard !phone.contains("*"), let cleanPhone = CrmContract.normalizePhone(phone) else {
            return .failure(CrmValidationFailure(
                code: "ZNS_PHONE_NOT_AVAILABLE",
                message: BackendHttpClient.codeMessagesVi["ZNS_PHONE_NOT_AVAILABLE"] ?? "Hồ sơ chưa có số điện thoại hợp lệ để gửi lời mời ZNS."
            ))
        }
        var body: [String: Any] = [
            "care_cycle_id": cleanCycleId,
            "contact_id": cleanContactId,
            "phone": cleanPhone
        ]
        if let rawChannel = channelAccountId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawChannel.isEmpty {
            guard let cleanChannelId = CrmContract.normalizeUuid(rawChannel) else {
                return .failure(CrmValidationFailure(
                    code: "CHANNEL_ACCOUNT_NOT_FOUND",
                    message: BackendHttpClient.codeMessagesVi["CHANNEL_ACCOUNT_NOT_FOUND"] ?? "Không tìm thấy kênh kết nối Zalo OA / Fanpage."
                ))
            }
            body["channel_account_id"] = cleanChannelId
        }
        if let sizeErr = validateJsonPayloadSize(body) {
            return .failure(sizeErr)
        }
        return .success(body)
    }

    // MARK: Tolerant Response Parsers

    private static func unwrapData(_ root: [String: Any]) -> [String: Any] {
        (root["data"] as? [String: Any]) ?? root
    }

    public static func parseBucketCounts(_ dict: [String: Any]?) -> CrmInboxBucketCounts {
        guard let dict else { return .zero }
        return CrmInboxBucketCounts(
            all: dict.optInt("all"),
            needsAssignment: dict.optInt("needs_assignment"),
            botActive: dict.optInt("bot_active"),
            humanActive: dict.optInt("human_active"),
            capturedOrConverted: dict.optInt("captured_or_converted"),
            myAssigned: dict.optInt("my_assigned"),
            claimableQueue: dict.optInt("claimable_queue"),
            slaBreached: dict.optInt("sla_breached")
        )
    }

    public static func parseConversationSummary(_ dict: [String: Any]?) -> CrmInboxConversationSummary? {
        guard let dict else { return nil }
        let convId = dict.optString("conversation_id", "id")
        guard !convId.isEmpty else { return nil }

        let primaryPhone = dict.optNullableString("primary_phone", "phone_normalized", "phone")
        let phoneMasked = dict.optBool("phone_masked", defaultValue: primaryPhone?.contains("*") == true)
        let defaultHasPhone = (primaryPhone?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
        let hasPhone = dict.optBool("has_phone", defaultValue: defaultHasPhone)
        let tags = dict.optObjectArray("tags").compactMap { CrmContract.parseTagRef($0) }

        let handoverMode = dict.optNullableString("effective_handover_mode", "handover_mode", "bot_state", "automation_mode")?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let hasExplicitHuman = dict["human_active"] != nil && !(dict["human_active"] is NSNull)
        let hasExplicitBot = dict["bot_active"] != nil && !(dict["bot_active"] is NSNull)
        let resolvedHumanActive = hasExplicitHuman
            ? dict.optBool("human_active")
            : (handoverMode == "HUMAN_TALKING" || handoverMode == "HUMAN_ACTIVE" || handoverMode == "HUMAN")
        let resolvedBotActive = hasExplicitBot
            ? dict.optBool("bot_active")
            : (!resolvedHumanActive && (handoverMode == "BOT_ACTIVE" || handoverMode == "BOT_TALKING" || handoverMode == "BOT"))

        return CrmInboxConversationSummary(
            conversationId: convId,
            channelAccountId: dict.optString("channel_account_id"),
            channelAccountName: dict.optNullableString("channel_account_name", "channel_display_name", "account_name"),
            channelKind: CrmInboxChannelKind.fromRaw(dict.optNullableString("channel_kind")) ?? .zaloOa,
            externalThreadId: dict.optNullableString("external_thread_id", "external_user_id"),
            externalDisplayName: dict.optNullableString("external_display_name", "customer_display_name"),
            externalAvatarUrl: dict.optNullableString("external_avatar_url", "avatar_url"),
            contactId: dict.optNullableString("contact_id"),
            contactFullName: dict.optNullableString("contact_full_name", "full_name"),
            primaryPhone: primaryPhone,
            phoneMasked: phoneMasked,
            hasPhone: hasPhone,
            careCycleId: dict.optNullableString("care_cycle_id"),
            queueState: CrmQueueState.fromRaw(dict.optNullableString("queue_state", "cycle_queue_state")),
            stage: CrmStage.fromRaw(dict.optNullableString("stage", "cycle_stage")),
            assignedAppUserId: dict.optNullableString("assigned_app_user_id"),
            assignedDisplayName: dict.optNullableString("assigned_display_name"),
            targetProjectId: dict.optNullableString("target_project_id"),
            targetProjectName: dict.optNullableString("target_project_name"),
            botActive: resolvedBotActive,
            humanActive: resolvedHumanActive,
            humanActiveUntil: dict.optNullableString("human_active_until", "bot_paused_until"),
            freeWindowOpen: dict.optBool("free_window_open"),
            freeWindowExpiresAt: dict.optNullableString("window_free_until", "free_window_expires_at", "free_reply_window_expires_at"),
            apiWindowOpen: dict.optBool("api_window_open", "cs_window_open"),
            apiWindowExpiresAt: dict.optNullableString("window_api_until", "api_window_expires_at", "cs_window_expires_at", "seven_day_window_expires_at"),
            lastInboundAt: dict.optNullableString("last_inbound_at", "last_customer_message_at"),
            lastOutboundAt: dict.optNullableString("last_outbound_at"),
            lastMessageAt: dict.optNullableString("last_message_at"),
            lastMessagePreview: dict.optNullableString("last_message_preview", "last_message_text"),
            lastMessageSenderKind: dict.optNullableString("last_message_sender_kind"),
            waitingAgentReplySince: dict.optNullableString("waiting_agent_reply_since"),
            slaBreached: dict.optBool("sla_breached"),
            unreadCount: dict.optInt("unread_count", "unread_inbound_count"),
            needsHumanHandoff: dict.optBool("needs_human_handoff", "escalation_requested"),
            tags: tags,
            version: dict.optInt("version", defaultValue: 1)
        )
    }

    public static func parseConversationsPage(_ root: [String: Any]) -> CrmInboxConversationsPage {
        let data = unwrapData(root)
        let items = data.optObjectArray("items", "conversations").compactMap { parseConversationSummary($0) }

        let pagSource = (data["pagination"] as? [String: Any]) ?? data
        let page = max(1, pagSource.optInt("page", defaultValue: 1))
        let pageSize = max(1, pagSource.optInt("page_size", defaultValue: 20))
        let totalCount = max(0, pagSource.optInt("total_count", "total", defaultValue: items.count))
        let defaultPages = totalCount > 0 ? max(1, (totalCount + pageSize - 1) / pageSize) : 0
        let totalPages = max(0, pagSource.optInt("total_pages", defaultValue: defaultPages))

        let countsDict = (data["bucket_counts"] as? [String: Any])
            ?? (data["counts"] as? [String: Any])
        return CrmInboxConversationsPage(
            items: items,
            pagination: CrmPagination(
                page: page,
                pageSize: pageSize,
                totalCount: totalCount,
                totalPages: totalPages
            ),
            bucketCounts: parseBucketCounts(countsDict)
        )
    }

    public static func parseMessageItem(
        _ dict: [String: Any],
        fallbackConversationId: String = "",
        fallbackBodyText: String? = nil,
        defaultOutboundWhenSenderMissing: Bool = false
    ) -> CrmInboxMessageItem? {
        let msgId = dict.optString("message_id", "id")
        guard !msgId.isEmpty else { return nil }

        var parsedMeta: [String: CrmJsonValue]?
        if let metaDict = dict["attachment_meta"] as? [String: Any] {
            var map: [String: CrmJsonValue] = [:]
            for (k, v) in metaDict {
                map[k] = CrmJsonValue.fromAny(v)
            }
            if !map.isEmpty { parsedMeta = map }
        } else if let metaArr = dict["attachment_meta"] as? [Any], !metaArr.isEmpty {
            parsedMeta = ["items": CrmJsonValue.fromAny(metaArr)]
        } else if let attachmentsArr = dict["attachments"] as? [Any], !attachmentsArr.isEmpty {
            parsedMeta = ["items": CrmJsonValue.fromAny(attachmentsArr)]
        }

        let resolvedSenderKind: CrmInboxSenderKind = {
            let rawSender = dict.optNullableString("sender_kind")
            if rawSender == nil && dict.optNullableString("direction") == nil && defaultOutboundWhenSenderMissing {
                return .outboundAgent
            }
            return CrmInboxSenderKind.fromRaw(rawSender, fallbackDirection: dict.optNullableString("direction"))
        }()

        let parsedBody = dict.optNullableString("body_text", "text", "content")
        let effectiveBody = (parsedBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? parsedBody
            : fallbackBodyText

        return CrmInboxMessageItem(
            messageId: msgId,
            conversationId: dict.optString("conversation_id", defaultValue: fallbackConversationId),
            senderKind: resolvedSenderKind,
            senderAppUserId: dict.optNullableString("sender_app_user_id"),
            senderDisplayName: dict.optNullableString("sender_display_name"),
            contentType: dict.optString("content_type", defaultValue: "TEXT"),
            bodyText: effectiveBody,
            attachmentMeta: parsedMeta,
            extractedPhoneNormalized: dict.optNullableString("extracted_phone_normalized", "extracted_phone"),
            deliveryStatus: dict.optNullableString("delivery_status", "status"),
            deliveryErrorCode: dict.optNullableString("delivery_error_code", "error_code"),
            deliveryErrorMessage: dict.optNullableString("delivery_error_message", "error_message"),
            createdAt: dict.optString("created_at", "sent_at")
        )
    }

    public static func parseThreadContact(_ dict: [String: Any]?) -> CrmInboxThreadContact? {
        guard let dict else { return nil }
        let contactId = dict.optString("contact_id", "id")
        guard !contactId.isEmpty else { return nil }

        var phoneItems: [CrmContactPhone] = []
        if let objPhones = dict["phones"] as? [[String: Any]] {
            for (idx, pObj) in objPhones.enumerated() {
                let norm = pObj.optString("phone_normalized", "phone")
                guard !norm.isEmpty else { continue }
                let pid = pObj.optString("contact_phone_id", "phone_id", "id", defaultValue: "\(contactId)_p\(idx)")
                phoneItems.append(CrmContactPhone(
                    contactPhoneId: pid,
                    phoneNormalized: norm,
                    isPrimary: pObj.optBool("is_primary", defaultValue: idx == 0),
                    isSharedPhone: pObj.optBool("is_shared_phone", defaultValue: false),
                    active: pObj.optBool("active", defaultValue: true)
                ))
            }
        } else {
            let strPhones = dict.optStringArray("phones")
            for (idx, rawPhone) in strPhones.enumerated() {
                let trimmed = rawPhone.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                phoneItems.append(CrmContactPhone(
                    contactPhoneId: "\(contactId)_p\(idx)",
                    phoneNormalized: trimmed,
                    isPrimary: idx == 0
                ))
            }
        }

        let primaryPhone = dict.optNullableString("primary_phone", "phone_normalized")
            ?? phoneItems.first(where: { $0.isPrimary })?.phoneNormalized
            ?? phoneItems.first?.phoneNormalized

        return CrmInboxThreadContact(
            contactId: contactId,
            fullName: dict.optString("full_name", "display_name"),
            primaryPhone: primaryPhone,
            phones: phoneItems,
            doNotContact: dict.optBool("do_not_contact"),
            desiredProjectId: dict.optNullableString("desired_project_id"),
            workerId: dict.optNullableString("worker_id"),
            workerCode: dict.optNullableString("worker_code")
        )
    }

    public static func parseThreadCycle(_ dict: [String: Any]?) -> CrmInboxThreadCycle? {
        guard let dict else { return nil }
        let cycleId = dict.optString("care_cycle_id", "id")
        guard !cycleId.isEmpty else { return nil }
        let tags = dict.optObjectArray("tags").compactMap { CrmContract.parseTagRef($0) }
        return CrmInboxThreadCycle(
            careCycleId: cycleId,
            contactId: dict.optNullableString("contact_id"),
            queueState: CrmQueueState.fromRaw(dict.optNullableString("queue_state")) ?? .queued,
            stage: CrmStage.fromRaw(dict.optNullableString("stage")) ?? .new,
            assignedAppUserId: dict.optNullableString("assigned_app_user_id"),
            assignedDisplayName: dict.optNullableString("assigned_display_name"),
            targetProjectId: dict.optNullableString("target_project_id"),
            targetProjectName: dict.optNullableString("target_project_name"),
            version: dict.optInt("version", defaultValue: 1),
            tags: tags
        )
    }

    public static func parseThreadDetail(_ root: [String: Any]) -> CrmInboxThreadDetail {
        let data = unwrapData(root)
        let convDict: [String: Any]? = {
            if let nested = data["conversation"] as? [String: Any] {
                return nested
            }
            if data["conversation"] == nil, data.optNullableString("conversation_id") != nil {
                return data
            }
            return nil
        }()
        let baseConversation = parseConversationSummary(convDict)
        let fallbackConvId = baseConversation?.conversationId ?? ""

        let messages = data.optObjectArray("messages", "items").compactMap {
            parseMessageItem($0, fallbackConversationId: fallbackConvId)
        }
        let contact = parseThreadContact(data["contact"] as? [String: Any])
        let linkedWorker = CrmContract.parseLinkedWorkerProfile(data["linked_worker_profile"] as? [String: Any])
        let cycle = parseThreadCycle((data["cycle"] as? [String: Any]) ?? (data["care_cycle"] as? [String: Any]))
        let windowDict = data["window"] as? [String: Any]

        let windowHandoverMode = windowDict?
            .optNullableString("effective_handover_mode", "handover_mode")?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let windowDefaultFree = windowDict?.optBool("free_window_open", defaultValue: baseConversation?.freeWindowOpen ?? false)
            ?? (baseConversation?.freeWindowOpen ?? false)
        let freeWindowOpen = data.optBool("free_window_open", defaultValue: windowDefaultFree)
        let freeWindowExpiresAt = data.optNullableString("window_free_until", "free_window_expires_at", "free_reply_window_expires_at")
            ?? windowDict?.optNullableString("window_free_until", "free_window_expires_at", "free_reply_window_expires_at")
            ?? baseConversation?.freeWindowExpiresAt

        let windowDefaultApi = windowDict?.optBool("api_window_open", "cs_window_open", defaultValue: baseConversation?.apiWindowOpen ?? false)
            ?? (baseConversation?.apiWindowOpen ?? false)
        let apiWindowOpen = data.optBool("api_window_open", "cs_window_open", defaultValue: windowDefaultApi)
        let apiWindowExpiresAt = data.optNullableString("window_api_until", "api_window_expires_at", "cs_window_expires_at", "seven_day_window_expires_at")
            ?? windowDict?.optNullableString("window_api_until", "api_window_expires_at", "cs_window_expires_at", "seven_day_window_expires_at")
            ?? baseConversation?.apiWindowExpiresAt

        let windowDefaultHuman: Bool = {
            if let wDict = windowDict, wDict["human_active"] != nil && !(wDict["human_active"] is NSNull) {
                return wDict.optBool("human_active")
            }
            if let mode = windowHandoverMode {
                return mode == "HUMAN_TALKING" || mode == "HUMAN_ACTIVE" || mode == "HUMAN"
            }
            return baseConversation?.humanActive ?? false
        }()
        let humanActive = data.optBool("human_active", defaultValue: windowDefaultHuman)
        let humanActiveUntil = data.optNullableString("human_active_until", "bot_paused_until")
            ?? windowDict?.optNullableString("human_active_until", "bot_paused_until")
            ?? baseConversation?.humanActiveUntil

        let windowDefaultSla = windowDict?.optBool("sla_breached", defaultValue: baseConversation?.slaBreached ?? false)
            ?? (baseConversation?.slaBreached ?? false)
        let slaBreached = data.optBool("sla_breached", defaultValue: windowDefaultSla)

        let rawPrimary = contact?.primaryPhone ?? baseConversation?.primaryPhone
        let phoneMasked = data.optBool(
            "phone_masked",
            defaultValue: baseConversation?.phoneMasked ?? (rawPrimary?.contains("*") == true)
        )

        // Enrich `conversation` summary with sibling root `data` fields (`sla_breached`, `phone_masked`, `contact`, `cycle`, `window`)
        // matching live Backend `875d57c2` (`crm-inbox-contract.ts:301-389`), while preserving `baseConv.hasPhone` for `canAttachPhone`.
        let enrichedConversation: CrmInboxConversationSummary? = baseConversation.map { baseConv in
            let cleanBaseName = baseConv.contactFullName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanContactName = contact?.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedContactFullName: String? = {
                if let n = cleanBaseName, !n.isEmpty { return baseConv.contactFullName }
                if let n = cleanContactName, !n.isEmpty { return contact?.fullName }
                return nil
            }()
            let resolvedBotActive: Bool = {
                if humanActive { return false }
                if let mode = windowHandoverMode, (mode == "BOT_ACTIVE" || mode == "BOT_TALKING" || mode == "BOT") {
                    return true
                }
                return baseConv.botActive
            }()
            return CrmInboxConversationSummary(
                conversationId: baseConv.conversationId,
                channelAccountId: baseConv.channelAccountId,
                channelAccountName: baseConv.channelAccountName,
                channelKind: baseConv.channelKind,
                externalThreadId: baseConv.externalThreadId,
                externalDisplayName: baseConv.externalDisplayName,
                externalAvatarUrl: baseConv.externalAvatarUrl,
                contactId: baseConv.contactId ?? contact?.contactId ?? cycle?.contactId,
                contactFullName: resolvedContactFullName,
                primaryPhone: baseConv.primaryPhone ?? (baseConv.hasPhone ? contact?.primaryPhone : nil),
                phoneMasked: phoneMasked,
                hasPhone: baseConv.hasPhone,
                careCycleId: baseConv.careCycleId ?? cycle?.careCycleId,
                queueState: baseConv.queueState ?? cycle?.queueState,
                stage: baseConv.stage ?? cycle?.stage,
                assignedAppUserId: baseConv.assignedAppUserId ?? cycle?.assignedAppUserId,
                assignedDisplayName: baseConv.assignedDisplayName ?? cycle?.assignedDisplayName,
                targetProjectId: baseConv.targetProjectId ?? cycle?.targetProjectId,
                targetProjectName: baseConv.targetProjectName ?? cycle?.targetProjectName,
                botActive: resolvedBotActive,
                humanActive: humanActive,
                humanActiveUntil: humanActiveUntil,
                freeWindowOpen: freeWindowOpen,
                freeWindowExpiresAt: freeWindowExpiresAt,
                apiWindowOpen: apiWindowOpen,
                apiWindowExpiresAt: apiWindowExpiresAt,
                lastInboundAt: baseConv.lastInboundAt,
                lastOutboundAt: baseConv.lastOutboundAt,
                lastMessageAt: baseConv.lastMessageAt,
                lastMessagePreview: baseConv.lastMessagePreview,
                lastMessageSenderKind: baseConv.lastMessageSenderKind,
                waitingAgentReplySince: baseConv.waitingAgentReplySince,
                slaBreached: slaBreached,
                unreadCount: baseConv.unreadCount,
                needsHumanHandoff: baseConv.needsHumanHandoff,
                tags: baseConv.tags.isEmpty ? (cycle?.tags ?? []) : baseConv.tags,
                version: baseConv.version
            )
        }

        return CrmInboxThreadDetail(
            conversation: enrichedConversation,
            messages: messages,
            contact: contact,
            linkedWorkerProfile: linkedWorker,
            cycle: cycle,
            freeWindowOpen: freeWindowOpen,
            freeWindowExpiresAt: freeWindowExpiresAt,
            apiWindowOpen: apiWindowOpen,
            apiWindowExpiresAt: apiWindowExpiresAt,
            humanActive: humanActive,
            humanActiveUntil: humanActiveUntil,
            slaBreached: slaBreached,
            phoneMasked: phoneMasked
        )
    }

    /// Flattens real Backend `CrmQuickReplyProjectGroup[]` (`{ project_id, project_name, brief_id, customer_name, industrial_park_name, province_name, snippets: [{ command, title, body }] }`),
    /// while preserving flat fallback only when nested `snippets` is absent.
    public static func parseQuickReplies(_ root: [String: Any]) -> [CrmInboxQuickReply] {
        let data = unwrapData(root)
        let rawList = data.optObjectArray("items", "quick_replies", "snippets")
        var flattened: [CrmInboxQuickReply] = []
        var runningOrder = 0

        for (groupIdx, obj) in rawList.enumerated() {
            if obj["snippets"] != nil {
                let nestedSnippets = obj.optObjectArray("snippets")
                let projectId = obj.optNullableString("project_id")
                let projectName = obj.optNullableString("project_name")
                let briefId = obj.optNullableString("brief_id")
                let customerName = obj.optNullableString("customer_name")
                let parkName = obj.optNullableString("industrial_park_name")
                let provinceName = obj.optNullableString("province_name")

                for (snipIdx, snipObj) in nestedSnippets.enumerated() {
                    let body = snipObj.optString("body", "body_text", "content").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !body.isEmpty else { continue }
                    let command = snipObj.optString("command", "shortcut", "slash_command", "code", defaultValue: "s\(snipIdx)")
                    let title = snipObj.optString("title", "label", "name", defaultValue: command)
                    let defaultId = "\(projectId ?? "global")_\(briefId ?? String(groupIdx))_\(command)_\(snipIdx)"
                    let id = snipObj.optString("quick_reply_id", "snippet_id", "id", defaultValue: defaultId)
                    let order = snipObj.optInt("sort_order", defaultValue: runningOrder)
                    runningOrder += 1
                    flattened.append(CrmInboxQuickReply(
                        snippetId: id,
                        shortcut: command,
                        title: title,
                        body: body,
                        projectId: snipObj.optNullableString("project_id") ?? projectId,
                        projectName: snipObj.optNullableString("project_name") ?? projectName,
                        briefId: snipObj.optNullableString("brief_id") ?? briefId,
                        customerName: snipObj.optNullableString("customer_name") ?? customerName,
                        industrialParkName: snipObj.optNullableString("industrial_park_name") ?? parkName,
                        provinceName: snipObj.optNullableString("province_name") ?? provinceName,
                        sortOrder: order,
                        active: snipObj.optBool("active", defaultValue: true)
                    ))
                }
            } else {
                let body = obj.optString("body", "body_text", "content").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !body.isEmpty else { continue }
                let id = obj.optString("quick_reply_id", "snippet_id", "id", defaultValue: "qr_\(groupIdx)")
                let shortcut = obj.optString("command", "shortcut", "slash_command", "code", defaultValue: id)
                let title = obj.optString("title", "label", "name", defaultValue: shortcut)
                let order = obj.optInt("sort_order", defaultValue: runningOrder)
                runningOrder += 1
                flattened.append(CrmInboxQuickReply(
                    snippetId: id,
                    shortcut: shortcut,
                    title: title,
                    body: body,
                    projectId: obj.optNullableString("project_id"),
                    projectName: obj.optNullableString("project_name"),
                    briefId: obj.optNullableString("brief_id"),
                    customerName: obj.optNullableString("customer_name"),
                    industrialParkName: obj.optNullableString("industrial_park_name"),
                    provinceName: obj.optNullableString("province_name"),
                    sortOrder: order,
                    active: obj.optBool("active", defaultValue: true)
                ))
            }
        }
        return flattened
    }

    public static func parseSendMessageResult(
        _ root: [String: Any],
        fallbackConversationId: String,
        fallbackBodyText: String? = nil,
        statusCode: Int
    ) -> CrmInboxSendMessageResult {
        let data = unwrapData(root)
        let msgDict = (data["message"] as? [String: Any]) ?? data
        let parsedMsg = parseMessageItem(
            msgDict,
            fallbackConversationId: fallbackConversationId,
            fallbackBodyText: fallbackBodyText,
            defaultOutboundWhenSenderMissing: true
        )
        let replayed = data.optBool("replayed", "idempotent_replay", defaultValue: statusCode == 200)
        return CrmInboxSendMessageResult(
            message: parsedMsg,
            conversationId: data.optString("conversation_id", defaultValue: fallbackConversationId),
            replayed: replayed
        )
    }

    public static func parseAssignResult(_ root: [String: Any], fallbackConversationId: String? = nil) -> CrmInboxAssignResult {
        let data = unwrapData(root)
        let convObj = data["conversation"] as? [String: Any]
        let cycleObj = (data["cycle"] as? [String: Any]) ?? (data["care_cycle"] as? [String: Any])

        let convId = data.optNullableString("conversation_id")
            ?? convObj?.optNullableString("conversation_id", "id")
            ?? fallbackConversationId
        let cycleId = data.optNullableString("care_cycle_id")
            ?? cycleObj?.optNullableString("care_cycle_id", "id")
        let assigneeId = data.optNullableString("assigned_app_user_id", "target_app_user_id")
            ?? cycleObj?.optNullableString("assigned_app_user_id")
        let assigneeName = data.optNullableString("assigned_display_name")
            ?? cycleObj?.optNullableString("assigned_display_name")
        let queueState = CrmQueueState.fromRaw(
            data.optNullableString("queue_state") ?? cycleObj?.optNullableString("queue_state")
        )
        let claimed = data.optBool("claimed", defaultValue: convId != nil)

        return CrmInboxAssignResult(
            conversationId: convId,
            careCycleId: cycleId,
            assignedAppUserId: assigneeId,
            assignedDisplayName: assigneeName,
            queueState: queueState,
            claimed: claimed,
            replayed: data.optBool("replayed")
        )
    }

    public static func parseAttachPhoneResult(_ root: [String: Any], fallbackConversationId: String, fallbackPhone: String) -> CrmInboxAttachPhoneResult {
        let data = unwrapData(root)
        return CrmInboxAttachPhoneResult(
            conversationId: data.optString("conversation_id", defaultValue: fallbackConversationId),
            contactId: data.optNullableString("contact_id"),
            careCycleId: data.optNullableString("care_cycle_id"),
            phoneNormalized: data.optString("phone", "phone_normalized", "primary_phone", defaultValue: fallbackPhone),
            reassignedToProtectedOwner: data.optBool("reassigned_to_protected_owner"),
            protectedOwnerAppUserId: data.optNullableString("protected_owner_app_user_id", "assigned_app_user_id"),
            protectedOwnerDisplayName: data.optNullableString("protected_owner_display_name", "assigned_display_name"),
            replayed: data.optBool("replayed")
        )
    }

    public static func parseZnsInviteResult(_ root: [String: Any], fallbackCareCycleId: String, statusCode: Int) -> CrmInboxZnsInviteResult {
        let data = unwrapData(root)
        let msgObj = data["message"] as? [String: Any]
        return CrmInboxZnsInviteResult(
            messageId: data.optNullableString("message_id") ?? msgObj?.optNullableString("message_id", "id"),
            conversationId: data.optNullableString("conversation_id") ?? msgObj?.optNullableString("conversation_id"),
            careCycleId: data.optString("care_cycle_id", defaultValue: fallbackCareCycleId),
            deliveryStatus: data.optNullableString("delivery_status", "status") ?? msgObj?.optNullableString("delivery_status"),
            replayed: data.optBool("replayed", "idempotent_replay", defaultValue: statusCode == 200)
        )
    }
    public static func parseMarkReadResult(
        _ root: [String: Any],
        fallbackConversationId: String,
        fallbackReadThroughAt: String
    ) -> CrmInboxMarkReadResult {
        let data = unwrapData(root)
        let unread = data.optNullableInt("total_unread_count", "unread_count")
            ?? root.optNullableInt("total_unread_count", "unread_count")
        let syncedIso = data.optNullableString("read_through_at") ?? fallbackReadThroughAt
        return CrmInboxMarkReadResult(
            conversationId: data.optString("conversation_id", defaultValue: fallbackConversationId),
            readThroughAt: syncedIso,
            unreadCount: unread
        )
    }
}

// MARK: - 5. CrmInboxService (HTTP Client Wrapper)

public final class CrmInboxService: @unchecked Sendable {
    public static let shared = CrmInboxService()

    public let httpClient: BackendHttpClient

    public init(httpClient: BackendHttpClient = .shared) {
        self.httpClient = httpClient
    }

    private func idempotencyHeader(_ rawKey: String?) -> [String: String] {
        ["Idempotency-Key": CrmInboxContract.sanitizeIdempotencyKey(rawKey)]
    }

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

    /// `GET /api/crm/inbox/conversations`
    public func fetchConversations(
        query: CrmInboxConversationsQuery,
        canManageCrm: Bool
    ) async -> MiniBiApiResult<CrmInboxConversationsPage> {
        let queryItems = CrmInboxContract.buildConversationsQueryItems(query, canManageCrm: canManageCrm)
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/inbox/conversations",
            queryItems: queryItems
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxConversationsPage>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmInboxContract.parseConversationsPage(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `GET /api/crm/inbox/conversations/{conversationId}?limit=60`
    public func fetchConversationThread(
        conversationId: String,
        limit: Int = 60
    ) async -> MiniBiApiResult<CrmInboxThreadDetail> {
        guard let cleanId = CrmContract.normalizeUuid(conversationId) else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["CONVERSATION_NOT_FOUND"] ?? "Không tìm thấy hội thoại.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/inbox/conversations/\(cleanId)",
            queryItems: CrmInboxContract.buildConversationDetailQueryItems(limit: limit)
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxThreadDetail>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmInboxContract.parseThreadDetail(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `GET /api/crm/inbox/thread?care_cycle_id={careCycleId}&limit=15`
    public func fetchLeadEmbeddedThread(
        careCycleId: String,
        limit: Int = 15
    ) async -> MiniBiApiResult<CrmInboxThreadDetail> {
        await fetchThreadByLookup(careCycleId: careCycleId, contactId: nil, limit: limit)
    }

    /// `GET /api/crm/inbox/thread?care_cycle_id=...` or `?contact_id=...`
    public func fetchThreadByLookup(
        careCycleId: String? = nil,
        contactId: String? = nil,
        limit: Int = 15
    ) async -> MiniBiApiResult<CrmInboxThreadDetail> {
        guard let queryItems = CrmInboxContract.buildThreadLookupQueryItems(
            careCycleId: careCycleId,
            contactId: contactId,
            limit: limit
        ) else {
            return .failure(
                message: "Mã hồ sơ chăm sóc hoặc liên hệ không hợp lệ.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/inbox/thread",
            queryItems: queryItems
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxThreadDetail>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmInboxContract.parseThreadDetail(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `GET /api/crm/inbox/quick-replies`
    public func fetchQuickReplies() async -> MiniBiApiResult<[CrmInboxQuickReply]> {
        let response = await httpClient.request(
            method: "GET",
            path: "/api/crm/inbox/quick-replies"
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<[CrmInboxQuickReply]>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmInboxContract.parseQuickReplies(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `POST /api/crm/inbox/conversations/{conversationId}/messages` (Header-only `Idempotency-Key`, accepts `201` & `200`).
    public func sendMessage(
        conversationId: String,
        bodyText: String,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmInboxSendMessageResult> {
        guard let cleanId = CrmContract.normalizeUuid(conversationId) else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["CONVERSATION_NOT_FOUND"] ?? "Không tìm thấy hội thoại.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmInboxContract.buildSendMessagePayload(bodyText: bodyText) {
        case .failure(let err):
            let status = (err.code == "PAYLOAD_TOO_LARGE") ? 413 : 400
            return .failure(message: err.message, httpStatus: status, errorCode: err.code)
        case .success(let body):
            let sanitizedBody = (body["body_text"] as? String) ?? bodyText
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/inbox/conversations/\(cleanId)/messages",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxSendMessageResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmInboxContract.parseSendMessageResult(
                    checked.root ?? [:],
                    fallbackConversationId: cleanId,
                    fallbackBodyText: sanitizedBody,
                    statusCode: response.statusCode
                ),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST /api/crm/inbox/conversations/{conversationId}/assign` (`CLAIM` | `ASSIGN` | `REASSIGN`, Header-only `Idempotency-Key`).
    public func assignConversation(
        conversationId: String,
        action: CrmInboxAssignAction,
        targetAppUserId: String? = nil,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmInboxAssignResult> {
        guard let cleanId = CrmContract.normalizeUuid(conversationId) else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["CONVERSATION_NOT_FOUND"] ?? "Không tìm thấy hội thoại.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmInboxContract.buildAssignPayload(action: action, targetAppUserId: targetAppUserId) {
        case .failure(let err):
            let status = (err.code == "PAYLOAD_TOO_LARGE") ? 413 : 400
            return .failure(message: err.message, httpStatus: status, errorCode: err.code)
        case .success(let body):
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/inbox/conversations/\(cleanId)/assign",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxAssignResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmInboxContract.parseAssignResult(checked.root ?? [:], fallbackConversationId: cleanId),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST /api/crm/inbox/conversations/next/assign` (`{"action":"CLAIM"}`, Header-only `Idempotency-Key`).
    public func claimNextConversation(
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmInboxAssignResult> {
        let response = await httpClient.request(
            method: "POST",
            path: "/api/crm/inbox/conversations/next/assign",
            jsonBody: ["action": "CLAIM"],
            additionalHeaders: idempotencyHeader(idempotencyKey)
        )
        let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxAssignResult>?) = checkOkEnvelope(response)
        if let failure = checked.failure { return failure }
        return .success(CrmInboxContract.parseAssignResult(checked.root ?? [:]), statusCode: response.statusCode)
    }

    /// `POST /api/crm/inbox/conversations/{conversationId}/attach-phone` (Header-only `Idempotency-Key`).
    public func attachPhone(
        conversationId: String,
        phone: String,
        isSharedPhone: Bool = false,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmInboxAttachPhoneResult> {
        guard let cleanId = CrmContract.normalizeUuid(conversationId) else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["CONVERSATION_NOT_FOUND"] ?? "Không tìm thấy hội thoại.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmInboxContract.buildAttachPhonePayload(phone: phone, isSharedPhone: isSharedPhone) {
        case .failure(let err):
            let status = (err.code == "PAYLOAD_TOO_LARGE") ? 413 : 400
            return .failure(message: err.message, httpStatus: status, errorCode: err.code)
        case .success(let body):
            let cleanPhone = (body["phone"] as? String) ?? phone
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/inbox/conversations/\(cleanId)/attach-phone",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxAttachPhoneResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmInboxContract.parseAttachPhoneResult(
                    checked.root ?? [:],
                    fallbackConversationId: cleanId,
                    fallbackPhone: cleanPhone
                ),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST /api/crm/inbox/zns-invite` (Header-only `Idempotency-Key`, accepts `201` & `200`).
    public func sendZnsInvite(
        careCycleId: String,
        contactId: String,
        channelAccountId: String?,
        phone: String,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<CrmInboxZnsInviteResult> {
        switch CrmInboxContract.buildZnsInvitePayload(
            careCycleId: careCycleId,
            contactId: contactId,
            channelAccountId: channelAccountId,
            phone: phone
        ) {
        case .failure(let err):
            let status = (err.code == "PAYLOAD_TOO_LARGE") ? 413 : 400
            return .failure(message: err.message, httpStatus: status, errorCode: err.code)
        case .success(let body):
            let cleanCycleId = (body["care_cycle_id"] as? String) ?? careCycleId
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/inbox/zns-invite",
                jsonBody: body,
                additionalHeaders: idempotencyHeader(idempotencyKey)
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxZnsInviteResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmInboxContract.parseZnsInviteResult(
                    checked.root ?? [:],
                    fallbackCareCycleId: cleanCycleId,
                    statusCode: response.statusCode
                ),
                statusCode: response.statusCode
            )
        }
    }

    /// `POST /api/crm/inbox/conversations/{conversationId}/read` (`{"read_through_at":"<ISO-8601>"}`).
    public func markConversationRead(
        conversationId: String,
        readThroughAt: String
    ) async -> MiniBiApiResult<CrmInboxMarkReadResult> {
        guard let cleanId = CrmContract.normalizeUuid(conversationId) else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["CONVERSATION_NOT_FOUND"] ?? "Không tìm thấy hội thoại.",
                httpStatus: 400,
                errorCode: "CRM_VALIDATION_ERROR"
            )
        }
        switch CrmInboxContract.buildMarkReadPayload(readThroughAt: readThroughAt) {
        case .failure(let err):
            return .failure(message: err.message, httpStatus: 400, errorCode: err.code)
        case .success(let body):
            let cleanIso = (body["read_through_at"] as? String) ?? readThroughAt
            let response = await httpClient.request(
                method: "POST",
                path: "/api/crm/inbox/conversations/\(cleanId)/read",
                jsonBody: body
            )
            let checked: (root: [String: Any]?, failure: MiniBiApiResult<CrmInboxMarkReadResult>?) = checkOkEnvelope(response)
            if let failure = checked.failure { return failure }
            return .success(
                CrmInboxContract.parseMarkReadResult(
                    checked.root ?? [:],
                    fallbackConversationId: cleanId,
                    fallbackReadThroughAt: cleanIso
                ),
                statusCode: response.statusCode
            )
        }
    }
}

// MARK: - 6. PA 2B: Clock-Skew-Proof Local Read Watermark Store (`CrmInboxLocalReadStore`)

/// Persists per-conversation read watermarks locally in `UserDefaults` scoped strictly by `(serverHost, actorUserId)`.
/// Invariant: ONLY server ISO8601 timestamps (`lastMessageAt` / `lastInboundAt` / `lastOutboundAt` / `message.createdAt`)
/// are ever used as watermarks — NEVER device `Date()`, preventing device clock-skew bugs.
public final class CrmInboxLocalReadStore {
    public static let keyPrefix = "hrp.crm.inbox.read_watermarks.v1"
    private static let maxStoredConversations = 500
    private static let epochComparisonEpsilon: TimeInterval = 1e-7

    private let lock = NSLock()
    private let userDefaults: UserDefaults
    private var activeScopeKey: String?
    private var memoryWatermarks: [String: TimeInterval] = [:]

    public init(
        serverHost: String = "",
        actorUserId: String = "",
        userDefaults: UserDefaults = .standard
    ) {
        self.userDefaults = userDefaults
        if !serverHost.isEmpty && !actorUserId.isEmpty {
            bindScope(serverHost: serverHost, actorUserId: actorUserId)
        }
    }

    public static func normalizeServerHost(_ rawBaseUrlOrHost: String) -> String {
        let trimmed = rawBaseUrlOrHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let comps = URLComponents(string: trimmed),
           let host = comps.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !host.isEmpty {
            if let port = comps.port, port != 80 && port != 443 {
                return "\(host):\(port)"
            }
            return host
        }
        return trimmed
            .lowercased()
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .split(separator: "/")
            .first
            .map(String.init) ?? ""
    }

    public static func storageKey(serverHost: String, actorUserId: String) -> String? {
        let cleanHost = normalizeServerHost(serverHost)
        let cleanUser = actorUserId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanHost.isEmpty, !cleanUser.isEmpty else { return nil }
        return "\(keyPrefix)|\(cleanHost)|\(cleanUser)"
    }

    public static func normalizeConversationKey(_ conversationId: String?) -> String? {
        guard let clean = conversationId?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !clean.isEmpty else {
            return nil
        }
        return clean
    }

    /// Parses server ISO8601 timestamps (with or without fractional seconds) into UTC epoch seconds.
    /// Never falls back to `Date()`.
    public static func latestServerTimestampEpoch(from rawTimestamps: [String?]) -> TimeInterval? {
        var latest: TimeInterval?
        for raw in rawTimestamps {
            guard let epoch = CrmInboxContract.parseIsoEpoch(raw) else { continue }
            if let cur = latest {
                if epoch > cur { latest = epoch }
            } else {
                latest = epoch
            }
        }
        return latest
    }

    public static func latestServerTimestampEpoch(for summary: CrmInboxConversationSummary) -> TimeInterval? {
        latestServerTimestampEpoch(from: [
            summary.lastMessageAt,
            summary.lastInboundAt,
            summary.lastOutboundAt
        ])
    }

    public static func latestServerTimestampEpoch(for thread: CrmInboxThreadDetail) -> TimeInterval? {
        var candidates: [String?] = []
        if let conv = thread.conversation {
            candidates.append(conv.lastMessageAt)
            candidates.append(conv.lastInboundAt)
            candidates.append(conv.lastOutboundAt)
        }
        for msg in thread.messages {
            candidates.append(msg.createdAt)
        }
        return latestServerTimestampEpoch(from: candidates)
    }

    /// Binds the active `(serverHost, actorUserId)` scope, reloading persisted watermarks when the scope changes.
    public func bindScope(serverHost: String, actorUserId: String) {
        let nextKey = Self.storageKey(serverHost: serverHost, actorUserId: actorUserId)
        lock.lock()
        defer { lock.unlock() }
        guard nextKey != activeScopeKey else { return }
        activeScopeKey = nextKey
        memoryWatermarks.removeAll()
        if let nextKey {
            memoryWatermarks = Self.readDictionary(from: userDefaults, key: nextKey)
        }
    }

    /// Clears in-memory state on logout / account switch while leaving per-account `UserDefaults` namespaces isolated.
    public func clearMemoryState() {
        lock.lock()
        activeScopeKey = nil
        memoryWatermarks.removeAll()
        lock.unlock()
    }

    public var currentScopeKey: String? {
        lock.lock()
        defer { lock.unlock() }
        return activeScopeKey
    }

    public var inMemoryEntryCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return memoryWatermarks.count
    }

    public func watermarkEpoch(for conversationId: String?) -> TimeInterval? {
        guard let convKey = Self.normalizeConversationKey(conversationId) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard activeScopeKey != nil else { return nil }
        return memoryWatermarks[convKey]
    }

    /// Monotonically advances the read watermark for `conversationId` using ONLY server timestamps.
    @discardableResult
    public func markRead(
        conversationId: String?,
        serverTimestamps: [String?]
    ) -> TimeInterval? {
        guard let convKey = Self.normalizeConversationKey(conversationId),
              let incomingEpoch = Self.latestServerTimestampEpoch(from: serverTimestamps) else {
            return watermarkEpoch(for: conversationId)
        }
        lock.lock()
        defer { lock.unlock() }
        guard let scopeKey = activeScopeKey else { return nil }

        if let existing = memoryWatermarks[convKey], existing >= incomingEpoch {
            return existing
        }
        memoryWatermarks[convKey] = incomingEpoch
        if memoryWatermarks.count > Self.maxStoredConversations {
            let trimmedPairs = memoryWatermarks
                .sorted { $0.value > $1.value }
                .prefix(Self.maxStoredConversations)
            memoryWatermarks = Dictionary(uniqueKeysWithValues: trimmedPairs.map { ($0.key, $0.value) })
        }
        userDefaults.set(memoryWatermarks, forKey: scopeKey)
        return incomingEpoch
    }

    @discardableResult
    public func markConversationRead(_ summary: CrmInboxConversationSummary) -> TimeInterval? {
        markRead(
            conversationId: summary.conversationId,
            serverTimestamps: [
                summary.lastMessageAt,
                summary.lastInboundAt,
                summary.lastOutboundAt
            ]
        )
    }

    @discardableResult
    public func markThreadRead(
        _ thread: CrmInboxThreadDetail,
        fallbackConversationId: String? = nil
    ) -> TimeInterval? {
        let convId = thread.conversation?.conversationId ?? fallbackConversationId
        var timestamps: [String?] = []
        if let conv = thread.conversation {
            timestamps.append(conv.lastMessageAt)
            timestamps.append(conv.lastInboundAt)
            timestamps.append(conv.lastOutboundAt)
        }
        for msg in thread.messages {
            timestamps.append(msg.createdAt)
        }
        return markRead(conversationId: convId, serverTimestamps: timestamps)
    }

    /// Computes effective unread count:
    /// - `item.unreadCount <= 0` -> `0`
    /// - `watermark != nil && latestServerMsgTime != nil && latestServerMsgTime <= watermark` -> `0`
    /// - newer message (`latestServerMsgTime > watermark`) -> `item.unreadCount`
    public func effectiveUnreadCount(for item: CrmInboxConversationSummary) -> Int {
        guard item.unreadCount > 0 else { return 0 }
        if let watermark = watermarkEpoch(for: item.conversationId),
           let latestServerMsgTime = Self.latestServerTimestampEpoch(for: item),
           latestServerMsgTime <= watermark + Self.epochComparisonEpsilon {
            return 0
        }
        return item.unreadCount
    }

    public func effectiveUnreadCount(
        conversationId: String,
        serverUnreadCount: Int,
        serverTimestamps: [String?]
    ) -> Int {
        guard serverUnreadCount > 0 else { return 0 }
        if let watermark = watermarkEpoch(for: conversationId),
           let latestServerMsgTime = Self.latestServerTimestampEpoch(from: serverTimestamps),
           latestServerMsgTime <= watermark + Self.epochComparisonEpsilon {
            return 0
        }
        return serverUnreadCount
    }

    private static func readDictionary(from defaults: UserDefaults, key: String) -> [String: TimeInterval] {
        guard let raw = defaults.dictionary(forKey: key) else { return [:] }
        var out: [String: TimeInterval] = [:]
        for (k, v) in raw {
            let cleanKey = k.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !cleanKey.isEmpty else { continue }
            if let num = v as? NSNumber {
                let d = num.doubleValue
                if d.isFinite && d > 0 {
                    out[cleanKey] = d
                }
            } else if let d = v as? Double, d.isFinite && d > 0 {
                out[cleanKey] = d
            }
        }
        return out
    }
}
