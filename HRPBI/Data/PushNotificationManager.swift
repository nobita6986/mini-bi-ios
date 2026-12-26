import Foundation
import UIKit
import UserNotifications

// MARK: - 1. Push Notification Contract & Helpers (100% Apple Native Direct APNs — Zero External SDKs)

public enum PushNotificationContract {
    public static let platform = "ios_apns"
    public static let devicesEndpointPath = "/api/push/devices"

    public static let categoryCrmInboxReply = "CRM_INBOX_REPLY"
    public static let categoryCrmInboxView = "CRM_INBOX_VIEW"

    public static let actionCrmReply = "CRM_REPLY_ACTION"
    public static let actionCrmOpen = "CRM_OPEN_ACTION"

    public static let quickReplyTitleVi = "Trả lời"
    public static let quickReplyButtonTitleVi = "Gửi"
    public static let quickReplyPlaceholderVi = "Nhập tin nhắn trả lời..."
    public static let openConversationTitleVi = "Mở hội thoại"
    public static let quickReplyErrorBodyVi = "Không gửi được tin nhắn — chạm để mở hội thoại"
    public static let quickReplyErrorNotificationPrefix = "hrp_crm_quick_reply_error_"

    public static let deviceIdKeychainKey = "hrp_bi_push_device_id_v1"
    public static let deviceIdDefaultsKey = "hrp_bi_push_device_id_v1"
    public static let lastRegisteredKeyDefaultsKey = "hrp_bi_push_last_registered_key_v1"
    public static let lastActorUserIdDefaultsKey = "hrp_bi_push_last_actor_user_id_v1"

    /// Converts raw APNs device token bytes into lowercase hexadecimal string (`%02x`).
    public static func encodeDeviceTokenHex(_ tokenData: Data) -> String {
        guard !tokenData.isEmpty else { return "" }
        return tokenData.map { String(format: "%02x", $0) }.joined()
    }

    public static var defaultApnsEnvironment: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }

    public static func crmNotificationCategories() -> Set<UNNotificationCategory> {
        let replyAction = UNTextInputNotificationAction(
            identifier: actionCrmReply,
            title: quickReplyTitleVi,
            options: [.authenticationRequired],
            textInputButtonTitle: quickReplyButtonTitleVi,
            textInputPlaceholder: quickReplyPlaceholderVi
        )
        let openAction = UNNotificationAction(
            identifier: actionCrmOpen,
            title: openConversationTitleVi,
            options: [.foreground]
        )

        let replyCategory = UNNotificationCategory(
            identifier: categoryCrmInboxReply,
            actions: [replyAction, openAction],
            intentIdentifiers: [],
            options: []
        )
        let viewCategory = UNNotificationCategory(
            identifier: categoryCrmInboxView,
            actions: [openAction],
            intentIdentifiers: [],
            options: []
        )
        return [replyCategory, viewCategory]
    }

    /// Merges CRM push categories with existing categories (including `TaskReminderManager.notificationCategories`)
    /// so existing task reminder categories are NEVER clobbered.
    public static func mergedNotificationCategories(
        existing: Set<UNNotificationCategory>
    ) -> Set<UNNotificationCategory> {
        let crmIds: Set<String> = [categoryCrmInboxReply, categoryCrmInboxView]
        var merged = Set(existing.filter { !crmIds.contains($0.identifier) })
        for reminderCategory in TaskReminderManager.notificationCategories where !crmIds.contains(reminderCategory.identifier) {
            merged.insert(reminderCategory)
        }
        for crmCategory in crmNotificationCategories() {
            merged.insert(crmCategory)
        }
        return merged
    }

    public static func buildRegisterDevicePayload(
        deviceId: String,
        pushTokenHex: String,
        apnsEnvironment: String,
        appBundleId: String,
        appVersion: String
    ) -> [String: Any] {
        [
            "platform": platform,
            "device_id": deviceId,
            "push_token": pushTokenHex,
            "apns_environment": apnsEnvironment,
            "app_bundle_id": appBundleId,
            "app_version": appVersion
        ]
    }

    public static func buildUnregisterDeviceQueryItems(deviceId: String) -> [URLQueryItem] {
        [
            URLQueryItem(name: "platform", value: platform),
            URLQueryItem(name: "device_id", value: deviceId)
        ]
    }

    /// Validates whether an incoming APNs payload's `server_host` matches the active `BackendHttpClient` host.
    /// Returns `true` when `payloadServerHost` is nil/empty (forward/backward compatibility) or normalized hosts match.
    public static func matchesActiveServerHost(
        payloadServerHost: String?,
        activeBaseUrl: String
    ) -> Bool {
        guard let rawPayloadHost = payloadServerHost?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawPayloadHost.isEmpty else {
            return true
        }
        let normalizedPayload = CrmInboxLocalReadStore.normalizeServerHost(rawPayloadHost)
        let normalizedActive = CrmInboxLocalReadStore.normalizeServerHost(activeBaseUrl)
        guard !normalizedPayload.isEmpty, !normalizedActive.isEmpty else {
            return true
        }
        return normalizedPayload == normalizedActive
    }
}

// MARK: - 2. APNs Payload DTOs (Forward-Compatible Parsing)

public enum CrmPushEventType: String, Equatable, Hashable, Sendable {
    case crmInboxMessage = "crm_inbox_message"
    case crmInboxAssigned = "crm_inbox_assigned"
    case crmInboxSync = "crm_inbox_sync"

    public static func fromRaw(_ raw: String?) -> CrmPushEventType? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !clean.isEmpty else {
            return nil
        }
        return CrmPushEventType(rawValue: clean)
    }
}

public struct CrmPushPayload: Equatable, Hashable, Sendable {
    public let eventType: CrmPushEventType
    public let conversationId: String?
    public let careCycleId: String?
    public let channelKind: String?
    public let senderName: String?
    public let sentAt: String?
    public let unreadCount: Int?
    public let canQuickReply: Bool
    public let serverHost: String?
    public let category: String?
    public let threadId: String?
    public let alertTitle: String?
    public let alertSubtitle: String?
    public let alertBody: String?
    public let isContentAvailable: Bool

    public init(
        eventType: CrmPushEventType,
        conversationId: String? = nil,
        careCycleId: String? = nil,
        channelKind: String? = nil,
        senderName: String? = nil,
        sentAt: String? = nil,
        unreadCount: Int? = nil,
        canQuickReply: Bool = false,
        serverHost: String? = nil,
        category: String? = nil,
        threadId: String? = nil,
        alertTitle: String? = nil,
        alertSubtitle: String? = nil,
        alertBody: String? = nil,
        isContentAvailable: Bool = false
    ) {
        self.eventType = eventType
        self.conversationId = conversationId
        self.careCycleId = careCycleId
        self.channelKind = channelKind
        self.senderName = senderName
        self.sentAt = sentAt
        self.unreadCount = unreadCount
        self.canQuickReply = canQuickReply
        self.serverHost = serverHost
        self.category = category
        self.threadId = threadId
        self.alertTitle = alertTitle
        self.alertSubtitle = alertSubtitle
        self.alertBody = alertBody
        self.isContentAvailable = isContentAvailable
    }

    /// Parses APNs `userInfo` into a `CrmPushPayload`. Returns `nil` for non-CRM notifications
    /// (such as `TaskReminderManager` `reminder_id` or `HrpBulletin` `bulletin_id`).
    public static func parse(userInfo: [AnyHashable: Any]) -> CrmPushPayload? {
        if userInfo["reminder_id"] != nil || userInfo["bulletin_id"] != nil {
            return nil
        }

        let aps = userInfo["aps"] as? [AnyHashable: Any]
        let category = trimmedString(aps?["category"])
        let threadId = trimmedString(aps?["thread-id"])
        let rawEventType = trimmedString(userInfo["event_type"])

        let resolvedEventType: CrmPushEventType
        if let explicit = CrmPushEventType.fromRaw(rawEventType) {
            resolvedEventType = explicit
        } else if category == PushNotificationContract.categoryCrmInboxReply
            || category == PushNotificationContract.categoryCrmInboxView
            || trimmedString(userInfo["conversation_id"]) != nil {
            resolvedEventType = .crmInboxMessage
        } else {
            return nil
        }

        let rawConversationId = trimmedString(userInfo["conversation_id"]) ?? threadId
        let conversationId = rawConversationId.map { CrmContract.normalizeUuid($0) ?? $0 }
        let rawCycleId = trimmedString(userInfo["care_cycle_id"])
        let careCycleId = rawCycleId.map { CrmContract.normalizeUuid($0) ?? $0 }
        let channelKind = trimmedString(userInfo["channel_kind"])
        let senderName = trimmedString(userInfo["sender_name"])
        let sentAt = trimmedString(userInfo["sent_at"]) ?? trimmedString(userInfo["read_through_at"])
        let unreadCount = parseInt(userInfo["unread_count"]) ?? parseInt(aps?["badge"])
        let canQuickReply = parseBool(userInfo["can_quick_reply"])
            ?? (category == PushNotificationContract.categoryCrmInboxReply)
        let serverHost = trimmedString(userInfo["server_host"])
        let isContentAvailable = (parseInt(aps?["content-available"]) ?? 0) == 1
            || (parseBool(aps?["content-available"]) == true)

        var alertTitle: String?
        var alertSubtitle: String?
        var alertBody: String?
        if let alertDict = aps?["alert"] as? [AnyHashable: Any] {
            alertTitle = trimmedString(alertDict["title"])
            alertSubtitle = trimmedString(alertDict["subtitle"])
            alertBody = trimmedString(alertDict["body"])
        } else if let alertStr = trimmedString(aps?["alert"]) {
            alertBody = alertStr
        }

        return CrmPushPayload(
            eventType: resolvedEventType,
            conversationId: conversationId,
            careCycleId: careCycleId,
            channelKind: channelKind,
            senderName: senderName,
            sentAt: sentAt,
            unreadCount: unreadCount,
            canQuickReply: canQuickReply,
            serverHost: serverHost,
            category: category,
            threadId: threadId,
            alertTitle: alertTitle,
            alertSubtitle: alertSubtitle,
            alertBody: alertBody,
            isContentAvailable: isContentAvailable
        )
    }

    private static func trimmedString(_ raw: Any?) -> String? {
        guard let str = raw as? String else { return nil }
        let clean = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }

    private static func parseInt(_ raw: Any?) -> Int? {
        if let numVal = raw as? NSNumber {
            if CFGetTypeID(numVal) == CFBooleanGetTypeID() { return nil }
            return numVal.intValue
        }
        if let intVal = raw as? Int { return intVal }
        if let strVal = raw as? String {
            return Int(strVal.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func parseBool(_ raw: Any?) -> Bool? {
        if let numVal = raw as? NSNumber {
            if CFGetTypeID(numVal) == CFBooleanGetTypeID() {
                return numVal.boolValue
            }
            return numVal.intValue != 0
        }
        if let boolVal = raw as? Bool { return boolVal }
        if let strVal = raw as? String {
            switch strVal.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1", "yes":
                return true
            case "false", "0", "no":
                return false
            default:
                return nil
            }
        }
        return nil
    }
}

public struct CrmPushDeepLinkTarget: Equatable, Hashable, Sendable {
    public let conversationId: String
    public let careCycleId: String?

    public init(conversationId: String, careCycleId: String? = nil) {
        self.conversationId = conversationId
        self.careCycleId = careCycleId
    }
}

public enum AssetPushEventType: String, Equatable, Hashable, Sendable {
    case assetHandoverPending = "asset_handover_pending"
    case assetHandoverAcknowledged = "asset_handover_acknowledged"
    case assetDeepLink = "asset_deep_link"

    public static func fromRaw(_ raw: String?) -> AssetPushEventType? {
        guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !clean.isEmpty else {
            return nil
        }
        switch clean {
        case "asset_handover_pending":
            return .assetHandoverPending
        case "asset_handover_acknowledged":
            return .assetHandoverAcknowledged
        default:
            return nil
        }
    }
}

public struct AssetPushPayload: Equatable, Hashable, Sendable {
    public let eventType: AssetPushEventType
    public let assetId: String?
    public let assetCode: String?
    public let holdingId: String?
    public let deepLinkPath: String?
    public let serverHost: String?
    public let alertTitle: String?
    public let alertBody: String?

    public init(
        eventType: AssetPushEventType,
        assetId: String? = nil,
        assetCode: String? = nil,
        holdingId: String? = nil,
        deepLinkPath: String? = nil,
        serverHost: String? = nil,
        alertTitle: String? = nil,
        alertBody: String? = nil
    ) {
        self.eventType = eventType
        self.assetId = assetId
        self.assetCode = assetCode
        self.holdingId = holdingId
        self.deepLinkPath = deepLinkPath
        self.serverHost = serverHost
        self.alertTitle = alertTitle
        self.alertBody = alertBody
    }

    /// Parses APNs `userInfo` for `asset_handover_pending` / `asset_handover_acknowledged` or `/assets` deep-links.
    public static func parse(userInfo: [AnyHashable: Any]) -> AssetPushPayload? {
        if userInfo["reminder_id"] != nil || userInfo["bulletin_id"] != nil {
            return nil
        }
        let rawEventType = trimmed(userInfo["event_type"])
        let deepLinkPath = trimmed(userInfo["deep_link_path"])

        let resolvedEventType: AssetPushEventType
        if let explicit = AssetPushEventType.fromRaw(rawEventType) {
            resolvedEventType = explicit
        } else if let dlLower = deepLinkPath?.lowercased(),
                  (dlLower == "/assets" || dlLower.hasPrefix("/assets?") || dlLower.hasPrefix("/assets/")) {
            resolvedEventType = .assetDeepLink
        } else {
            return nil
        }

        let aps = userInfo["aps"] as? [AnyHashable: Any]
        var alertTitle: String?
        var alertBody: String?
        if let alertDict = aps?["alert"] as? [AnyHashable: Any] {
            alertTitle = trimmed(alertDict["title"])
            alertBody = trimmed(alertDict["body"])
        } else if let alertStr = trimmed(aps?["alert"]) {
            alertBody = alertStr
        }

        return AssetPushPayload(
            eventType: resolvedEventType,
            assetId: trimmed(userInfo["asset_id"]),
            assetCode: trimmed(userInfo["asset_code"]),
            holdingId: trimmed(userInfo["holding_id"]),
            deepLinkPath: deepLinkPath,
            serverHost: trimmed(userInfo["server_host"]),
            alertTitle: alertTitle,
            alertBody: alertBody
        )
    }

    private static func trimmed(_ raw: Any?) -> String? {
        guard let str = raw as? String else { return nil }
        let clean = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }
}

public struct PushDeviceSessionContext: Equatable, Sendable {
    public let host: String
    public let appUserId: String
    public let isPartner: Bool
    public let isBodViewer: Bool
    public let crmAccessLoaded: Bool

    public init(
        host: String,
        appUserId: String,
        isPartner: Bool,
        isBodViewer: Bool,
        crmAccessLoaded: Bool
    ) {
        self.host = CrmInboxLocalReadStore.normalizeServerHost(host)
        self.appUserId = appUserId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.isPartner = isPartner
        self.isBodViewer = isBodViewer
        self.crmAccessLoaded = crmAccessLoaded
    }

    /// Eligible for all authenticated internal HRP users (including BoD `isPureBodViewer` for Asset Handover pushes)
    /// once CRM access has resolved; strictly blocks external Partner sessions.
    public var isEligibleForPushRegistration: Bool {
        !host.isEmpty
            && !appUserId.isEmpty
            && !isPartner
            && crmAccessLoaded
    }
}

// MARK: - 3. Testable System Bridge (`UNUserNotificationCenter` + `UIApplication`)

public protocol PushSystemBridge: AnyObject, Sendable {
    func setNotificationDelegate(_ delegate: UNUserNotificationCenterDelegate)
    func registerMergedNotificationCategories(_ categories: Set<UNNotificationCategory>)
    func requestAuthorizationAndRegisterForRemoteNotifications()
    func setAppIconBadgeCount(_ count: Int) async
    func removeDeliveredNotifications(forConversationId conversationId: String) async
    func postLocalNotification(
        identifier: String,
        title: String,
        body: String,
        categoryIdentifier: String?,
        threadIdentifier: String?,
        userInfo: [AnyHashable: Any]
    ) async
}

public final class SystemPushNotificationBridge: PushSystemBridge, @unchecked Sendable {
    public static let shared = SystemPushNotificationBridge()

    public init() {}

    public func setNotificationDelegate(_ delegate: UNUserNotificationCenterDelegate) {
        UNUserNotificationCenter.current().delegate = delegate
    }

    public func registerMergedNotificationCategories(_ categories: Set<UNNotificationCategory>) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationCategories { existing in
            var combined = PushNotificationContract.mergedNotificationCategories(existing: existing)
            for item in categories {
                combined.insert(item)
            }
            center.setNotificationCategories(combined)
        }
    }

    public func requestAuthorizationAndRegisterForRemoteNotifications() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            DispatchQueue.main.async {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    public func setAppIconBadgeCount(_ count: Int) async {
        let safeCount = max(0, count)
        if #available(iOS 17.0, *) {
            try? await UNUserNotificationCenter.current().setBadgeCount(safeCount)
        } else {
            await MainActor.run {
                UIApplication.shared.applicationIconBadgeNumber = safeCount
            }
        }
    }

    public func removeDeliveredNotifications(forConversationId conversationId: String) async {
        let cleanId = conversationId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanId.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        let matchedIds = delivered.compactMap { notif -> String? in
            let content = notif.request.content
            if AssetPushPayload.parse(userInfo: content.userInfo) != nil {
                return nil
            }
            let threadId = content.threadIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let infoConv = (content.userInfo["conversation_id"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if threadId == cleanId || infoConv == cleanId {
                return notif.request.identifier
            }
            return nil
        }
        if !matchedIds.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: matchedIds)
        }
    }

    public func postLocalNotification(
        identifier: String,
        title: String,
        body: String,
        categoryIdentifier: String?,
        threadIdentifier: String?,
        userInfo: [AnyHashable: Any]
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let categoryIdentifier, !categoryIdentifier.isEmpty {
            content.categoryIdentifier = categoryIdentifier
        }
        if let threadIdentifier, !threadIdentifier.isEmpty {
            content.threadIdentifier = threadIdentifier
        }
        content.userInfo = userInfo

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

public final class NoopPushNotificationBridge: PushSystemBridge, @unchecked Sendable {
    public init() {}
    public func setNotificationDelegate(_ delegate: UNUserNotificationCenterDelegate) {}
    public func registerMergedNotificationCategories(_ categories: Set<UNNotificationCategory>) {}
    public func requestAuthorizationAndRegisterForRemoteNotifications() {}
    public func setAppIconBadgeCount(_ count: Int) async {}
    public func removeDeliveredNotifications(forConversationId conversationId: String) async {}
    public func postLocalNotification(
        identifier: String,
        title: String,
        body: String,
        categoryIdentifier: String?,
        threadIdentifier: String?,
        userInfo: [AnyHashable: Any]
    ) async {}
}

// MARK: - 4. PushNotificationManager (Direct APNs, Unified Delegate, Lock-Screen Quick Reply & Badge Sync)

public final class PushNotificationManager: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    public static let shared = PushNotificationManager()

    public let httpClient: BackendHttpClient
    public let crmInboxService: CrmInboxService
    private let keychain: KeychainStore
    private let userDefaults: UserDefaults
    private let systemBridge: PushSystemBridge
    private let apnsEnvironmentProvider: () -> String
    private let bundleIdProvider: () -> String
    private let appVersionProvider: () -> String
    private let reminderDelegate: TaskReminderNotificationDelegate

    private let lock = NSLock()
    private var isConfiguredInternal: Bool = false
    private var cachedDeviceIdInternal: String?
    private var deviceTokenHexInternal: String?
    private var lastRegistrationErrorInternal: String?
    private var sessionContextInternal: PushDeviceSessionContext?
    private var lastRegisteredKeyInternal: String?
    private var inFlightRegistrationKeyInternal: String?
    private var lastSyncedBadgeCountInternal: Int = 0
    private var isAppActiveInternal: Bool = true
    private var activeForegroundConversationIdInternal: String?
    private var pendingDeepLinkInternal: CrmPushDeepLinkTarget?
    private var pendingAssetDeepLinkInternal: AssetPushPayload?

    private var onOpenCrmConversationInternal: ((CrmPushDeepLinkTarget) -> Void)?
    private var onForegroundActiveConversationPushInternal: ((CrmPushPayload) -> Void)?
    private var onForegroundBackgroundConversationPushInternal: ((CrmPushPayload) -> Void)?
    private var onSilentSyncReceivedInternal: ((CrmPushPayload) -> Void)?
    private var onQuickReplySucceededInternal: ((String, CrmInboxSendMessageResult, CrmPushPayload?) async -> Bool)?
    private var onOpenAssetHandoverInternal: ((AssetPushPayload) -> Void)?
    private var onForegroundAssetPushInternal: ((AssetPushPayload) -> Void)?

    /// Invoked on `@MainActor` when user taps a CRM notification banner or `CRM_OPEN_ACTION`.
    public var onOpenCrmConversation: ((CrmPushDeepLinkTarget) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return onOpenCrmConversationInternal }
        set { lock.lock(); onOpenCrmConversationInternal = newValue; lock.unlock() }
    }
    /// Invoked on `@MainActor` when a CRM push arrives while the user is actively viewing that same conversation in foreground.
    public var onForegroundActiveConversationPush: ((CrmPushPayload) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return onForegroundActiveConversationPushInternal }
        set { lock.lock(); onForegroundActiveConversationPushInternal = newValue; lock.unlock() }
    }
    /// Invoked on `@MainActor` when a CRM push arrives in foreground for a conversation not currently open.
    public var onForegroundBackgroundConversationPush: ((CrmPushPayload) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return onForegroundBackgroundConversationPushInternal }
        set { lock.lock(); onForegroundBackgroundConversationPushInternal = newValue; lock.unlock() }
    }
    /// Invoked on `@MainActor` when a silent `crm_inbox_sync` push arrives.
    public var onSilentSyncReceived: ((CrmPushPayload) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return onSilentSyncReceivedInternal }
        set { lock.lock(); onSilentSyncReceivedInternal = newValue; lock.unlock() }
    }
    /// Invoked after Lock-Screen Quick Reply succeeds. Returns `true` ONLY when an active authenticated ViewModel
    /// handled badge/reload; returns `false` (e.g. cold-launch before bootstrap) so `PushNotificationManager` updates badge safely.
    public var onQuickReplySucceeded: ((String, CrmInboxSendMessageResult, CrmPushPayload?) async -> Bool)? {
        get { lock.lock(); defer { lock.unlock() }; return onQuickReplySucceededInternal }
        set { lock.lock(); onQuickReplySucceededInternal = newValue; lock.unlock() }
    }
    /// Invoked on `@MainActor` when user taps an Asset handover push notification.
    public var onOpenAssetHandover: ((AssetPushPayload) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return onOpenAssetHandoverInternal }
        set { lock.lock(); onOpenAssetHandoverInternal = newValue; lock.unlock() }
    }
    /// Invoked on `@MainActor` when an Asset handover push notification arrives in foreground.
    public var onForegroundAssetPush: ((AssetPushPayload) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return onForegroundAssetPushInternal }
        set { lock.lock(); onForegroundAssetPushInternal = newValue; lock.unlock() }
    }

    public init(
        httpClient: BackendHttpClient = .shared,
        crmInboxService: CrmInboxService? = nil,
        keychain: KeychainStore = .shared,
        userDefaults: UserDefaults = .standard,
        systemBridge: PushSystemBridge = SystemPushNotificationBridge.shared,
        reminderDelegate: TaskReminderNotificationDelegate = .shared,
        apnsEnvironmentProvider: @escaping () -> String = { PushNotificationContract.defaultApnsEnvironment },
        bundleIdProvider: @escaping () -> String = {
            BackendHttpClient.resolvedAppClientHeaders()["X-App-Id"] ?? "com.aistudio.minibi.hrpbia"
        },
        appVersionProvider: @escaping () -> String = {
            BackendHttpClient.resolvedAppClientHeaders()["X-App-Version"] ?? AppEnvironmentConfig.current.marketingVersion
        }
    ) {
        self.httpClient = httpClient
        self.crmInboxService = crmInboxService ?? CrmInboxService(httpClient: httpClient)
        self.keychain = keychain
        self.userDefaults = userDefaults
        self.systemBridge = systemBridge
        self.reminderDelegate = reminderDelegate
        self.apnsEnvironmentProvider = apnsEnvironmentProvider
        self.bundleIdProvider = bundleIdProvider
        self.appVersionProvider = appVersionProvider
        self.lastRegisteredKeyInternal = userDefaults.string(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        super.init()
    }

    // MARK: - Lifecycle Configuration

    public func configure() {
        lock.lock()
        let alreadyConfigured = isConfiguredInternal
        isConfiguredInternal = true
        lock.unlock()

        systemBridge.setNotificationDelegate(self)
        if !alreadyConfigured {
            systemBridge.registerMergedNotificationCategories(PushNotificationContract.crmNotificationCategories())
        }
    }

    // MARK: - Stable Per-Install Device ID

    public func getOrCreateDeviceId() -> String {
        lock.lock()
        if let cached = cachedDeviceIdInternal, !cached.isEmpty {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let fromKeychain = keychain.getString(forKey: PushNotificationContract.deviceIdKeychainKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fromDefaults = userDefaults.string(forKey: PushNotificationContract.deviceIdDefaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let resolved: String
        if let kc = fromKeychain, !kc.isEmpty {
            resolved = kc
            if fromDefaults != kc {
                userDefaults.set(kc, forKey: PushNotificationContract.deviceIdDefaultsKey)
            }
        } else if let def = fromDefaults, !def.isEmpty {
            resolved = def
            keychain.setString(def, forKey: PushNotificationContract.deviceIdKeychainKey)
        } else {
            let fresh = UUID().uuidString.lowercased()
            keychain.setString(fresh, forKey: PushNotificationContract.deviceIdKeychainKey)
            userDefaults.set(fresh, forKey: PushNotificationContract.deviceIdDefaultsKey)
            resolved = fresh
        }

        lock.lock()
        cachedDeviceIdInternal = resolved
        lock.unlock()
        return resolved
    }

    // MARK: - Read-Only Diagnostics / State Accessors

    public var currentDeviceTokenHex: String? {
        lock.lock()
        defer { lock.unlock() }
        return deviceTokenHexInternal
    }

    public var lastRegistrationErrorMessage: String? {
        lock.lock()
        defer { lock.unlock() }
        return lastRegistrationErrorInternal
    }

    public var lastRegisteredDedupeKey: String? {
        lock.lock()
        defer { lock.unlock() }
        return lastRegisteredKeyInternal
    }

    public var lastSyncedBadgeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return lastSyncedBadgeCountInternal
    }

    public var pendingDeepLink: CrmPushDeepLinkTarget? {
        lock.lock()
        defer { lock.unlock() }
        return pendingDeepLinkInternal
    }

    public var pendingAssetDeepLink: AssetPushPayload? {
        lock.lock()
        defer { lock.unlock() }
        return pendingAssetDeepLinkInternal
    }

    public var activeForegroundConversationId: String? {
        lock.lock()
        defer { lock.unlock() }
        return activeForegroundConversationIdInternal
    }

    // MARK: - Session Context, APNs Token & Registration

    public func updateSessionContext(_ context: PushDeviceSessionContext?) {
        lock.lock()
        sessionContextInternal = context
        lock.unlock()

        if let context, !context.isPartner, !context.isBodViewer, !context.appUserId.isEmpty {
            userDefaults.set(context.appUserId, forKey: PushNotificationContract.lastActorUserIdDefaultsKey)
        } else if let context, context.isPartner || context.isBodViewer {
            userDefaults.removeObject(forKey: PushNotificationContract.lastActorUserIdDefaultsKey)
        }
    }

    public func requestAuthorizationAndRegisterIfEligible() {
        lock.lock()
        let eligible = sessionContextInternal?.isEligibleForPushRegistration == true
        lock.unlock()
        guard eligible else { return }

        configure()
        systemBridge.requestAuthorizationAndRegisterForRemoteNotifications()
    }

    public func didRegisterForRemoteNotifications(deviceToken: Data) {
        let hex = PushNotificationContract.encodeDeviceTokenHex(deviceToken)
        guard !hex.isEmpty else { return }
        lock.lock()
        deviceTokenHexInternal = hex
        lastRegistrationErrorInternal = nil
        lock.unlock()

        Task { [weak self] in
            _ = await self?.registerDeviceIfEligible()
        }
    }

    public func didFailToRegisterForRemoteNotifications(error: Error) {
        lock.lock()
        lastRegistrationErrorInternal = error.localizedDescription
        lock.unlock()
    }

    /// Registers the APNs device token via `POST /api/push/devices`, strictly guarding against `isPartner`,
    /// `CRM_BOD_VIEWER`, unloaded CRM access, and duplicate `(host, appUserId, token)` registrations.
    @discardableResult
    public func registerDeviceIfEligible() async -> Bool {
        lock.lock()
        guard let context = sessionContextInternal,
              context.isEligibleForPushRegistration,
              let tokenHex = deviceTokenHexInternal,
              !tokenHex.isEmpty else {
            lock.unlock()
            return false
        }

        let dedupeKey = "\(context.host)|\(context.appUserId.lowercased())|\(tokenHex)"
        if lastRegisteredKeyInternal == dedupeKey || inFlightRegistrationKeyInternal == dedupeKey {
            lock.unlock()
            return true
        }
        inFlightRegistrationKeyInternal = dedupeKey
        lock.unlock()

        let deviceId = getOrCreateDeviceId()
        let payload = PushNotificationContract.buildRegisterDevicePayload(
            deviceId: deviceId,
            pushTokenHex: tokenHex,
            apnsEnvironment: apnsEnvironmentProvider(),
            appBundleId: bundleIdProvider(),
            appVersion: appVersionProvider()
        )

        let response = await httpClient.request(
            method: "POST",
            path: PushNotificationContract.devicesEndpointPath,
            jsonBody: payload
        )

        lock.lock()
        if inFlightRegistrationKeyInternal == dedupeKey {
            inFlightRegistrationKeyInternal = nil
        }
        if response.isSuccess {
            lastRegisteredKeyInternal = dedupeKey
            lastRegistrationErrorInternal = nil
            lock.unlock()
            userDefaults.set(dedupeKey, forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
            return true
        } else {
            lastRegistrationErrorInternal = response.errorMessage ?? response.errorCode
            lock.unlock()
            return false
        }
    }

    /// Strictly permits `DELETE /api/push/devices` ONLY when the active session belongs to a non-Partner
    /// internal HRP user whose `(host, appUserId)` matches the registered key prefix.
    private func canCallDeleteApiLocked(force: Bool) -> Bool {
        guard let context = sessionContextInternal,
              !context.isPartner,
              !context.host.isEmpty,
              !context.appUserId.isEmpty else {
            return false
        }
        if force { return true }
        let expectedPrefix = "\(context.host)|\(context.appUserId.lowercased())|"
        if let lastKey = lastRegisteredKeyInternal, lastKey.hasPrefix(expectedPrefix) {
            return true
        }
        if let inFlightKey = inFlightRegistrationKeyInternal, inFlightKey.hasPrefix(expectedPrefix) {
            return true
        }
        return false
    }

    /// Clears local push registration & actor state without issuing any HTTP request
    /// (used on Partner closure and `bootstrapSession()` HTTP 401).
    public func clearLocalPushState(clearBadge: Bool = true) {
        lock.lock()
        sessionContextInternal = nil
        lastRegisteredKeyInternal = nil
        inFlightRegistrationKeyInternal = nil
        pendingDeepLinkInternal = nil
        pendingAssetDeepLinkInternal = nil
        activeForegroundConversationIdInternal = nil
        lock.unlock()

        userDefaults.removeObject(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        userDefaults.removeObject(forKey: PushNotificationContract.lastActorUserIdDefaultsKey)

        if clearBadge {
            syncBadgeCount(0)
        }
    }

    public func clearLocalPushStateAsync(clearBadge: Bool = true) async {
        lock.lock()
        sessionContextInternal = nil
        lastRegisteredKeyInternal = nil
        inFlightRegistrationKeyInternal = nil
        pendingDeepLinkInternal = nil
        pendingAssetDeepLinkInternal = nil
        activeForegroundConversationIdInternal = nil
        lock.unlock()

        userDefaults.removeObject(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        userDefaults.removeObject(forKey: PushNotificationContract.lastActorUserIdDefaultsKey)

        if clearBadge {
            await syncBadgeCountAsync(0)
        }
    }

    /// Best-effort `DELETE /api/push/devices?platform=ios_apns&device_id=<id>` called BEFORE logout clears Keychain cookies.
    @discardableResult
    public func unregisterCurrentDevice(clearBadge: Bool = true, force: Bool = false) async -> Bool {
        let shouldCallApi: Bool
        lock.lock()
        shouldCallApi = canCallDeleteApiLocked(force: force)
        sessionContextInternal = nil
        lastRegisteredKeyInternal = nil
        inFlightRegistrationKeyInternal = nil
        pendingDeepLinkInternal = nil
        pendingAssetDeepLinkInternal = nil
        activeForegroundConversationIdInternal = nil
        lock.unlock()

        userDefaults.removeObject(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        userDefaults.removeObject(forKey: PushNotificationContract.lastActorUserIdDefaultsKey)

        if clearBadge {
            await syncBadgeCountAsync(0)
        }

        guard shouldCallApi else { return false }
        let deviceId = getOrCreateDeviceId()
        let response = await httpClient.request(
            method: "DELETE",
            path: PushNotificationContract.devicesEndpointPath,
            queryItems: PushNotificationContract.buildUnregisterDeviceQueryItems(deviceId: deviceId)
        )
        return response.isSuccess
    }

    /// Synchronously snapshots the `DELETE /api/push/devices` request with current host & cookies BEFORE
    /// synchronous host switch (`selectEnvironmentVariant`) or `401` expiry clears Keychain cookies, resets badge = `0`,
    /// and executes the snapshotted DELETE best-effort without writing back stale cookies.
    @discardableResult
    public func prepareAndFireUnregisterBeforeCredentialReset(
        clearBadge: Bool = true,
        force: Bool = false
    ) -> Task<Bool, Never>? {
        let shouldCallApi: Bool
        lock.lock()
        shouldCallApi = canCallDeleteApiLocked(force: force)
        sessionContextInternal = nil
        lastRegisteredKeyInternal = nil
        inFlightRegistrationKeyInternal = nil
        pendingDeepLinkInternal = nil
        pendingAssetDeepLinkInternal = nil
        activeForegroundConversationIdInternal = nil
        if clearBadge {
            lastSyncedBadgeCountInternal = 0
        }
        lock.unlock()

        userDefaults.removeObject(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        userDefaults.removeObject(forKey: PushNotificationContract.lastActorUserIdDefaultsKey)

        var preparedReq: URLRequest? = nil
        if shouldCallApi {
            let deviceId = getOrCreateDeviceId()
            preparedReq = httpClient.makeRequest(
                method: "DELETE",
                path: PushNotificationContract.devicesEndpointPath,
                queryItems: PushNotificationContract.buildUnregisterDeviceQueryItems(deviceId: deviceId)
            )
        }

        guard clearBadge || preparedReq != nil else { return nil }
        let client = httpClient
        let bridge = systemBridge
        return Task {
            if clearBadge {
                await bridge.setAppIconBadgeCount(0)
            }
            guard let req = preparedReq else { return false }
            let response = await client.sendPreparedRequest(req, saveCookies: false)
            return response.isSuccess
        }
    }

    // MARK: - Badge & Delivered Notification Helpers

    public func syncBadgeCountAsync(_ count: Int) async {
        let safeCount = max(0, count)
        lock.lock()
        lastSyncedBadgeCountInternal = safeCount
        lock.unlock()
        await systemBridge.setAppIconBadgeCount(safeCount)
    }

    public func syncBadgeCount(_ count: Int) {
        let safeCount = max(0, count)
        lock.lock()
        lastSyncedBadgeCountInternal = safeCount
        lock.unlock()
        let bridge = systemBridge
        Task {
            await bridge.setAppIconBadgeCount(safeCount)
        }
    }

    public func removeDeliveredNotificationsAsync(forConversationId conversationId: String) async {
        let cleanId = CrmContract.normalizeUuid(conversationId)
            ?? conversationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        await systemBridge.removeDeliveredNotifications(forConversationId: cleanId)
    }

    public func removeDeliveredNotifications(forConversationId conversationId: String) {
        let cleanId = CrmContract.normalizeUuid(conversationId)
            ?? conversationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        let bridge = systemBridge
        Task {
            await bridge.removeDeliveredNotifications(forConversationId: cleanId)
        }
    }

    public func setActiveForegroundState(isAppActive: Bool, conversationId: String?) {
        let cleanId = conversationId.flatMap { CrmContract.normalizeUuid($0) ?? $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        lock.lock()
        isAppActiveInternal = isAppActive
        activeForegroundConversationIdInternal = (cleanId?.isEmpty == false) ? cleanId : nil
        lock.unlock()
    }

    // MARK: - Cold-Start & Warm-Start Deep-Link Queue

    public func enqueueOrDispatchDeepLink(_ target: CrmPushDeepLinkTarget) {
        lock.lock()
        pendingDeepLinkInternal = target
        let handler = onOpenCrmConversationInternal
        lock.unlock()

        if let handler {
            DispatchQueue.main.async {
                handler(target)
            }
        }
    }

    public func consumePendingDeepLink() -> CrmPushDeepLinkTarget? {
        lock.lock()
        defer { lock.unlock() }
        let target = pendingDeepLinkInternal
        pendingDeepLinkInternal = nil
        return target
    }

    public func clearPendingDeepLink() {
        lock.lock()
        pendingDeepLinkInternal = nil
        lock.unlock()
    }

    public func enqueueOrDispatchAssetDeepLink(_ payload: AssetPushPayload) {
        lock.lock()
        pendingAssetDeepLinkInternal = payload
        let handler = onOpenAssetHandoverInternal
        lock.unlock()

        if let handler {
            DispatchQueue.main.async {
                handler(payload)
            }
        }
    }

    public func consumePendingAssetDeepLink() -> AssetPushPayload? {
        lock.lock()
        defer { lock.unlock() }
        let target = pendingAssetDeepLinkInternal
        pendingAssetDeepLinkInternal = nil
        return target
    }

    public func clearPendingAssetDeepLink() {
        lock.lock()
        pendingAssetDeepLinkInternal = nil
        lock.unlock()
    }

    // MARK: - Core Testable Notification Handlers

    public func resolveWillPresentOptions(userInfo: [AnyHashable: Any]) -> UNNotificationPresentationOptions {
        guard let payload = CrmPushPayload.parse(userInfo: userInfo) else {
            if let assetPayload = AssetPushPayload.parse(userInfo: userInfo) {
                guard PushNotificationContract.matchesActiveServerHost(
                    payloadServerHost: assetPayload.serverHost,
                    activeBaseUrl: httpClient.baseUrl
                ) else {
                    return []
                }
                lock.lock()
                let isPartner = sessionContextInternal?.isPartner == true
                let assetFgCallback = onForegroundAssetPushInternal
                lock.unlock()
                guard !isPartner else { return [] }
                DispatchQueue.main.async {
                    assetFgCallback?(assetPayload)
                }
                return [.banner, .list, .sound, .badge]
            }
            return reminderDelegate.handleWillPresent(userInfo: userInfo)
        }

        if payload.eventType == .crmInboxSync {
            if let unread = payload.unreadCount {
                syncBadgeCount(unread)
            }
            if let convId = payload.conversationId {
                removeDeliveredNotifications(forConversationId: convId)
            }
            let syncCallback = onSilentSyncReceived
            DispatchQueue.main.async {
                syncCallback?(payload)
            }
            return []
        }

        lock.lock()
        let activeInForeground = isAppActiveInternal
        let activeConv = activeForegroundConversationIdInternal
        let activeCallback = onForegroundActiveConversationPushInternal
        let backgroundCallback = onForegroundBackgroundConversationPushInternal
        lock.unlock()

        if activeInForeground,
           let incomingConv = payload.conversationId,
           let activeConv,
           incomingConv.caseInsensitiveCompare(activeConv) == .orderedSame {
            DispatchQueue.main.async {
                activeCallback?(payload)
            }
            return []
        }

        DispatchQueue.main.async {
            backgroundCallback?(payload)
        }
        return [.banner, .list, .sound, .badge]
    }

    /// Handles notification response actions:
    /// - `CRM_REPLY_ACTION`: Lock-Screen Quick Reply -> `POST /api/crm/inbox/conversations/{id}/messages` with fresh `Idempotency-Key` header.
    /// - `UNNotificationDefaultActionIdentifier` / `CRM_OPEN_ACTION`: deep-links to CRM Inbox conversation (queued if cold-start).
    /// - Non-CRM (`reminder_id` / `bulletin_id`): forwarded to `TaskReminderNotificationDelegate`.
    @discardableResult
    public func handleNotificationResponse(
        actionIdentifier: String,
        userInfo: [AnyHashable: Any],
        userText: String? = nil
    ) async -> Bool {
        let payload = CrmPushPayload.parse(userInfo: userInfo)
        let isCrmAction = actionIdentifier == PushNotificationContract.actionCrmReply
            || actionIdentifier == PushNotificationContract.actionCrmOpen

        guard let payload else {
            if !isCrmAction {
                if let assetPayload = AssetPushPayload.parse(userInfo: userInfo) {
                    guard actionIdentifier == UNNotificationDefaultActionIdentifier else {
                        return false
                    }
                    guard PushNotificationContract.matchesActiveServerHost(
                        payloadServerHost: assetPayload.serverHost,
                        activeBaseUrl: httpClient.baseUrl
                    ) else {
                        return false
                    }
                    lock.lock()
                    let isPartner = sessionContextInternal?.isPartner == true
                    lock.unlock()
                    guard !isPartner else { return false }
                    enqueueOrDispatchAssetDeepLink(assetPayload)
                    return true
                }
                reminderDelegate.handleDidReceive(userInfo: userInfo)
                return true
            }
            return false
        }

        if actionIdentifier == PushNotificationContract.actionCrmReply {
            return await handleQuickReplyAction(payload: payload, rawUserText: userText ?? "")
        }

        if actionIdentifier == UNNotificationDefaultActionIdentifier
            || actionIdentifier == PushNotificationContract.actionCrmOpen {
            if let convId = payload.conversationId, !convId.isEmpty {
                await removeDeliveredNotificationsAsync(forConversationId: convId)
                enqueueOrDispatchDeepLink(
                    CrmPushDeepLinkTarget(conversationId: convId, careCycleId: payload.careCycleId)
                )
                return true
            }
            return false
        }

        return false
    }

    private func handleQuickReplyAction(payload: CrmPushPayload, rawUserText: String) async -> Bool {
        let blockedByRole: Bool
        lock.lock()
        blockedByRole = (sessionContextInternal?.isPartner == true)
            || (sessionContextInternal?.isBodViewer == true)
        lock.unlock()
        if blockedByRole {
            return false
        }

        if let payloadHostRaw = payload.serverHost?.trimmingCharacters(in: .whitespacesAndNewlines),
           !payloadHostRaw.isEmpty {
            let normalizedPayloadHost = CrmInboxLocalReadStore.normalizeServerHost(payloadHostRaw)
            let currentHost = CrmInboxLocalReadStore.normalizeServerHost(httpClient.baseUrl)
            if !normalizedPayloadHost.isEmpty && !currentHost.isEmpty && normalizedPayloadHost != currentHost {
                return false
            }
        }

        guard let rawConvId = payload.conversationId,
              let cleanConvId = CrmContract.normalizeUuid(rawConvId) else {
            return false
        }

        let trimmed = CrmInboxContract.sanitizeMessageBody(rawUserText)
        guard !trimmed.isEmpty else {
            return false
        }

        let idempotencyKey = CrmInboxContract.newIdempotencyKey()
        let sendResult = await crmInboxService.sendMessage(
            conversationId: cleanConvId,
            bodyText: trimmed,
            idempotencyKey: idempotencyKey
        )

        switch sendResult {
        case .success(let sent, _):
            await removeDeliveredNotificationsAsync(forConversationId: cleanConvId)
            updateLocalReadStoreAfterQuickReply(
                conversationId: cleanConvId,
                sentResult: sent,
                payload: payload
            )

            let currentBadge: Int
            let callback: ((String, CrmInboxSendMessageResult, CrmPushPayload?) async -> Bool)?
            lock.lock()
            currentBadge = lastSyncedBadgeCountInternal
            callback = onQuickReplySucceededInternal
            lock.unlock()

            let handledByViewModel: Bool
            if let callback {
                handledByViewModel = await callback(cleanConvId, sent, payload)
            } else {
                handledByViewModel = false
            }

            if !handledByViewModel {
                let referenceBadge = payload.unreadCount ?? currentBadge
                await syncBadgeCountAsync(max(0, referenceBadge - 1))
            }
            return true

        case .failure:
            await postQuickReplyFailureNotification(conversationId: cleanConvId, payload: payload)
            return false
        }
    }

    private func updateLocalReadStoreAfterQuickReply(
        conversationId: String,
        sentResult: CrmInboxSendMessageResult,
        payload: CrmPushPayload
    ) {
        let activeUserId: String?
        lock.lock()
        activeUserId = sessionContextInternal?.appUserId
        lock.unlock()

        let resolvedUserId = activeUserId
            ?? userDefaults.string(forKey: PushNotificationContract.lastActorUserIdDefaultsKey)
        guard let userId = resolvedUserId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !userId.isEmpty else {
            return
        }

        let readStore = CrmInboxLocalReadStore(
            serverHost: httpClient.baseUrl,
            actorUserId: userId,
            userDefaults: userDefaults
        )
        _ = readStore.markRead(
            conversationId: conversationId,
            serverTimestamps: [sentResult.message?.createdAt, payload.sentAt]
        )
    }

    private func postQuickReplyFailureNotification(conversationId: String, payload: CrmPushPayload) async {
        let title: String
        if let sender = payload.senderName?.trimmingCharacters(in: .whitespacesAndNewlines), !sender.isEmpty {
            title = sender
        } else {
            title = "Hộp thư CRM"
        }

        var userInfo: [AnyHashable: Any] = [
            "event_type": CrmPushEventType.crmInboxMessage.rawValue,
            "conversation_id": conversationId
        ]
        if let cycleId = payload.careCycleId, !cycleId.isEmpty {
            userInfo["care_cycle_id"] = cycleId
        }
        if let channelKind = payload.channelKind, !channelKind.isEmpty {
            userInfo["channel_kind"] = channelKind
        }

        await systemBridge.postLocalNotification(
            identifier: "\(PushNotificationContract.quickReplyErrorNotificationPrefix)\(conversationId)",
            title: title,
            body: PushNotificationContract.quickReplyErrorBodyVi,
            categoryIdentifier: PushNotificationContract.categoryCrmInboxView,
            threadIdentifier: conversationId,
            userInfo: userInfo
        )
    }

    /// Handles silent remote push (`didReceiveRemoteNotification`), including `crm_inbox_sync`.
    public func handleRemoteNotification(userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard let payload = CrmPushPayload.parse(userInfo: userInfo) else {
            return .noData
        }

        if payload.eventType == .crmInboxSync {
            if let unread = payload.unreadCount {
                await syncBadgeCountAsync(unread)
            }
            if let convId = payload.conversationId, !convId.isEmpty {
                await removeDeliveredNotificationsAsync(forConversationId: convId)
                if let readIso = payload.sentAt {
                    let activeUserId: String?
                    lock.lock()
                    activeUserId = sessionContextInternal?.appUserId
                    lock.unlock()
                    let resolvedUserId = activeUserId
                        ?? userDefaults.string(forKey: PushNotificationContract.lastActorUserIdDefaultsKey)
                    if let userId = resolvedUserId?.trimmingCharacters(in: .whitespacesAndNewlines), !userId.isEmpty {
                        let readStore = CrmInboxLocalReadStore(
                            serverHost: httpClient.baseUrl,
                            actorUserId: userId,
                            userDefaults: userDefaults
                        )
                        _ = readStore.markRead(conversationId: convId, serverTimestamps: [readIso])
                    }
                }
            }
            let syncCallback = onSilentSyncReceived
            if let syncCallback {
                await MainActor.run {
                    syncCallback(payload)
                }
            }
            return .newData
        }

        if let unread = payload.unreadCount {
            await syncBadgeCountAsync(unread)
        }

        lock.lock()
        let activeInForeground = isAppActiveInternal
        let activeConv = activeForegroundConversationIdInternal
        let activeCallback = onForegroundActiveConversationPushInternal
        let bgCallback = onForegroundBackgroundConversationPushInternal
        lock.unlock()

        if activeInForeground,
           let incomingConv = payload.conversationId,
           let activeConv,
           incomingConv.caseInsensitiveCompare(activeConv) == .orderedSame {
            if let activeCallback {
                await MainActor.run {
                    activeCallback(payload)
                }
            }
        } else if let bgCallback {
            await MainActor.run {
                bgCallback(payload)
            }
        }
        return .newData
    }

    public func handleRemoteNotification(
        userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        Task { [weak self] in
            guard let self else {
                await MainActor.run { completionHandler(.noData) }
                return
            }
            let result = await self.handleRemoteNotification(userInfo: userInfo)
            await MainActor.run { completionHandler(result) }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let options = resolveWillPresentOptions(userInfo: notification.request.content.userInfo)
        completionHandler(options)
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let actionId = response.actionIdentifier
        let replyText = (response as? UNTextInputNotificationResponse)?.userText

        Task { [weak self] in
            if let self {
                _ = await self.handleNotificationResponse(
                    actionIdentifier: actionId,
                    userInfo: userInfo,
                    userText: replyText
                )
            }
            await MainActor.run { completionHandler() }
        }
    }
}
