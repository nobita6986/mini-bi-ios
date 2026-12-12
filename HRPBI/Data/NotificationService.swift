import Foundation

// MARK: - Real-time SSE Notification Service & Core Repository
// Mirrors Android's `data/MiniBiRepository.kt` notification stream, auth, dashboard, and worker APIs

public final class NotificationService {
    public static let shared = NotificationService()

    private let httpClient: BackendHttpClient
    private var streamTask: Task<Void, Never>?

    public init(httpClient: BackendHttpClient = .shared) {
        self.httpClient = httpClient
    }

    public func fetchNotifications(limit: Int = 50, unreadOnly: Bool = false) async -> MiniBiApiResult<(items: [AppNotificationItem], unreadCount: Int)> {
        var queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        if unreadOnly {
            queryItems.append(URLQueryItem(name: "unread_only", value: "true"))
        }

        let response = await httpClient.request(
            method: "GET",
            path: "/api/notifications",
            queryItems: queryItems
        )
        if response.statusCode == 404 {
            return .success((items: [], unreadCount: 0), statusCode: 200)
        }
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không tải được danh sách thông báo.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let root = response.jsonObject ?? [:]
        let dataObj = (root["data"] as? [String: Any]) ?? root
        let rawList = dataObj.optObjectArray("notifications")
            .ifEmpty(dataObj.optObjectArray("items"))

        let items = rawList.enumerated().map { idx, obj in
            Self.parseNotificationItem(obj, fallbackIndex: idx)
        }
        let unreadCount = dataObj.optInt(
            "unread_count",
            "unread",
            defaultValue: items.filter { !$0.isRead }.count
        )
        return .success((items: items, unreadCount: unreadCount), statusCode: response.statusCode)
    }

    public func markAsRead(notificationId: Int64) async -> MiniBiApiResult<Bool> {
        let response = await httpClient.request(
            method: "POST",
            path: "/api/notifications/\(notificationId)/read",
            jsonBody: [:]
        )
        if response.isSuccess {
            return .success(true, statusCode: response.statusCode)
        }
        // Fallback PATCH if server uses PATCH
        let patchRes = await httpClient.request(
            method: "PATCH",
            path: "/api/notifications/\(notificationId)/read",
            jsonBody: [:]
        )
        guard patchRes.isSuccess else {
            return .failure(
                message: patchRes.errorMessage ?? "Không thể đánh dấu đã đọc.",
                httpStatus: patchRes.statusCode,
                errorCode: patchRes.errorCode
            )
        }
        return .success(true, statusCode: patchRes.statusCode)
    }

    public func markAllAsRead() async -> MiniBiApiResult<Bool> {
        let response = await httpClient.request(
            method: "POST",
            path: "/api/notifications/read-all",
            jsonBody: [:]
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể đánh dấu tất cả đã đọc.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(true, statusCode: response.statusCode)
    }

    // MARK: - SSE Stream (`GET /api/notifications/stream` disabled — Phase 4 uses transfer notifications polling)

    public func startSseStream(
        onEvent: @escaping @Sendable (AppNotificationItem?) -> Void
    ) {
        // `/api/notifications/stream` is not deployed on BI; no-op avoids 404 noise while keeping callers compiling.
        _ = onEvent
        stopSseStream()
    }

    public func stopSseStream() {
        streamTask?.cancel()
        streamTask = nil
    }

    public static func parseNotificationItem(_ obj: [String: Any], fallbackIndex: Int) -> AppNotificationItem {
        let title = obj.optString("title", "subject", defaultValue: "Thông báo hệ thống")
        let body = obj.optString("body", "message", "content")
        let type = obj.optString("type", "event_type", "category", defaultValue: "GENERAL")
        let isRead = obj.optBool("is_read", "read", defaultValue: obj["read_at"] != nil && !(obj["read_at"] is NSNull))
        let createdAt = obj.optString("created_at", "timestamp")

        let id: Int64 = {
            if let numericId = obj.optInt64("id", "notification_id") {
                return numericId
            }
            let rawStrKey = obj.optString("id", "notification_id", "event_id")
            let seed = rawStrKey.isEmpty ? "\(type)|\(title)|\(body)|\(createdAt)|\(fallbackIndex)" : rawStrKey
            var hash: UInt64 = 14695981039346656037
            for byte in seed.utf8 {
                hash ^= UInt64(byte)
                hash &*= 1099511628211
            }
            return Int64(hash & 0x7FFF_FFFF_FFFF_FFFF)
        }()

        let metaObj = (obj["metadata"] as? [String: Any]) ?? (obj["payload"] as? [String: Any]) ?? obj
        let targetRoute = metaObj.optNullableString("target_route", "route", "screen", "action_url")
            ?? obj.optNullableString("target_route", "route", "screen", "action_url")
        let targetEntityId = metaObj.optNullableString("target_id", "entity_id", "ma_nld", "obligation_id", "entry_id", "submission_id")
            ?? obj.optNullableString("target_id", "entity_id", "ma_nld", "obligation_id", "entry_id", "submission_id")

        var metadata: [String: String] = [:]
        for (k, v) in metaObj {
            if let s = v as? String {
                metadata[k] = s
            } else if let n = v as? NSNumber {
                metadata[k] = n.stringValue
            }
        }

        return AppNotificationItem(
            id: id,
            title: title,
            body: body,
            type: type,
            isRead: isRead,
            createdAt: createdAt,
            targetRoute: targetRoute,
            targetEntityId: targetEntityId,
            metadata: metadata
        )
    }
}

// MARK: - Core MiniBiRepository (Auth, Dashboard Summary, Workers, Contract Upload)

public final class MiniBiRepository {
    public static let shared = MiniBiRepository()

    public let httpClient: BackendHttpClient
    public let keychain: KeychainStore

    private static let keySavedLoginAccounts = "saved_login_accounts_v1"
    private static let keySavedPartnerLoginAccounts = "saved_partner_login_accounts_v1"
    private static let keyResolvedUserFullNames = "resolved_user_full_names_v1"
    private static let keySelectedThemeId = "selected_theme_id_v1"
    private static let keySelectedEnvVariant = "selected_env_variant_v1"
    private static let maxSavedAccounts = 5

    private static func savedAccountsKeychainKey(for accountKind: SavedLoginAccountKind) -> String {
        switch accountKind {
        case .hrp:
            return keySavedLoginAccounts
        case .partner:
            return keySavedPartnerLoginAccounts
        }
    }

    public init(
        httpClient: BackendHttpClient = .shared,
        keychain: KeychainStore = .shared
    ) {
        self.httpClient = httpClient
        self.keychain = keychain
    }

    // MARK: - Resolved User Full Name Cache in Keychain

    private func loadResolvedFullNameMap() -> [String: String] {
        guard let data = keychain.getData(forKey: Self.keyResolvedUserFullNames),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return decoded
    }

    public func getCachedResolvedFullName(forUserId userId: String, username: String = "") -> String? {
        let map = loadResolvedFullNameMap()
        let cleanId = userId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !cleanId.isEmpty, let cached = map[cleanId],
           !MiniBiUser.looksLikeLoginHandle(cached, username: username) {
            return cached
        }
        if !cleanUsername.isEmpty, let cached = map[cleanUsername],
           !MiniBiUser.looksLikeLoginHandle(cached, username: username) {
            return cached
        }
        return nil
    }

    public func saveResolvedFullName(_ fullName: String, forUserId userId: String, username: String = "") {
        let cleanName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty,
              !MiniBiUser.looksLikeLoginHandle(cleanName, username: username) else {
            return
        }

        let cleanId = userId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var map = loadResolvedFullNameMap()
        var didChangeMap = false
        if !cleanId.isEmpty && map[cleanId] != cleanName {
            map[cleanId] = cleanName
            didChangeMap = true
        }
        if !cleanUsername.isEmpty && map[cleanUsername] != cleanName {
            map[cleanUsername] = cleanName
            didChangeMap = true
        }
        if didChangeMap, let data = try? JSONEncoder().encode(map) {
            keychain.setData(data, forKey: Self.keyResolvedUserFullNames)
        }

        // Also update SavedLoginAccount displayName if matching identifier exists (HRP bucket only)
        guard !cleanId.isEmpty || !cleanUsername.isEmpty else { return }
        var accounts = getSavedLoginAccounts(accountKind: .hrp)
        var didChangeAccount = false
        for idx in accounts.indices {
            let accId = accounts[idx].identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if (!cleanUsername.isEmpty && accId == cleanUsername) || (!cleanId.isEmpty && accId == cleanId) {
                if accounts[idx].displayName != cleanName {
                    accounts[idx] = SavedLoginAccount(
                        identifier: accounts[idx].identifier,
                        password: accounts[idx].password,
                        displayName: cleanName,
                        role: accounts[idx].role,
                        updatedAtEpochMs: accounts[idx].updatedAtEpochMs,
                        accountKind: .hrp,
                        hasExplicitAccountKind: accounts[idx].hasExplicitAccountKind
                    )
                    didChangeAccount = true
                }
            }
        }
        if didChangeAccount, let data = try? JSONEncoder().encode(accounts) {
            keychain.setData(data, forKey: Self.savedAccountsKeychainKey(for: .hrp))
        }
    }

    // MARK: - Saved Login Accounts in iOS Keychain (HRP Internal Only — Auth Partner Closure)

    private static func isRawPartnerAccountDict(_ dict: [String: Any]) -> Bool {
        for key in ["accountType", "account_type", "accountKind", "account_kind"] {
            if let raw = dict[key] as? String,
               raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "partner" {
                return true
            }
        }
        if let role = dict["role"] as? String,
           SavedLoginAccount.inferLegacyAccountKind(role: role) == .partner {
            return true
        }
        return false
    }

    private func loadRawSavedLoginAccounts(forKey key: String) -> [SavedLoginAccount] {
        guard let data = keychain.getData(forKey: key) else {
            return []
        }
        let sanitizedData: Data
        if let rawArray = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            let nonPartnerRaw = rawArray.filter { !Self.isRawPartnerAccountDict($0) }
            if nonPartnerRaw.count != rawArray.count,
               let encoded = try? JSONSerialization.data(withJSONObject: nonPartnerRaw) {
                sanitizedData = encoded
            } else {
                sanitizedData = data
            }
        } else {
            sanitizedData = data
        }
        guard let decoded = try? JSONDecoder().decode([SavedLoginAccount].self, from: sanitizedData) else {
            return []
        }
        return decoded.filter {
            $0.accountKind != .partner && SavedLoginAccount.inferLegacyAccountKind(role: $0.role) != .partner
        }
    }

    private func deduplicateAndCapSavedAccounts(
        _ accounts: [SavedLoginAccount],
        enforcingKind accountKind: SavedLoginAccountKind
    ) -> [SavedLoginAccount] {
        guard accountKind != .partner else { return [] }
        var seenIdentifiers = Set<String>()
        var normalized: [SavedLoginAccount] = []
        let sorted = accounts.sorted { $0.updatedAtEpochMs > $1.updatedAtEpochMs }
        for item in sorted {
            guard item.accountKind != .partner,
                  SavedLoginAccount.inferLegacyAccountKind(role: item.role) != .partner else {
                continue
            }
            let trimmedId = item.identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            let loweredId = trimmedId.lowercased()
            guard !loweredId.isEmpty, !seenIdentifiers.contains(loweredId) else { continue }
            seenIdentifiers.insert(loweredId)
            normalized.append(
                SavedLoginAccount(
                    identifier: trimmedId,
                    password: item.password,
                    displayName: item.displayName,
                    role: item.role,
                    updatedAtEpochMs: item.updatedAtEpochMs,
                    accountKind: .hrp,
                    hasExplicitAccountKind: item.hasExplicitAccountKind
                )
            )
            if normalized.count >= Self.maxSavedAccounts {
                break
            }
        }
        return normalized
    }

    /// BREAKING #1 (Auth Partner Closure): Purges any legacy Partner/Vendor/CTV saved accounts from Keychain.
    private func purgeLegacyPartnerAccountsIfNeeded() {
        keychain.remove(forKey: Self.keySavedPartnerLoginAccounts)

        guard let data = keychain.getData(forKey: Self.keySavedLoginAccounts) else { return }
        var hadPartnerEntries = false
        if let rawArray = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            hadPartnerEntries = rawArray.contains { Self.isRawPartnerAccountDict($0) }
        }
        if !hadPartnerEntries,
           let rawDecoded = try? JSONDecoder().decode([SavedLoginAccount].self, from: data) {
            hadPartnerEntries = rawDecoded.contains {
                $0.accountKind == .partner || SavedLoginAccount.inferLegacyAccountKind(role: $0.role) == .partner
            }
        }
        guard hadPartnerEntries else { return }

        let remainingHrp = deduplicateAndCapSavedAccounts(
            loadRawSavedLoginAccounts(forKey: Self.keySavedLoginAccounts),
            enforcingKind: .hrp
        )
        if let hrpData = try? JSONEncoder().encode(remainingHrp) {
            keychain.setData(hrpData, forKey: Self.keySavedLoginAccounts)
        }
    }

    public func getSavedLoginAccounts(accountKind: SavedLoginAccountKind = .hrp) -> [SavedLoginAccount] {
        purgeLegacyPartnerAccountsIfNeeded()
        // BREAKING #1 (Auth Partner Closure): Partner saved accounts are closed; never return them.
        guard accountKind != .partner else { return [] }
        let raw = loadRawSavedLoginAccounts(forKey: Self.savedAccountsKeychainKey(for: .hrp))
        return deduplicateAndCapSavedAccounts(raw, enforcingKind: .hrp)
    }

    public func saveLoginAccount(
        identifier: String,
        password: String,
        displayName: String,
        role: String = "",
        accountKind: SavedLoginAccountKind = .hrp
    ) {
        // BREAKING #1 (Auth Partner Closure): Refuse saving any Partner/Vendor/CTV accounts.
        guard accountKind != .partner,
              SavedLoginAccount.inferLegacyAccountKind(role: role) != .partner else {
            keychain.remove(forKey: Self.keySavedPartnerLoginAccounts)
            return
        }
        let trimmedId = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedId.isEmpty && !password.isEmpty else { return }

        purgeLegacyPartnerAccountsIfNeeded()

        let targetKey = Self.savedAccountsKeychainKey(for: .hrp)
        var current = loadRawSavedLoginAccounts(forKey: targetKey).filter {
            $0.identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != trimmedId.lowercased()
        }
        let entry = SavedLoginAccount(
            identifier: trimmedId,
            password: password,
            displayName: displayName.isEmpty ? trimmedId : displayName,
            role: role,
            updatedAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000),
            accountKind: .hrp
        )
        current.insert(entry, at: 0)
        let normalized = deduplicateAndCapSavedAccounts(current, enforcingKind: .hrp)
        if let data = try? JSONEncoder().encode(normalized) {
            keychain.setData(data, forKey: targetKey)
        }
    }

    public func removeSavedLoginAccount(identifier: String, accountKind: SavedLoginAccountKind = .hrp) {
        purgeLegacyPartnerAccountsIfNeeded()
        guard accountKind != .partner else { return }
        let trimmedId = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let targetKey = Self.savedAccountsKeychainKey(for: .hrp)
        let filtered = loadRawSavedLoginAccounts(forKey: targetKey).filter {
            $0.identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != trimmedId
        }
        let normalized = deduplicateAndCapSavedAccounts(filtered, enforcingKind: .hrp)
        if let data = try? JSONEncoder().encode(normalized) {
            keychain.setData(data, forKey: targetKey)
        }
    }

    // MARK: - Theme & Environment Persistence

    public func getSelectedThemeId() -> String {
        keychain.getString(forKey: Self.keySelectedThemeId) ?? "hr-partner"
    }

    public func setSelectedThemeId(_ themeId: String) {
        keychain.setString(themeId, forKey: Self.keySelectedThemeId)
    }

    public func getSelectedEnvironmentVariant() -> AppEnvironmentVariant? {
        guard let raw = keychain.getString(forKey: Self.keySelectedEnvVariant) else {
            return nil
        }
        return AppEnvironmentVariant(rawValue: raw)
    }

    public func setSelectedEnvironmentVariant(_ variant: AppEnvironmentVariant) {
        keychain.setString(variant.rawValue, forKey: Self.keySelectedEnvVariant)
    }

    // MARK: - Auth APIs

    public func login(identifier: String, password: String, loginMode: String? = nil) async -> MiniBiApiResult<MiniBiUser> {
        let trimmedId = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        // BREAKING #1 (Auth Partner Closure — BI 5afc75b1):
        // BI host strictly supports internal HRP staff only; ALWAYS send `"login_mode": "hrp"`.
        _ = loginMode
        let body: [String: Any] = [
            "email": trimmedId,
            "password": password,
            "login_mode": "hrp"
        ]

        let response = await httpClient.request(
            method: "POST",
            path: "/api/auth/login",
            jsonBody: body
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Đăng nhập thất bại. Vui lòng kiểm tra tài khoản hoặc mật khẩu.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let root = response.jsonObject ?? [:]
        let userObj = (root["actor"] as? [String: Any])
            ?? (root["user"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root

        let user = Self.parseUser(userObj, fallbackRoot: root, fallbackIdentifier: trimmedId)
        if user.isPartner {
            return .success(user, statusCode: response.statusCode)
        }
        if !user.username.isEmpty || !user.fullName.isEmpty || !user.id.isEmpty {
            let syncedUser = await syncDirectEntrySession(for: user)
            let resolvedUser = await resolveRealFullNameIfHandle(for: syncedUser)
            return .success(resolvedUser, statusCode: response.statusCode)
        }

        return await fetchCurrentUser()
    }

    public func fetchCurrentUser() async -> MiniBiApiResult<MiniBiUser> {
        let response = await httpClient.request(method: "GET", path: "/api/auth/session")
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Phiên đăng nhập đã hết hạn.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let root = response.jsonObject ?? [:]
        let userObj = (root["actor"] as? [String: Any])
            ?? (root["user"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root
        let user = Self.parseUser(userObj, fallbackRoot: root)
        if user.isPartner {
            return .success(user, statusCode: response.statusCode)
        }
        let syncedUser = await syncDirectEntrySession(for: user)
        let resolvedUser = await resolveRealFullNameIfHandle(for: syncedUser)
        return .success(resolvedUser, statusCode: response.statusCode)
    }

    /// Fetches canonical Direct Entry session metadata (`GET /api/direct-entry/session`)
    /// and merges `allowed_worker_tabs` only when `actor.app_user_id` matches `user.id`.
    /// Fails closed (`allowedWorkerTabs = []`) on any network error, HTTP error, user mismatch,
    /// or malformed payload.
    public func syncDirectEntrySession(for user: MiniBiUser) async -> MiniBiUser {
        if user.isPartner {
            return user
        }
        let cleanUserId = user.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUserId.isEmpty else {
            var copy = user
            copy.allowedWorkerTabs = []
            copy.effectiveReportReviewScopes = []
            copy.canManageWorkerReviewHolds = false
            return copy
        }
        let response = await httpClient.request(method: "GET", path: "/api/direct-entry/session")
        guard response.isSuccess, let root = response.jsonObject else {
            var copy = user
            copy.allowedWorkerTabs = []
            copy.scopes = []
            copy.effectiveReportReviewScopes = []
            copy.canManageWorkerReviewHolds = false
            return copy
        }
        let resolvedTabs = Self.parseDirectEntrySessionAllowedWorkerTabs(
            from: root,
            expectedAppUserId: cleanUserId
        )
        var copy = user
        copy.allowedWorkerTabs = resolvedTabs
        copy.canManageWorkerReviewHolds = false
        if let actorObj = root["actor"] as? [String: Any] {
            let sessionUserId = actorObj.optString("app_user_id").trimmingCharacters(in: .whitespacesAndNewlines)
            if sessionUserId.caseInsensitiveCompare(cleanUserId) == .orderedSame {
                copy.canManageWorkerReviewHolds = actorObj.optBool("can_manage_worker_review_holds", defaultValue: false)
                if actorObj["scopes"] != nil {
                    copy.scopes = Self.parseActorScopes(actorObj["scopes"])
                } else if resolvedTabs.isEmpty {
                    copy.scopes = []
                }
                if actorObj["effective_report_review_scopes"] != nil {
                    copy.effectiveReportReviewScopes = Self.parseEffectiveReportReviewScopes(
                        actorObj["effective_report_review_scopes"]
                    )
                }
                let directCapabilities = actorObj.optStringArray("capabilities") + actorObj.optStringArray("permissions")
                if !directCapabilities.isEmpty {
                    var seen = Set(copy.permissions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
                    var mergedPermissions = copy.permissions
                    for cap in directCapabilities {
                        let cleanCap = cap.trimmingCharacters(in: .whitespacesAndNewlines)
                        let lowerCap = cleanCap.lowercased()
                        if !cleanCap.isEmpty && !seen.contains(lowerCap) {
                            seen.insert(lowerCap)
                            mergedPermissions.append(cleanCap)
                        }
                    }
                    copy.permissions = mergedPermissions
                }
                if let suggestion = actorObj.optNullableString("self_recruiter_suggestion"), !suggestion.isEmpty {
                    copy.selfRecruiterSuggestion = suggestion
                }
                if MiniBiUser.looksLikeLoginHandle(copy.fullName, username: copy.username) {
                    let candidate = actorObj.optString("full_name", "employee_display_name", "ho_ten", "employee_name", "display_name")
                    if !candidate.isEmpty && !MiniBiUser.looksLikeLoginHandle(candidate, username: copy.username) {
                        copy.fullName = candidate
                    }
                }
            } else {
                copy.effectiveReportReviewScopes = []
            }
        } else {
            copy.effectiveReportReviewScopes = []
        }
        return copy
    }

    /// Resolves real Vietnamese full name when `user.fullName` is a login handle (e.g. `sampt.td`).
    /// Strictly gated by `MiniBiUser.looksLikeLoginHandle(user.fullName, username: user.username) == true`
    /// so accounts that already have a real full name never trigger extra network requests.
    public func resolveRealFullNameIfHandle(for user: MiniBiUser) async -> MiniBiUser {
        if user.isPartner {
            return user
        }
        if !MiniBiUser.looksLikeLoginHandle(user.fullName, username: user.username) {
            saveResolvedFullName(user.fullName, forUserId: user.id, username: user.username)
            return user
        }

        // 1. Check Keychain cache first
        if let cached = getCachedResolvedFullName(forUserId: user.id, username: user.username) {
            var resolved = user
            resolved.fullName = cached
            saveResolvedFullName(cached, forUserId: user.id, username: user.username)
            return resolved
        }

        // 2a. GET /api/attendance/history?page_size=1 -> data.items[0].employee_display_name (or items[0].employee_display_name)
        let attResp = await httpClient.request(
            method: "GET",
            path: "/api/attendance/history",
            queryItems: [URLQueryItem(name: "page_size", value: "1")]
        )
        if attResp.isSuccess, let root = attResp.jsonObject {
            let dataObj = (root["data"] as? [String: Any]) ?? root
            let items = dataObj.optObjectArray("items", "records", "history")
                .ifEmpty(root.optObjectArray("items", "records", "history"))
            for item in items {
                let candidate = item.optString("employee_display_name", "full_name", "ho_ten", "display_name")
                if !candidate.isEmpty && !MiniBiUser.looksLikeLoginHandle(candidate, username: user.username) {
                    var updated = user
                    updated.fullName = candidate
                    saveResolvedFullName(candidate, forUserId: user.id, username: user.username)
                    return updated
                }
            }
        }

        // 2b. GET /api/work-reports/obligations -> assignee_display_name of item matching user.id (or first personal item)
        let obResp = await httpClient.request(
            method: "GET",
            path: "/api/work-reports/obligations"
        )
        if obResp.isSuccess, let root = obResp.jsonObject {
            let dataObj = (root["data"] as? [String: Any]) ?? root
            let items = root.optObjectArray("data", "obligations", "items")
                .ifEmpty(dataObj.optObjectArray("obligations", "items"))
            let cleanUserId = user.id.trimmingCharacters(in: .whitespacesAndNewlines)
            var firstPersonalCandidate = ""
            for item in items {
                let obObj = (item["obligation"] as? [String: Any]) ?? item
                let assigneeId = obObj.optString("assignee_user_id", "subject_user_id", "app_user_id", "user_id")
                let assigneeName = obObj.optString("assignee_display_name", "subject_display_name", "assignee_name", "employee_display_name")
                guard !assigneeName.isEmpty, !MiniBiUser.looksLikeLoginHandle(assigneeName, username: user.username) else {
                    continue
                }
                if !cleanUserId.isEmpty && assigneeId.caseInsensitiveCompare(cleanUserId) == .orderedSame {
                    var updated = user
                    updated.fullName = assigneeName
                    saveResolvedFullName(assigneeName, forUserId: user.id, username: user.username)
                    return updated
                }
                if firstPersonalCandidate.isEmpty {
                    firstPersonalCandidate = assigneeName
                }
            }
            if !firstPersonalCandidate.isEmpty {
                var updated = user
                updated.fullName = firstPersonalCandidate
                saveResolvedFullName(firstPersonalCandidate, forUserId: user.id, username: user.username)
                return updated
            }
        }

        // 2c. GET /api/leave/me -> data.account.display_name, or match recruiter_id / personnel_code / selfRecruiterSuggestion against GET /api/direct-entry/catalog
        var candidateRecruiterKeys: [String] = []
        if let suggestion = user.selfRecruiterSuggestion?.trimmingCharacters(in: .whitespacesAndNewlines), !suggestion.isEmpty {
            candidateRecruiterKeys.append(suggestion)
        }
        let leaveResp = await httpClient.request(method: "GET", path: "/api/leave/me")
        if leaveResp.isSuccess, let root = leaveResp.jsonObject {
            let dataObj = (root["data"] as? [String: Any]) ?? root
            let accountObj = (dataObj["account"] as? [String: Any])
                ?? (root["account"] as? [String: Any])
                ?? dataObj
            let leaveDisplayName = accountObj.optString("display_name", "full_name", "employee_display_name", "ho_ten")
            if !leaveDisplayName.isEmpty && !MiniBiUser.looksLikeLoginHandle(leaveDisplayName, username: user.username) {
                var updated = user
                updated.fullName = leaveDisplayName
                saveResolvedFullName(leaveDisplayName, forUserId: user.id, username: user.username)
                return updated
            }
            for key in [
                accountObj.optString("recruiter_id"),
                accountObj.optString("personnel_code"),
                accountObj.optString("employee_code")
            ] {
                let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty && !candidateRecruiterKeys.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
                    candidateRecruiterKeys.append(clean)
                }
            }
        }

        if !candidateRecruiterKeys.isEmpty {
            let catResp = await httpClient.request(
                method: "GET",
                path: "/api/direct-entry/catalog",
                queryItems: [URLQueryItem(name: "effective_date", value: LeaveContract.todayVietnamIsoDate())]
            )
            if catResp.isSuccess, let root = catResp.jsonObject {
                let catObj = (root["catalog"] as? [String: Any])
                    ?? (root["data"] as? [String: Any])
                    ?? root
                let recruiters = catObj.optObjectArray("recruiters", "nguoi_tuyen_list")
                for rec in recruiters {
                    let recId = rec.optString("recruiter_id", "id", "code", "value")
                    let recName = rec.optString("display_name", "display", "name", "label")
                    guard !recId.isEmpty, !recName.isEmpty,
                          !MiniBiUser.looksLikeLoginHandle(recName, username: user.username) else {
                        continue
                    }
                    if candidateRecruiterKeys.contains(where: { $0.caseInsensitiveCompare(recId) == .orderedSame }) {
                        var updated = user
                        updated.fullName = recName
                        saveResolvedFullName(recName, forUserId: user.id, username: user.username)
                        return updated
                    }
                }
            }
        }

        return user
    }

    public func logout() async {
        _ = await httpClient.request(method: "POST", path: "/api/auth/logout", jsonBody: nil)
        httpClient.cookieStore.clearAll()
    }

    // MARK: - Workers Management APIs

    public func fetchWorkers(
        scope: String = "",
        search: String = "",
        project: String = "",
        status: String = "",
        providerType: String = "",
        manager: String = "",
        recruiter: String = "",
        cursor: String? = nil,
        page: Int = 1,
        pageSize: Int = 15,
        projectId: String? = nil,
        workerId: String? = nil,
        entryId: String? = nil,
        intakeConfirmationStatus: String? = nil
    ) async -> MiniBiApiResult<(items: [WorkerItem], total: Int, hasMore: Bool, nextCursor: String?)> {
        let normalizedScope = scope.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard MiniBiUser.canonicalWorkerDirectoryScopes.contains(normalizedScope) else {
            return .failure(
                message: "Tài khoản không có quyền truy cập phạm vi người lao động này.",
                httpStatus: 403,
                errorCode: "WORKER_DIRECTORY_DENIED"
            )
        }

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "scope", value: normalizedScope),
            URLQueryItem(name: "page_size", value: String(min(max(pageSize, 1), 100)))
        ]
        let cleanCursor = (cursor ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanCursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }
        let cleanSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSearch.isEmpty {
            queryItems.append(URLQueryItem(name: "search", value: cleanSearch))
        }
        let cleanProject = (projectId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .ifEmpty(project.trimmingCharacters(in: .whitespacesAndNewlines))
        if !cleanProject.isEmpty {
            queryItems.append(URLQueryItem(name: "project_id", value: cleanProject))
        }
        let cleanStatus = status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if ["ON", "OFF", "UNCONFIRMED"].contains(cleanStatus) {
            queryItems.append(URLQueryItem(name: "employment_status", value: cleanStatus))
        }
        let cleanProviderType = providerType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["hrp_direct", "hrp_ctv", "vendor"].contains(cleanProviderType) {
            queryItems.append(URLQueryItem(name: "provider_type", value: cleanProviderType))
        }
        let cleanWorkerId = (workerId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanWorkerId.isEmpty {
            queryItems.append(URLQueryItem(name: "worker_id", value: cleanWorkerId))
        }
        let cleanEntryId = (entryId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEntryId.isEmpty {
            queryItems.append(URLQueryItem(name: "entry_id", value: cleanEntryId))
        }
        let cleanConfirmation = (intakeConfirmationStatus ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if ["PENDING", "CONFIRMED"].contains(cleanConfirmation) {
            queryItems.append(URLQueryItem(name: "intake_confirmation_status", value: cleanConfirmation))
        }

        let response = await httpClient.request(
            method: "GET",
            path: "/api/direct-entry/workers",
            queryItems: queryItems
        )
        if response.isSuccess {
            let root = response.jsonObject ?? [:]
            let dataObj = (root["data"] as? [String: Any]) ?? root
            let rawList = dataObj.optObjectArray("items")
                .ifEmpty(dataObj.optObjectArray("workers"))

            let items = rawList.map { Self.parseWorkerItem($0) }
            let summaryObj = dataObj["summary"] as? [String: Any]
            let total = summaryObj?.optInt("total_workers", defaultValue: items.count)
                ?? dataObj.optInt("total", "total_count", defaultValue: items.count)
            let rawNextCursor = dataObj.optString("next_cursor")
                .ifEmpty(root.optString("next_cursor"))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let nextCursor: String? = (rawNextCursor.isEmpty || rawNextCursor.lowercased() == "null") ? nil : rawNextCursor
            let hasMore = dataObj.optBool("has_more", defaultValue: root.optBool("has_more", defaultValue: nextCursor != nil))
                && nextCursor != nil
            return .success(
                (items: items, total: total, hasMore: hasMore, nextCursor: nextCursor),
                statusCode: response.statusCode
            )
        }

        return .failure(
            message: response.errorMessage ?? "Không tải được danh sách người lao động.",
            httpStatus: response.statusCode,
            errorCode: response.errorCode
        )
    }

    public func fetchWorkerDetail(maNld: String) async -> MiniBiApiResult<WorkerItem> {
        let encoded = maNld.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? maNld
        let response = await httpClient.request(method: "GET", path: "/api/direct-entry/entries/\(encoded)")
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không tải được chi tiết hồ sơ NLĐ.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let root = response.jsonObject ?? [:]
        let obj = (root["entry"] as? [String: Any])
            ?? (root["worker"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root
        return .success(Self.parseWorkerItem(obj), statusCode: response.statusCode)
    }

    /// Uploads contract file (single file or merged PDF from multiple images) to `POST /api/direct-entry/entries/{entryId}/documents`
    public func uploadWorkerContractAttachments(
        maNld: String,
        attachments: [LocalAttachmentItem]
    ) async -> MiniBiApiResult<String> {
        guard !attachments.isEmpty else {
            return .failure(message: "Vui lòng chọn ít nhất 1 ảnh hoặc tệp PDF hợp đồng.")
        }

        return await DirectEntryService.shared.uploadEntryDocumentAttachments(
            entryIdUuid: maNld,
            docType: DirectEntryContract.docTypeEmploymentContract,
            attachments: attachments,
            initialEntryVersion: nil
        )
    }

    public func proposeWorkerChange(
        maNld: String,
        changes: [String: String],
        reason: String
    ) async -> MiniBiApiResult<Bool> {
        if let rawPhone = changes["phone"] ?? changes["phone_number"] ?? changes["sdt"],
           rawPhone.contains("*") {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                    ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên.",
                httpStatus: 400,
                errorCode: "WORKER_PHONE_INVALID"
            )
        }
        let encoded = maNld.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? maNld
        let body: [String: Any] = [
            "changes": changes,
            "reason": reason
        ]
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/workers/\(encoded)/change-requests",
            jsonBody: body
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Gửi đề xuất chỉnh sửa thất bại.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(true, statusCode: response.statusCode)
    }

    public func directEditWorker(
        maNld: String,
        updates: [String: String]
    ) async -> MiniBiApiResult<WorkerItem> {
        if let rawPhone = updates["phone"] ?? updates["phone_number"] ?? updates["sdt"],
           rawPhone.contains("*") {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                    ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên.",
                httpStatus: 400,
                errorCode: "WORKER_PHONE_INVALID"
            )
        }
        let encoded = maNld.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? maNld
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/workers/\(encoded)/direct-edit",
            jsonBody: updates
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Cập nhật thông tin NLĐ thất bại.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let root = response.jsonObject ?? [:]
        let obj = (root["entry"] as? [String: Any])
            ?? (root["worker"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root
        return .success(Self.parseWorkerItem(obj), statusCode: response.statusCode)
    }

    public func exportWorkersExcel(scope: String = "", search: String = "", project: String = "") async -> MiniBiApiResult<URL> {
        let validScope = scope.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard MiniBiUser.canonicalWorkerDirectoryScopes.contains(validScope) else {
            return .failure(
                message: "Phạm vi này không hỗ trợ xuất danh sách người lao động.",
                httpStatus: 403,
                errorCode: "WORKER_EXPORT_SCOPE_DENIED"
            )
        }
        let cleanProject = project.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: [String: Any] = [
            "scope": validScope,
            "project_id": cleanProject.isEmpty ? NSNull() : cleanProject,
            "recruiter_id": NSNull(),
            "employment_status": NSNull(),
            "reason": NSNull()
        ]

        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/workers/export",
            jsonBody: body
        )
        guard response.isSuccess && !response.rawData.isEmpty else {
            return .failure(
                message: response.errorMessage ?? "Không thể xuất danh sách NLĐ.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let timestamp = Int64(Date().timeIntervalSince1970)
        let fileUrl = FileManager.default.temporaryDirectory.appendingPathComponent("danh-sach-nld-\(timestamp).xlsx")
        do {
            try response.rawData.write(to: fileUrl, options: .atomic)
            return .success(fileUrl, statusCode: response.statusCode)
        } catch {
            return .failure(message: "Không thể lưu tệp xuất Excel: \(error.localizedDescription)")
        }
    }

    // MARK: - Parsers

    /// Fail-closed parser for `allowed_worker_tabs`.
    /// Missing, wrong type, non-string element, unknown tab key, or duplicate element
    /// fails closed to `[]`.
    public static func parseAllowedWorkerTabs(_ raw: Any?) -> [String] {
        guard let raw, !(raw is NSNull), let rawArray = raw as? [Any] else {
            return []
        }
        var seen = Set<String>()
        var result: [String] = []
        for element in rawArray {
            guard let str = element as? String else {
                return []
            }
            let normalized = str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard MiniBiUser.canonicalWorkerTabs.contains(normalized) else {
                return []
            }
            if seen.contains(normalized) {
                return []
            }
            seen.insert(normalized)
            result.append(normalized)
        }
        return result
    }

    /// Parses `allowed_worker_tabs` from `/api/direct-entry/session` and verifies
    /// `actor.app_user_id == expectedAppUserId` before accepting. Fails closed to `[]`
    /// on any mismatch or malformed response.
    public static func parseDirectEntrySessionAllowedWorkerTabs(
        from root: [String: Any],
        expectedAppUserId: String
    ) -> [String] {
        let cleanExpected = expectedAppUserId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanExpected.isEmpty else {
            return []
        }
        let okFlag = (root["ok"] as? Bool) ?? ((root["ok"] as? NSNumber)?.boolValue ?? false)
        guard okFlag else {
            return []
        }
        guard let actorObj = root["actor"] as? [String: Any] else {
            return []
        }
        let sessionUserId = actorObj.optString("app_user_id").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sessionUserId.isEmpty,
              sessionUserId.caseInsensitiveCompare(cleanExpected) == .orderedSame else {
            return []
        }
        return parseAllowedWorkerTabs(actorObj["allowed_worker_tabs"])
    }

    public static func parseUser(
        _ obj: [String: Any],
        fallbackRoot: [String: Any]? = nil,
        fallbackIdentifier: String = ""
    ) -> MiniBiUser {
        let id = obj.optString("app_user_id", "id", "user_id", "username", defaultValue: fallbackIdentifier)
        let username = obj.optString("username", "login_id", "email", "app_user_id", "user_code", "code", defaultValue: fallbackIdentifier.isEmpty ? id : fallbackIdentifier)
        let rawDisplayName = obj.optString("display_name", "full_name", "name", defaultValue: username)
        let candidateRealNames: [String] = [
            obj.optString("full_name"),
            obj.optString("employee_display_name"),
            obj.optString("ho_ten"),
            obj.optString("employee_name"),
            obj.optString("name"),
            fallbackRoot?.optString("full_name", "employee_display_name", "ho_ten", "employee_name") ?? ""
        ]
        let fullName: String = {
            if !MiniBiUser.looksLikeLoginHandle(rawDisplayName, username: username) {
                return rawDisplayName
            }
            for candidate in candidateRealNames {
                let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && !MiniBiUser.looksLikeLoginHandle(trimmed, username: username) {
                    return trimmed
                }
            }
            return rawDisplayName
        }()
        let selfRecruiterSuggestion = obj.optNullableString("self_recruiter_suggestion")
            ?? fallbackRoot?.optNullableString("self_recruiter_suggestion")
            ?? (fallbackRoot?["actor"] as? [String: Any])?.optNullableString("self_recruiter_suggestion")

        var capabilities = obj.optStringArray("capabilities")
        if capabilities.isEmpty {
            capabilities = obj.optStringArray("permissions")
        }
        if capabilities.isEmpty, let rootPerms = fallbackRoot?.optStringArray("capabilities"), !rootPerms.isEmpty {
            capabilities = rootPerms
        }
        if capabilities.isEmpty, let rootPerms = fallbackRoot?.optStringArray("permissions"), !rootPerms.isEmpty {
            capabilities = rootPerms
        }

        // Extract `scopes` (`[{"kind": "all"|"team"|"own", "reference": ...}]` or string array)
        var parsedScopes = parseActorScopes(obj["scopes"])
        if parsedScopes.isEmpty {
            parsedScopes = parseActorScopes(fallbackRoot?["scopes"])
        }
        if parsedScopes.isEmpty, let rootActor = fallbackRoot?["actor"] as? [String: Any] {
            parsedScopes = parseActorScopes(rootActor["scopes"])
        }
        let rawScopeKinds = parsedScopes.map(\.kind)

        var effectiveReportReviewScopes = parseEffectiveReportReviewScopes(obj["effective_report_review_scopes"])
        if effectiveReportReviewScopes.isEmpty {
            effectiveReportReviewScopes = parseEffectiveReportReviewScopes(fallbackRoot?["effective_report_review_scopes"])
        }
        if effectiveReportReviewScopes.isEmpty, let rootActor = fallbackRoot?["actor"] as? [String: Any] {
            effectiveReportReviewScopes = parseEffectiveReportReviewScopes(rootActor["effective_report_review_scopes"])
        }

        // Fail-closed: only read canonical `allowed_worker_tabs`; never read `allowed_worker_scopes`
        // and never infer worker tabs from `scopes` or `capabilities`.
        let allowedWorkerTabs = parseAllowedWorkerTabs(obj["allowed_worker_tabs"])

        let derivedRole: String = {
            let explicit = obj.optString("role", "role_code")
            if !explicit.isEmpty { return explicit }
            if capabilities.contains("entry_admin") && rawScopeKinds.contains("all") {
                return "ADMIN"
            }
            if rawScopeKinds.contains("team") {
                return "TEAM_LEADER"
            }
            return "USER"
        }()

        let derivedRoleLabel: String = {
            let explicit = obj.optString("role_label", "role_name")
            if !explicit.isEmpty { return explicit }
            switch derivedRole {
            case "ADMIN": return "Quản trị viên"
            case "TEAM_LEADER": return "Quản lý nhóm"
            default: return "Nhân sự"
            }
        }()

        let email = obj.optString("email", defaultValue: fallbackIdentifier.contains("@") ? fallbackIdentifier : "")
        let phone = obj.optString("phone", "sdt")
        let teamName = obj.optString("team_name", "department", "unit_name")

        return MiniBiUser(
            id: id.isEmpty ? username : id,
            username: username,
            fullName: fullName,
            role: derivedRole,
            roleLabel: derivedRoleLabel,
            email: email,
            phone: phone,
            teamName: teamName,
            permissions: capabilities,
            allowedWorkerTabs: allowedWorkerTabs,
            selfRecruiterSuggestion: selfRecruiterSuggestion,
            scopes: parsedScopes,
            effectiveReportReviewScopes: effectiveReportReviewScopes,
            partnerAccount: Self.parsePartnerAccount(obj["partner_account"] ?? fallbackRoot?["partner_account"]),
            canManageWorkerReviewHolds: obj.optBool(
                "can_manage_worker_review_holds",
                defaultValue: fallbackRoot?.optBool("can_manage_worker_review_holds", defaultValue: false) ?? false
            )
        )
    }

    /// Parses `partner_account` dict from actor JSON into a `PartnerAccount` model.
    /// Returns `nil` gracefully when field is absent (HRP staff accounts).
    public static func parsePartnerAccount(_ raw: Any?) -> PartnerAccount? {
        guard let dict = raw as? [String: Any], !(raw is NSNull) else { return nil }
        let kind = dict.optString("partner_kind")
        let code = dict.optString("partner_code")
        guard !kind.isEmpty, !code.isEmpty else { return nil }
        return PartnerAccount(
            partnerKind: kind,
            partnerCode: code,
            accountState: dict.optString("account_state", defaultValue: "ACTIVE"),
            mustChangePassword: dict["must_change_password"] as? Bool ?? false
        )
    }

    public static func parseEffectiveReportReviewScopes(_ raw: Any?) -> [String] {
        guard let raw, !(raw is NSNull) else { return [] }
        var seen = Set<String>()
        var result: [String] = []

        func appendScope(_ value: String?) {
            let clean = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !clean.isEmpty else { return }
            let key = clean.lowercased()
            guard !seen.contains(key) else { return }
            seen.insert(key)
            result.append(clean)
        }

        if let strings = raw as? [String] {
            for item in strings {
                appendScope(item)
            }
        } else if let dicts = raw as? [[String: Any]] {
            for d in dicts {
                appendScope(d.optNullableString("scope", "kind", "team_id", "id"))
            }
        } else if let arr = raw as? [Any] {
            for elem in arr {
                if let str = elem as? String {
                    appendScope(str)
                } else if let d = elem as? [String: Any] {
                    appendScope(d.optNullableString("scope", "kind", "team_id", "id"))
                }
            }
        }
        return result
    }

    public static func parseActorScopes(_ raw: Any?) -> [ActorScopeGrant] {
        guard let raw, !(raw is NSNull) else { return [] }
        var seen = Set<String>()
        var grants: [ActorScopeGrant] = []

        func appendGrant(kind: String, reference: String?) {
            let cleanKind = kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !cleanKind.isEmpty else { return }
            let cleanRef = reference?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let dedupKey = "\(cleanKind)|\(cleanRef.lowercased())"
            guard !seen.contains(dedupKey) else { return }
            seen.insert(dedupKey)
            grants.append(ActorScopeGrant(kind: cleanKind, reference: cleanRef.isEmpty ? nil : cleanRef))
        }

        if let dicts = raw as? [[String: Any]] {
            for s in dicts {
                let kind = s.optString("kind", "scope", "type")
                let ref = s.optNullableString("reference", "ref", "team_id", "id", "value")
                appendGrant(kind: kind, reference: ref)
            }
        } else if let arr = raw as? [Any] {
            for elem in arr {
                if let s = elem as? [String: Any] {
                    let kind = s.optString("kind", "scope", "type")
                    let ref = s.optNullableString("reference", "ref", "team_id", "id", "value")
                    appendGrant(kind: kind, reference: ref)
                } else if let str = elem as? String {
                    appendGrant(kind: str, reference: nil)
                }
            }
        }
        return grants
    }

    private static func extractProvidedFieldValue(_ dict: [String: Any]?, _ keys: String...) -> String {
        guard let dict else { return "" }
        for key in keys {
            guard let raw = dict[key], !(raw is NSNull) else { continue }
            if let s = raw as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && trimmed.lowercased() != "null" { return trimmed }
            } else if let n = raw as? NSNumber {
                return n.stringValue
            } else if let nested = raw as? [String: Any] {
                let val = nested.optString("value", "display", "label", "status", "name")
                if !val.isEmpty && val.lowercased() != "null" { return val }
            }
        }
        return ""
    }

    private static func parseOptionalBool(_ dict: [String: Any], _ keys: String...) -> Bool? {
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

    public static func parseWorkerItem(_ obj: [String: Any]) -> WorkerItem {
        let empStatusDict = obj["employment_status"] as? [String: Any]
        let employmentStatusRaw = (empStatusDict?.optString("status", "code") ?? obj.optString("employment_status", "employment_status_code", "employmentStatusCode", "trang_thai", "status")).uppercased()
        let trangThaiDisplay: String = {
            switch employmentStatusRaw {
            case "ON": return "Đang làm việc"
            case "OFF": return "Nghỉ việc"
            case "UNCONFIRMED": return "Đang chờ việc"
            default:
                let raw = obj.optString("trang_thai", "status")
                return raw.isEmpty ? "Đang làm việc" : raw
            }
        }()

        let workerDetailsObj = (obj["worker_details"] as? [String: Any])
            ?? (obj["worker"] as? [String: Any])
        let paymentObj = (obj["payment"] as? [String: Any]) ?? (workerDetailsObj?["payment"] as? [String: Any])
        let piiObj = obj["pii"] as? [String: Any]
        let projectObj = obj["project"] as? [String: Any]
        let recruiterObj = obj["recruiter"] as? [String: Any]
        let managerObj = obj["manager"] as? [String: Any]

        let rawEmployeeCode = obj.optString("employee_code", "ma_nld", "worker_code")
        let cleanEmployeeCode = WorkerItem.isUuidLike(rawEmployeeCode) ? "" : rawEmployeeCode
        let explicitEntryId = obj.optString("entry_id", "worker_entry_id", "id")
        let entryId = explicitEntryId.ifEmpty(obj.optString("employee_code", "ma_nld", "worker_code"))
        let entryVersion = obj.optInt("entry_version", "version", defaultValue: 1)

        let projectId = projectObj?.optString("project_id", "id") ?? obj.optString("project_id")
        let recruiterId = recruiterObj?.optString("recruiter_id", "id") ?? obj.optString("recruiter_id")
        let laborTypeKey = obj.optString("labor_type", "labor_type_key")
        let catalog = DirectEntryService.shared.lastLoadedCatalog

        let rawProjectName = projectObj?.optString("display", "display_name", "name", "project_id")
            ?? obj.optString("project_display", "du_an", "project_name", "project", "project_id")
        let projectName: String = {
            if (rawProjectName.isEmpty || rawProjectName == projectId),
               let matchedProj = catalog.catalogProjects.first(where: { $0.projectId.caseInsensitiveCompare(projectId) == .orderedSame }) {
                return matchedProj.displayName
            }
            return rawProjectName
        }()

        let rawRecruiterName = recruiterObj?.optString("display", "display_name", "name")
            ?? obj.optString("recruiter_display", "nguoi_tuyen", "recruiter_name", "recruiter")
        let recruiterName: String = {
            if !rawRecruiterName.isEmpty && !WorkerItem.isUuidLike(rawRecruiterName) {
                return rawRecruiterName
            }
            if !recruiterId.isEmpty,
               let matchedRec = catalog.catalogRecruiters.first(where: { $0.recruiterId.caseInsensitiveCompare(recruiterId) == .orderedSame }) {
                return matchedRec.displayName
            }
            return ""
        }()

        let managerName = managerObj?.optString("display", "display_name", "name", "manager_id")
            ?? obj.optString("quan_ly", "manager_name", "manager")
        let cleanManagerName = WorkerItem.isUuidLike(managerName) ? "" : managerName

        let displayName = Self.extractProvidedFieldValue(workerDetailsObj, "display_name", "ho_ten", "full_name", "name")
            .ifEmpty(obj.optString("display_name", "ho_ten", "full_name", "name"))

        let phone = Self.extractProvidedFieldValue(workerDetailsObj, "phone", "phone_number", "sdt")
            .ifEmpty(obj.optString("phone_number", "sdt", "so_dien_thoai", "phone"))
        let cccd = Self.extractProvidedFieldValue(workerDetailsObj, "national_id", "so_cccd", "cccd")
            .ifEmpty(piiObj?.optString("national_id", "so_cccd") ?? obj.optString("national_id", "so_cccd", "cccd", "id_number"))
        let birthDate = Self.extractProvidedFieldValue(workerDetailsObj, "date_of_birth", "birth_date", "ngay_sinh")
            .ifEmpty(piiObj?.optString("birth_date", "ngay_sinh") ?? obj.optString("birth_date", "ngay_sinh", "dob"))
        let rawGender = Self.extractProvidedFieldValue(workerDetailsObj, "gender", "gioi_tinh")
            .ifEmpty(obj.optString("gioi_tinh", "gender"))
        let genderDisplay: String = {
            switch rawGender.lowercased() {
            case "male", "nam": return "Nam"
            case "female", "nu", "nữ": return "Nữ"
            default: return rawGender
            }
        }()
        let address = Self.extractProvidedFieldValue(workerDetailsObj, "address", "permanent_address", "que_quan")
            .ifEmpty(piiObj?.optString("permanent_address", "que_quan") ?? obj.optString("permanent_address", "que_quan", "dia_chi", "hometown"))
        let issueDate = Self.extractProvidedFieldValue(workerDetailsObj, "national_id_issued_at", "id_issue_date", "ngay_cap")
            .ifEmpty(piiObj?.optString("id_issue_date", "ngay_cap") ?? obj.optString("id_issue_date", "ngay_cap", "issue_date"))
        let issuePlace = Self.extractProvidedFieldValue(workerDetailsObj, "national_id_issued_place", "noi_cap_cccd", "id_issue_place", "noi_cap")
            .ifEmpty(piiObj?.optString("national_id_issued_place", "noi_cap_cccd", "id_issue_place") ?? obj.optString("national_id_issued_place", "noi_cap_cccd", "id_issue_place", "noi_cap"))

        let accountNumber = Self.extractProvidedFieldValue(paymentObj, "account_number", "so_tai_khoan")
            .ifEmpty(obj.optString("account_number", "so_tai_khoan", "stk", "bank_account"))
        let bankName = Self.extractProvidedFieldValue(paymentObj, "bank_display", "bank_name", "bank_id", "ngan_hang")
            .ifEmpty(obj.optString("bank_id", "ngan_hang", "bank_name"))
        let accountHolder = Self.extractProvidedFieldValue(paymentObj, "account_holder_name", "chu_tai_khoan")
            .ifEmpty(obj.optString("account_holder_name", "chu_tai_khoan", "bank_holder"))

        var contractUrl = obj.optNullableString("contract_file_url", "hop_dong_url", "contract_file")
        var frontUrl = obj.optNullableString("cccd_front_url", "mat_truoc_cccd_url")
        var backUrl = obj.optNullableString("cccd_back_url", "mat_sau_cccd_url")
        for doc in obj.optObjectArray("documents") {
            let docType = doc.optString("doc_type", "type", "document_type").uppercased()
            let docId = doc.optString("document_id", "doc_id", "id")
            let url = doc.optNullableString("download_url", "file_url", "url", "file_name")
                ?? (!entryId.isEmpty && !docId.isEmpty ? "/api/direct-entry/entries/\(entryId)/documents/\(docId)/download" : nil)
            if let url {
                if docType == "CCCD_FRONT" && frontUrl == nil { frontUrl = url }
                else if docType == "CCCD_BACK" && backUrl == nil { backUrl = url }
                else if (docType == "EMPLOYMENT_CONTRACT" || docType == "SAFETY_CARD") && contractUrl == nil { contractUrl = url }
            }
        }

        let offDate = empStatusDict?.optString("effective_date") ?? obj.optString("employment_effective_date")
        let allowedActionsObj = obj["allowed_actions"] as? [String: Any]
        let canView = allowedActionsObj?.optBool("view", defaultValue: true) ?? true
        let canProposeChange = allowedActionsObj?.optBool("propose_change", defaultValue: false) ?? false
        let canDirectEdit = allowedActionsObj?.optBool("direct_edit", "privileged_edit", defaultValue: false)
            ?? obj.optBool("can_direct_edit", defaultValue: false)
        let isProjectManager = obj.optBool("is_project_manager", defaultValue: false)
        let cleanStatusCode = ["ON", "OFF", "UNCONFIRMED"].contains(employmentStatusRaw) ? employmentStatusRaw : "ON"

        let rawLaborTypeDisplay = obj.optString("labor_type_display", "labor_type", "nganh_nghe", "job_title")
        let laborTypeDisplay: String = {
            if rawLaborTypeDisplay.lowercased() == "thoi_vu" { return "Thời vụ" }
            if rawLaborTypeDisplay.lowercased() == "chinh_thuc" { return "Chính thức" }
            return rawLaborTypeDisplay
        }()
        let teamObj = (obj["team"] as? [String: Any]) ?? (recruiterObj?["team"] as? [String: Any])
        let teamId = teamObj?.optString("team_id", "id", "code")
            ?? recruiterObj?.optString("team_id", "team_code")
            ?? obj.optString("team_id", "team_code")
        let teamDisplay = teamObj?.optString("display", "display_name", "name")
            ?? recruiterObj?.optString("team_display_name", "team_display")
            ?? obj.optString("nhom", "team_name", "team_display")
        let providerType = (recruiterObj?.optString("provider_type", "providerType") ?? "")
            .ifEmpty(obj.optString("provider_type", "providerType", "nguon_tuyen"))
        let collaboratorObj = obj["collaborator"] as? [String: Any]
        let rawCollaboratorId = obj.optNullableString("collaborator_id", "collaboratorId")
            ?? collaboratorObj?.optNullableString("collaborator_id", "id")
        let collaboratorId: String? = {
            guard let cid = rawCollaboratorId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !cid.isEmpty,
                  cid != "__system_vendor__" else {
                return nil
            }
            return cid
        }()
        let rawCollaboratorDisplay = obj.optNullableString("collaborator_display_name", "collaboratorDisplayName", "collaborator_name")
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

        let phoneFieldObj = workerDetailsObj?["phone"] as? [String: Any]
        let rawPhoneMaskedFlag = obj.optBool("phone_masked", "phoneMasked", defaultValue: false)
            || (workerDetailsObj?.optBool("phone_masked", "phoneMasked", defaultValue: false) ?? false)
            || (phoneFieldObj?.optBool("phone_masked", "masked", defaultValue: false) ?? false)
        let phoneMasked = HrpMaskedPhone.isMasked(phone, phoneMaskedFlag: rawPhoneMaskedFlag)

        let assignmentKind = obj.optNullableString("assignment_kind")
        let loanHomeEntryId = obj.optNullableString("loan_home_entry_id")
        let loanHomeProjectName = obj.optNullableString("loan_home_project_name")
        let countsForRecruitmentKpi = Self.parseOptionalBool(obj, "counts_for_recruitment_kpi")
        let activeLoanOutProjectName = obj.optNullableString("active_loan_out_project_name")
        let pendingLoanTargetEntryId = obj.optNullableString("pending_loan_target_entry_id")
        let pendingLoanTargetProjectName = obj.optNullableString("pending_loan_target_project_name")

        return WorkerItem(
            entryId: explicitEntryId,
            maNld: entryId,
            employeeCode: cleanEmployeeCode,
            entryVersion: entryVersion,
            hoTen: displayName,
            duAn: projectName,
            quanLy: cleanManagerName,
            nguoiTuyen: recruiterName,
            ngayVaoLam: obj.optString("first_work_date", "ngay_vao_lam", "start_date"),
            ngayNghiViec: obj.optString("ngay_nghi_viec", "resign_date", "off_date").ifEmpty(employmentStatusRaw == "OFF" ? offDate : ""),
            trangThai: trangThaiDisplay,
            sdt: phone,
            soCccd: cccd,
            ngaySinh: birthDate,
            gioiTinh: genderDisplay,
            queQuan: address,
            ngayCap: issueDate,
            noiCapCccd: issuePlace,
            nganhNghe: laborTypeDisplay,
            nhom: teamDisplay,
            soTaiKhoan: accountNumber,
            nganHang: bankName,
            chuTaiKhoan: accountHolder,
            ghiChu: Self.extractProvidedFieldValue(workerDetailsObj, "note", "ghi_chu").ifEmpty(obj.optString("note", "ghi_chu")),
            lyDoNghi: obj.optString("ly_do_nghi", "resign_reason", "leave_reason"),
            phanLoaiNghi: obj.optString("phan_loai_nghi", "resign_category", "leave_reason_category"),
            contractFileUrl: contractUrl,
            cccdFrontUrl: frontUrl,
            cccdBackUrl: backUrl,
            uploaderCode: cleanEmployeeCode.ifEmpty(obj.optString("uploader_code", "created_by")),
            canView: canView,
            canProposeChange: canProposeChange,
            canDirectEdit: canDirectEdit,
            isProjectManager: isProjectManager,
            projectId: projectId,
            recruiterId: recruiterId,
            laborTypeKey: laborTypeKey,
            employmentStatusCode: cleanStatusCode,
            employmentEffectiveDate: offDate,
            teamId: teamId,
            providerType: providerType,
            collaboratorId: collaboratorId,
            collaboratorDisplayName: collaboratorDisplayName,
            workerId: obj.optNullableString("worker_id"),
            workerCode: obj.optNullableString("worker_code"),
            workerProfileVersion: obj.optNullableInt("worker_profile_version"),
            intakeConfirmationStatus: obj.optNullableString("intake_confirmation_status"),
            intakeConfirmedAt: obj.optNullableString("intake_confirmed_at"),
            transferSourceEntryId: obj.optNullableString("transfer_source_entry_id"),
            inheritedFromEntryId: obj.optNullableString("inherited_from_entry_id"),
            phoneMasked: phoneMasked,
            assignmentKind: assignmentKind,
            loanHomeEntryId: loanHomeEntryId,
            loanHomeProjectName: loanHomeProjectName,
            countsForRecruitmentKpi: countsForRecruitmentKpi,
            activeLoanOutProjectName: activeLoanOutProjectName,
            pendingLoanTargetEntryId: pendingLoanTargetEntryId,
            pendingLoanTargetProjectName: pendingLoanTargetProjectName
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
