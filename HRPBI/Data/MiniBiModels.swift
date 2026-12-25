import Foundation

// MARK: - Environment Variants & Versioning (`HRP BI` vs `HRP BI 2`)
// Mirrors Android's `release` and `debug` buildTypes in `app/build.gradle.kts`

public enum AppEnvironmentVariant: String, CaseIterable, Equatable, Sendable {
    case release = "release"
    case staging = "staging"
}

public struct AppEnvironmentConfig: Equatable, Sendable {
    public let variant: AppEnvironmentVariant
    public let appBrandTitle: String
    public let appBrandBadgeText: String
    public let defaultBaseUrl: String
    public let bundleIdentifier: String
    public let enforceHttps: Bool
    public let marketingVersion: String
    public let buildNumber: String

    public var isStaging: Bool { variant == .staging }

    public init(
        variant: AppEnvironmentVariant,
        appBrandTitle: String,
        appBrandBadgeText: String,
        defaultBaseUrl: String,
        bundleIdentifier: String,
        enforceHttps: Bool,
        marketingVersion: String,
        buildNumber: String
    ) {
        self.variant = variant
        self.appBrandTitle = appBrandTitle
        self.appBrandBadgeText = appBrandBadgeText
        self.defaultBaseUrl = defaultBaseUrl
        self.bundleIdentifier = bundleIdentifier
        self.enforceHttps = enforceHttps
        self.marketingVersion = marketingVersion
        self.buildNumber = buildNumber
    }

    public static func forVariant(
        _ variant: AppEnvironmentVariant,
        marketingVersion: String = "1.0.5.30102026",
        buildNumber: String = "38"
    ) -> AppEnvironmentConfig {
        switch variant {
        case .release:
            return AppEnvironmentConfig(
                variant: .release,
                appBrandTitle: "HRP BI",
                appBrandBadgeText: "BI",
                defaultBaseUrl: "https://bi.hrpartner.vn",
                bundleIdentifier: "com.aistudio.minibi.hrpbia",
                enforceHttps: true,
                marketingVersion: marketingVersion,
                buildNumber: buildNumber
            )
        case .staging:
            return AppEnvironmentConfig(
                variant: .staging,
                appBrandTitle: "HRP BI 2",
                appBrandBadgeText: "BI2",
                defaultBaseUrl: "https://bi.hrpvietnam.com",
                bundleIdentifier: "com.aistudio.minibi.hrpbia.bi2",
                enforceHttps: false,
                marketingVersion: marketingVersion,
                buildNumber: buildNumber
            )
        }
    }

    public static var current: AppEnvironmentConfig {
        fromBundle(.main)
    }

    public static func fromBundle(_ bundle: Bundle) -> AppEnvironmentConfig {
        #if BI2_STAGING
        let compiledStaging = true
        #else
        let compiledStaging = false
        #endif

        #if UAT_DIAGNOSTICS
        let uatDiagnosticsCompiled = true
        #else
        let uatDiagnosticsCompiled = false
        #endif

        return fromInfoDictionary(
            bundle.infoDictionary ?? [:],
            bundleIdentifier: bundle.bundleIdentifier ?? "",
            compiledStaging: compiledStaging,
            uatDiagnosticsCompiled: uatDiagnosticsCompiled
        )
    }

    public static func fromInfoDictionary(
        _ info: [String: Any],
        bundleIdentifier: String = "",
        compiledStaging: Bool = false,
        uatDiagnosticsCompiled: Bool = false
    ) -> AppEnvironmentConfig {
        let displayVer = (info["APP_DISPLAY_VERSION"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let marketing = (info["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let build = (info["CFBundleVersion"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedMarketing = (displayVer?.isEmpty == false)
            ? displayVer!
            : ((marketing?.isEmpty == false) ? marketing! : "1.0.5.30102026")
        let resolvedBuild = (build?.isEmpty == false) ? build! : "38"

        let rawBundleId = !bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? bundleIdentifier
            : ((info["CFBundleIdentifier"] as? String) ?? "")
        let bundleId = rawBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = (info["APP_DISPLAY_NAME"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let badge = (info["BRAND_BADGE_LABEL"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawHost = (info["DEFAULT_SERVER_HOST"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let normalizedHost: String = {
            var h = rawHost
            if h.lowercased().hasPrefix("https://") {
                h = String(h.dropFirst("https://".count))
            } else if h.lowercased().hasPrefix("http://") {
                h = String(h.dropFirst("http://".count))
            }
            while h.hasSuffix("/") {
                h.removeLast()
            }
            return h
        }()

        if uatDiagnosticsCompiled || ["bi.hrpvietnam.vn", "bi.x-ai.click"].contains(normalizedHost.lowercased()) {
            let resolvedHost = normalizedHost.isEmpty ? "bi.x-ai.click" : normalizedHost
            return AppEnvironmentConfig(
                variant: .staging,
                appBrandTitle: displayName.isEmpty ? "HRP BI UAT" : displayName,
                appBrandBadgeText: badge.isEmpty ? "UAT" : badge,
                defaultBaseUrl: "https://\(resolvedHost)",
                bundleIdentifier: bundleId.isEmpty ? "com.aistudio.minibi.hrpbia" : bundleId,
                enforceHttps: true,
                marketingVersion: resolvedMarketing,
                buildNumber: resolvedBuild
            )
        }

        let isStaging = compiledStaging
            || bundleId.hasSuffix(".bi2")
            || badge.uppercased() == "BI2"
            || normalizedHost.lowercased().hasPrefix("bi2.")
            || normalizedHost.lowercased() == "bi.hrpvietnam.com"

        return forVariant(
            isStaging ? .staging : .release,
            marketingVersion: resolvedMarketing,
            buildNumber: resolvedBuild
        )
    }
}

// MARK: - Generic API Result Envelope

public enum MiniBiApiResult<T> {
    case success(T, statusCode: Int = 200)
    case failure(
        message: String,
        httpStatus: Int? = nil,
        errorCode: String? = nil,
        rawBody: String? = nil
    )

    public var isCancelledRequest: Bool {
        if case let .failure(_, _, errorCode, _) = self {
            return errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "REQUEST_CANCELLED"
        }
        return false
    }
}

// MARK: - Auth & Session Models

public enum SavedLoginAccountKind: String, Codable, Equatable, Sendable, CaseIterable {
    case hrp = "hrp"
    case partner = "partner"
}

public struct SavedLoginAccount: Codable, Equatable, Identifiable, Sendable {
    public var id: String { "\(accountKind.rawValue)::\(identifier.lowercased())" }
    public let identifier: String
    public let password: String
    public let displayName: String
    public let role: String
    public let updatedAtEpochMs: Int64
    public let accountKind: SavedLoginAccountKind
    internal let hasExplicitAccountKind: Bool

    private enum CodingKeys: String, CodingKey {
        case identifier
        case password
        case displayName
        case role
        case updatedAtEpochMs
        case accountKind
    }

    public init(
        identifier: String,
        password: String,
        displayName: String = "",
        role: String = "",
        updatedAtEpochMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        accountKind: SavedLoginAccountKind = .hrp,
        hasExplicitAccountKind: Bool = true
    ) {
        self.identifier = identifier
        self.password = password
        self.displayName = displayName.isEmpty ? identifier : displayName
        self.role = role
        self.updatedAtEpochMs = updatedAtEpochMs
        self.accountKind = accountKind
        self.hasExplicitAccountKind = hasExplicitAccountKind
    }

    public static func == (lhs: SavedLoginAccount, rhs: SavedLoginAccount) -> Bool {
        lhs.identifier == rhs.identifier
            && lhs.password == rhs.password
            && lhs.displayName == rhs.displayName
            && lhs.role == rhs.role
            && lhs.updatedAtEpochMs == rhs.updatedAtEpochMs
            && lhs.accountKind == rhs.accountKind
    }

    public static func inferLegacyAccountKind(role: String) -> SavedLoginAccountKind {
        let normalizedRole = role
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .uppercased()
        let partnerTokens = ["VENDOR", "COLLABORATOR", "PARTNER", "CTV", "DOI TAC"]
        if partnerTokens.contains(where: { normalizedRole.contains($0) }) {
            return .partner
        }
        return .hrp
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let identifier = try container.decode(String.self, forKey: .identifier)
        let password = try container.decode(String.self, forKey: .password)
        let displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        let role = try container.decodeIfPresent(String.self, forKey: .role) ?? ""
        let updatedAtEpochMs = try container.decodeIfPresent(Int64.self, forKey: .updatedAtEpochMs)
            ?? Int64(Date().timeIntervalSince1970 * 1000)
        let explicitKind = try container.decodeIfPresent(SavedLoginAccountKind.self, forKey: .accountKind)
        self.init(
            identifier: identifier,
            password: password,
            displayName: displayName,
            role: role,
            updatedAtEpochMs: updatedAtEpochMs,
            accountKind: explicitKind ?? Self.inferLegacyAccountKind(role: role),
            hasExplicitAccountKind: explicitKind != nil
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(identifier, forKey: .identifier)
        try container.encode(password, forKey: .password)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(role, forKey: .role)
        try container.encode(updatedAtEpochMs, forKey: .updatedAtEpochMs)
        if hasExplicitAccountKind {
            try container.encode(accountKind, forKey: .accountKind)
        }
    }
}

public struct ActorScopeGrant: Codable, Equatable, Sendable {
    public let kind: String
    public let reference: String?

    public init(kind: String, reference: String? = nil) {
        self.kind = kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanRef = reference?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.reference = cleanRef.isEmpty ? nil : cleanRef
    }
}

// MARK: - Partner Account (Vendor / CTV)

/// Represents the partner sub-account attached to a Vendor or CTV login session.
/// Present in `actor.partner_account` from `/api/auth/login` or `/api/auth/session`.
public struct PartnerAccount: Codable, Equatable, Sendable {
    public let partnerKind: String   // "VENDOR" | "COLLABORATOR"
    public let partnerCode: String
    public let accountState: String  // "ACTIVE" | "PENDING"
    public let mustChangePassword: Bool

    public var isVendor: Bool { partnerKind == "VENDOR" }
    public var isCollaborator: Bool { partnerKind == "COLLABORATOR" }

    private enum CodingKeys: String, CodingKey {
        case partnerKind = "partner_kind"
        case partnerCode = "partner_code"
        case accountState = "account_state"
        case mustChangePassword = "must_change_password"
    }

    public init(partnerKind: String, partnerCode: String, accountState: String, mustChangePassword: Bool) {
        self.partnerKind = partnerKind
        self.partnerCode = partnerCode
        self.accountState = accountState
        self.mustChangePassword = mustChangePassword
    }
}

public struct MiniBiUser: Codable, Equatable, Identifiable, Sendable {
    public static let canonicalWorkerTabs: [String] = [
        "managed",
        "recruited",
        "team",
        "uploader",
        "all"
    ]

    public static let canonicalWorkerDirectoryScopes: [String] = [
        "managed",
        "recruited",
        "team",
        "all"
    ]

    public let id: String
    public let username: String
    public var fullName: String
    public let role: String
    public let roleLabel: String
    public let email: String
    public let phone: String
    public let teamName: String
    public var permissions: [String]
    public var allowedWorkerTabs: [String]
    public var selfRecruiterSuggestion: String?
    public var scopes: [ActorScopeGrant]
    public var effectiveReportReviewScopes: [String]
    /// Non-nil for Vendor / CTV partner accounts; nil for all HRP staff accounts.
    public var partnerAccount: PartnerAccount?
    public var canManageWorkerReviewHolds: Bool

    public var isPartner: Bool { partnerAccount != nil }
    public var isVendorPartner: Bool { partnerAccount?.isVendor ?? false }
    public var isCollaboratorPartner: Bool { partnerAccount?.isCollaborator ?? false }

    public var topBarDisplayName: String {
        let cleanFullName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanFullName.isEmpty {
            return cleanFullName
        }
        if let partnerCode = partnerAccount?.partnerCode.trimmingCharacters(in: .whitespacesAndNewlines),
           !partnerCode.isEmpty {
            return partnerCode
        }
        return username
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case username
        case fullName
        case role
        case roleLabel
        case email
        case phone
        case teamName
        case permissions
        case allowedWorkerTabs
        case selfRecruiterSuggestion
        case scopes
        case effectiveReportReviewScopes
        case partnerAccount
        case canManageWorkerReviewHolds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.username = try container.decode(String.self, forKey: .username)
        self.fullName = try container.decode(String.self, forKey: .fullName)
        self.role = try container.decodeIfPresent(String.self, forKey: .role) ?? "USER"
        self.roleLabel = try container.decodeIfPresent(String.self, forKey: .roleLabel) ?? "Nhân sự"
        self.email = try container.decodeIfPresent(String.self, forKey: .email) ?? ""
        self.phone = try container.decodeIfPresent(String.self, forKey: .phone) ?? ""
        self.teamName = try container.decodeIfPresent(String.self, forKey: .teamName) ?? ""
        self.permissions = try container.decodeIfPresent([String].self, forKey: .permissions) ?? []
        let rawTabs = try container.decodeIfPresent([String].self, forKey: .allowedWorkerTabs) ?? []
        self.allowedWorkerTabs = Self.sanitizeAllowedWorkerTabs(rawTabs)
        self.selfRecruiterSuggestion = try container.decodeIfPresent(String.self, forKey: .selfRecruiterSuggestion)
        self.scopes = try container.decodeIfPresent([ActorScopeGrant].self, forKey: .scopes) ?? []
        self.effectiveReportReviewScopes = try container.decodeIfPresent([String].self, forKey: .effectiveReportReviewScopes) ?? []
        self.partnerAccount = try container.decodeIfPresent(PartnerAccount.self, forKey: .partnerAccount)
        self.canManageWorkerReviewHolds = try container.decodeIfPresent(Bool.self, forKey: .canManageWorkerReviewHolds) ?? false
    }

    public static func looksLikeLoginHandle(_ text: String, username: String = "") -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return true
        }
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanUsername.isEmpty && trimmed.caseInsensitiveCompare(cleanUsername) == .orderedSame {
            return true
        }
        if trimmed.contains("@") {
            return true
        }
        if trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil {
            let allowedHandleScalars = CharacterSet(
                charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-"
            )
            if trimmed.unicodeScalars.allSatisfy({ allowedHandleScalars.contains($0) }) {
                return true
            }
        }
        return false
    }

    public var allowedWorkerScopes: [String] {
        get { allowedWorkerTabs }
        set { allowedWorkerTabs = Self.sanitizeAllowedWorkerTabs(newValue) }
    }

    public var safeAllowedWorkerTabs: [String] {
        Self.sanitizeAllowedWorkerTabs(allowedWorkerTabs)
    }

    /// Canonical worker directory scopes granted to this actor (excludes `"uploader"`).
    public var safeAllowedWorkerDirectoryScopes: [String] {
        safeAllowedWorkerTabs.filter { Self.canonicalWorkerDirectoryScopes.contains($0) }
    }

    public func hasScopeKind(_ kind: String) -> Bool {
        let target = kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !target.isEmpty else { return false }
        if scopes.contains(where: { $0.kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == target }) {
            return true
        }
        switch target {
        case "all":
            return safeAllowedWorkerTabs.contains("all")
        case "team":
            return safeAllowedWorkerTabs.contains("team")
        case "own":
            return safeAllowedWorkerTabs.contains("managed") || safeAllowedWorkerTabs.contains("recruited")
        default:
            return safeAllowedWorkerTabs.contains(target)
        }
    }

    public func scopeReferences(forKind kind: String) -> [String] {
        let target = kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !target.isEmpty else { return [] }
        var seen = Set<String>()
        var refs: [String] = []
        for s in scopes where s.kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == target {
            if let ref = s.reference?.trimmingCharacters(in: .whitespacesAndNewlines), !ref.isEmpty {
                let lower = ref.lowercased()
                if !seen.contains(lower) {
                    seen.insert(lower)
                    refs.append(ref)
                }
            }
        }
        return refs
    }

    public func hasCapability(_ capability: String) -> Bool {
        let target = capability.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !target.isEmpty else { return false }
        return permissions.contains {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == target
        }
    }

    /// Server contract for `GET /api/direct-entry/catalog`: `entry_create || entry_own || entry_direct_edit`.
    public var canLoadDirectEntryCatalog: Bool {
        hasCapability("entry_create") || hasCapability("entry_own") || hasCapability("entry_direct_edit")
    }

    /// Only show/allow entering the New Worker Entry ("Cấp mới") screen when `entry_create && submission_create`.
    public var canAccessNewWorkerEntry: Bool {
        hasCapability("entry_create") && hasCapability("submission_create")
    }

    public var canViewWorkReportReviewQueue: Bool {
        hasCapability("report_review") || !effectiveReportReviewScopes.isEmpty
    }

    public var canViewWorkReportAnalytics: Bool {
        hasCapability("report_analytics_view")
    }

    public var canAccessDashboard: Bool {
        hasCapability("entry_own")
            || hasCapability("entry_team")
            || hasCapability("entry_admin")
            || hasCapability("report_view")
            || hasCapability("report_analytics_view")
    }

    /// Server PM salary-advance predicate requires an active project manager assignment
    /// (`managed_projects` with `is_active_assignment=true`), which is necessary for `"managed"`
    /// to be present in `allowed_worker_tabs`. Note: `"managed"` is a necessary condition
    /// (since full_admin/BoD also have `"managed"`), not a sufficient condition for PM salary
    /// advance — `GET /api/salary-advance/context` remains the authoritative server check when
    /// entering the Workers screen for actors with `"managed"`.
    public var canAttemptPmSalaryAdvanceContext: Bool {
        safeAllowedWorkerTabs.contains("managed")
    }

    public static func sanitizeAllowedWorkerTabs(_ rawTabs: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in rawTabs {
            let clean = item.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard canonicalWorkerTabs.contains(clean), !seen.contains(clean) else { continue }
            seen.insert(clean)
            result.append(clean)
        }
        return result
    }

    public init(
        id: String,
        username: String,
        fullName: String,
        role: String = "USER",
        roleLabel: String = "Nhân sự",
        email: String = "",
        phone: String = "",
        teamName: String = "",
        permissions: [String] = [],
        allowedWorkerTabs: [String]? = nil,
        allowedWorkerScopes: [String] = [],
        selfRecruiterSuggestion: String? = nil,
        scopes: [ActorScopeGrant] = [],
        effectiveReportReviewScopes: [String] = [],
        partnerAccount: PartnerAccount? = nil,
        canManageWorkerReviewHolds: Bool = false
    ) {
        self.id = id
        self.username = username
        self.fullName = fullName
        self.role = role
        self.roleLabel = roleLabel
        self.email = email
        self.phone = phone
        self.teamName = teamName
        self.permissions = permissions
        self.allowedWorkerTabs = Self.sanitizeAllowedWorkerTabs(allowedWorkerTabs ?? allowedWorkerScopes)
        let cleanSuggestion = selfRecruiterSuggestion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.selfRecruiterSuggestion = cleanSuggestion.isEmpty ? nil : cleanSuggestion
        self.scopes = scopes
        self.effectiveReportReviewScopes = effectiveReportReviewScopes
        self.partnerAccount = partnerAccount
        self.canManageWorkerReviewHolds = canManageWorkerReviewHolds
    }
}

// MARK: - Navigation & Tab Enums

public typealias MainDestination = MiniBiNavDestination

public enum BottomNavSlot: Identifiable, Hashable, Equatable, Sendable {
    case destination(MiniBiNavDestination)
    case more

    public var id: String {
        switch self {
        case .destination(let dest):
            return "dest_\(dest.rawValue)"
        case .more:
            return "more"
        }
    }
}

public enum MiniBiNavDestination: String, CaseIterable, Identifiable, Equatable, Sendable {
    case dashboard = "dashboard"
    case crm = "crm"
    case workReports = "work_reports"
    case attendance = "attendance"
    case workers = "workers"
    case recruitment = "recruitment"
    case newEntry = "new_entry"
    /// Partner Portal — legacy case retained for source compatibility; Partner login is closed in v1.1.7
    case partnerPortal = "partner_portal"

    public static let mainMenuDestinations: [MiniBiNavDestination] = [
        .dashboard,
        .workReports,
        .attendance,
        .workers,
        .recruitment
    ]

    public static let allMainMenuDestinations: [MiniBiNavDestination] = [
        .dashboard,
        .crm,
        .workReports,
        .attendance,
        .workers,
        .recruitment
    ]

    public static func resolveMainNavigationDestinations(
        for user: MiniBiUser?,
        hasCrmAccess: Bool = false
    ) -> [MiniBiNavDestination] {
        guard let user else { return [] }
        if user.isPartner {
            return [.partnerPortal]
        }
        let candidates = hasCrmAccess ? allMainMenuDestinations : mainMenuDestinations
        return candidates.filter { dest in
            switch dest {
            case .dashboard:
                return user.canAccessDashboard
            case .crm:
                return hasCrmAccess
            case .workers:
                return !user.safeAllowedWorkerDirectoryScopes.isEmpty || user.canAccessNewWorkerEntry
            default:
                return true
            }
        }
    }

    public static func resolveDefaultLandingDestination(allowed: [MiniBiNavDestination]) -> MiniBiNavDestination {
        if allowed.contains(.attendance) {
            return .attendance
        }
        return allowed.first ?? .attendance
    }

    /// Resolves bottom navigation primary slots (max 5) and overflow destinations for the "Thêm" drawer.
    /// Keeps `.attendance` centered (index `2` when 5 slots, or middle for smaller subsets) whenever present.
    public static func resolveBottomBarSlots(
        allowed: [MiniBiNavDestination],
        hasCrmAccess: Bool
    ) -> (primarySlots: [BottomNavSlot], overflowDestinations: [MiniBiNavDestination]) {
        var seen = Set<MiniBiNavDestination>()
        var normalized: [MiniBiNavDestination] = []
        for dest in allowed {
            if !hasCrmAccess && dest == .crm { continue }
            if seen.insert(dest).inserted {
                normalized.append(dest)
            }
        }
        guard !normalized.isEmpty else { return ([], []) }

        let hasAttendance = normalized.contains(.attendance)
        let preferredOrder: [MiniBiNavDestination] = hasCrmAccess
            ? [.dashboard, .crm, .workers, .workReports, .recruitment]
            : [.dashboard, .workers, .workReports, .recruitment]

        var orderedOthers: [MiniBiNavDestination] = []
        for candidate in preferredOrder where candidate != .attendance && normalized.contains(candidate) {
            orderedOthers.append(candidate)
        }
        for dest in normalized where dest != .attendance && !orderedOthers.contains(dest) {
            orderedOthers.append(dest)
        }

        if normalized.count > 5 {
            if hasAttendance {
                let primaryOthers = Array(orderedOthers.prefix(3))
                let overflow = Array(orderedOthers.dropFirst(3))
                var slots = primaryOthers.map { BottomNavSlot.destination($0) }
                let insertIdx = min(2, slots.count)
                slots.insert(.destination(.attendance), at: insertIdx)
                slots.append(.more)
                return (slots, overflow)
            } else {
                let primaryOthers = Array(orderedOthers.prefix(4))
                let overflow = Array(orderedOthers.dropFirst(4))
                return (primaryOthers.map { .destination($0) } + [.more], overflow)
            }
        }

        var slots = orderedOthers.map { BottomNavSlot.destination($0) }
        if hasAttendance {
            let insertIdx = orderedOthers.count / 2
            slots.insert(.destination(.attendance), at: insertIdx)
        }
        return (slots, [])
    }

    public static func resolveDefaultDestination(for user: MiniBiUser?) -> MiniBiNavDestination {
        if user?.isPartner == true {
            return .partnerPortal
        }
        let allowed = resolveMainNavigationDestinations(for: user)
        if allowed.contains(.attendance) {
            return .attendance
        }
        return allowed.first ?? .dashboard
    }

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .dashboard:
            return "Tổng quan"
        case .crm:
            return "CRM"
        case .workReports:
            return "Báo cáo"
        case .attendance:
            return "Công & Phép"
        case .workers:
            return "NLĐ"
        case .recruitment:
            return "Tuyển dụng"
        case .newEntry:
            return "Cấp mới"
        case .partnerPortal:
            return "Cổng đối tác"
        }
    }

    public var screenTitleVi: String {
        switch self {
        case .recruitment:
            return "Tin tuyển dụng"
        case .partnerPortal:
            return "Cổng đối tác"
        default:
            return titleVi
        }
    }

    public var systemIconName: String {
        switch self {
        case .dashboard:
            return "chart.bar.xaxis"
        case .crm:
            return "person.2.wave.2.fill"
        case .workReports:
            return "doc.text.fill"
        case .attendance:
            return "camera.viewfinder"
        case .workers:
            return "person.3.fill"
        case .recruitment:
            return "megaphone.fill"
        case .newEntry:
            return "person.badge.plus"
        case .partnerPortal:
            return "building.2.fill"
        }
    }

    public func tabIconName(isSelected: Bool) -> String {
        switch self {
        case .dashboard:
            return isSelected ? "chart.bar.fill" : "chart.bar"
        case .crm:
            return isSelected ? "person.2.wave.2.fill" : "person.2.wave.2"
        case .workReports:
            return isSelected ? "doc.text.fill" : "doc.text"
        case .attendance:
            return isSelected ? "viewfinder.circle.fill" : "viewfinder.circle"
        case .workers:
            return isSelected ? "person.3.fill" : "person.3"
        case .recruitment:
            return isSelected ? "megaphone.fill" : "megaphone"
        case .newEntry:
            return isSelected ? "person.fill.badge.plus" : "person.badge.plus"
        case .partnerPortal:
            return isSelected ? "building.2.fill" : "building.2"
        }
    }
}

public enum PartnerPortalTab: String, CaseIterable, Identifiable, Equatable, Sendable {
    case overview = "overview"
    case workers = "workers"
    case finance = "finance"
    case recruitment = "recruitment"
    case account = "account"

    public var id: String { rawValue }

    public static func resolveTabs(for user: MiniBiUser?) -> [PartnerPortalTab] {
        guard let user, user.isPartner else { return [] }
        if user.isVendorPartner {
            return [.overview, .workers, .finance, .recruitment, .account]
        }
        return [.recruitment, .account]
    }

    public static func resolveDefaultTab(for user: MiniBiUser?) -> PartnerPortalTab {
        guard let user, user.isPartner else { return .recruitment }
        return user.isVendorPartner ? .overview : .recruitment
    }

    public var titleVi: String {
        switch self {
        case .overview: return "Tổng quan"
        case .workers: return "Nhân sự"
        case .finance: return "Tài chính"
        case .recruitment: return "Tin tuyển dụng"
        case .account: return "Tài khoản"
        }
    }

    public func tabIconName(isSelected: Bool) -> String {
        switch self {
        case .overview: return isSelected ? "chart.bar.fill" : "chart.bar"
        case .workers: return isSelected ? "person.3.fill" : "person.3"
        case .finance: return isSelected ? "banknote.fill" : "banknote"
        case .recruitment: return isSelected ? "megaphone.fill" : "megaphone"
        case .account: return isSelected ? "person.crop.circle.fill" : "person.crop.circle"
        }
    }
}

public enum PartnerAccountSubSection: String, CaseIterable, Identifiable, Equatable, Sendable {
    case profile = "profile"
    case changePassword = "change_password"

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .profile: return "Hồ sơ cá nhân"
        case .changePassword: return "Đổi mật khẩu"
        }
    }
}

// MARK: - Partner Profile (Vendor / CTV)

/// Profile data for a partner account from `GET /api/partner/profile`.
public struct PartnerProfile: Equatable, Sendable {
    public let displayName: String
    public let address: String
    public let phone: String
    public let partnerCode: String   // read-only, display only
    public let partnerKind: String   // "VENDOR" | "COLLABORATOR"
    public let version: Int          // optimistic-lock version for PATCH

    public init(
        displayName: String,
        address: String,
        phone: String,
        partnerCode: String,
        partnerKind: String,
        version: Int
    ) {
        self.displayName = displayName
        self.address = address
        self.phone = phone
        self.partnerCode = partnerCode
        self.partnerKind = partnerKind
        self.version = version
    }
}

public enum DashboardSubTab: String, CaseIterable, Identifiable, Equatable, Sendable {
    case overview = "overview"
    case deepMetrics = "deep_metrics"
    case teamReport = "team_report"
    case duplicateCccd = "duplicate_cccd"
    case cccdReview = "cccd_review"

    /// Only the 2 streamlined sub-tabs displayed in the `Tổng quan` screen (Round 6).
    public static let primaryTabs: [DashboardSubTab] = [
        .overview,
        .teamReport
    ]

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .overview:
            return "Tổng quát"
        case .deepMetrics:
            return "Chuyên sâu"
        case .teamReport:
            return "Theo nhóm"
        case .duplicateCccd:
            return "CCCD trùng"
        case .cccdReview:
            return "Duyệt CCCD"
        }
    }
}

public enum DateFilterPreset: String, CaseIterable, Identifiable, Equatable, Sendable {
    case all = "all"
    case thisWeek = "this_week"
    case thisMonth = "this_month"
    case lastMonth = "last_month"

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .all:
            return "Tất cả"
        case .thisWeek:
            return "Tuần này"
        case .thisMonth:
            return "Tháng này"
        case .lastMonth:
            return "Tháng trước"
        }
    }
}

public enum WorkReportsSubTab: String, CaseIterable, Identifiable, Equatable, Sendable {
    case actionable = "actionable"
    case history = "history"
    case reviewQueue = "review_queue"
    case analytics = "analytics"

    public var id: String { rawValue }

    public static func visibleTabs(for user: MiniBiUser?) -> [WorkReportsSubTab] {
        var tabs: [WorkReportsSubTab] = [.actionable, .history]
        if user?.canViewWorkReportReviewQueue == true {
            tabs.append(.reviewQueue)
        }
        if user?.canViewWorkReportAnalytics == true {
            tabs.append(.analytics)
        }
        return tabs
    }

    public var titleVi: String {
        switch self {
        case .actionable:
            return "Cần nộp"
        case .history:
            return "Lịch sử / Đã lưu / Đã nộp"
        case .reviewQueue:
            return "Chờ duyệt"
        case .analytics:
            return "Tổng hợp"
        }
    }
}

// MARK: - Dashboard & CCCD Review Models

public struct GeneralOverviewKpis: Equatable, Sendable {
    public let totalHeadcount: Int
    public let activeCount: Int
    public let inactiveCount: Int
    public let interviewCount: Int
    public let newCount: Int
    public let resignedInPeriodCount: Int
    public let retentionRate: Double
    public let turnoverRate: Double

    public init(
        totalHeadcount: Int = 0,
        activeCount: Int = 0,
        inactiveCount: Int = 0,
        interviewCount: Int = 0,
        newCount: Int = 0,
        resignedInPeriodCount: Int = 0,
        retentionRate: Double = 0.0,
        turnoverRate: Double = 0.0
    ) {
        self.totalHeadcount = totalHeadcount
        self.activeCount = activeCount
        self.inactiveCount = inactiveCount
        self.interviewCount = interviewCount
        self.newCount = newCount
        self.resignedInPeriodCount = resignedInPeriodCount
        self.retentionRate = retentionRate
        self.turnoverRate = turnoverRate
    }
}

public struct ProjectBreakdownRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let projectName: String
    public let totalCount: Int
    public let activeCount: Int
    public let inactiveCount: Int
    public let newCount: Int
    public let activeSharePct: Double

    public init(
        id: String,
        projectName: String,
        totalCount: Int = 0,
        activeCount: Int = 0,
        inactiveCount: Int = 0,
        newCount: Int = 0,
        activeSharePct: Double = 0.0
    ) {
        self.id = id
        self.projectName = projectName
        self.totalCount = totalCount
        self.activeCount = activeCount
        self.inactiveCount = inactiveCount
        self.newCount = newCount
        self.activeSharePct = activeSharePct
    }
}

public struct PersonPerformanceRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let code: String
    public let name: String
    public let totalCount: Int
    public let activeCount: Int
    public let inactiveCount: Int
    public let activeRatePct: Double

    public init(
        id: String,
        code: String = "",
        name: String,
        totalCount: Int = 0,
        activeCount: Int = 0,
        inactiveCount: Int = 0,
        activeRatePct: Double = 0.0
    ) {
        self.id = id
        self.code = code
        self.name = name
        self.totalCount = totalCount
        self.activeCount = activeCount
        self.inactiveCount = inactiveCount
        self.activeRatePct = activeRatePct
    }
}

public struct GeneralOverviewData: Equatable, Sendable {
    public let scope: String
    public let kpis: GeneralOverviewKpis
    public let projects: [ProjectBreakdownRow]
    public let projectsTotal: Int
    public let projectsPage: Int
    public let projectsTotalPages: Int
    public let recruiters: [PersonPerformanceRow]
    public let managers: [PersonPerformanceRow]

    public init(
        scope: String = "all",
        kpis: GeneralOverviewKpis = GeneralOverviewKpis(),
        projects: [ProjectBreakdownRow] = [],
        projectsTotal: Int = 0,
        projectsPage: Int = 1,
        projectsTotalPages: Int = 1,
        recruiters: [PersonPerformanceRow] = [],
        managers: [PersonPerformanceRow] = []
    ) {
        self.scope = scope
        self.kpis = kpis
        self.projects = projects
        self.projectsTotal = projectsTotal
        self.projectsPage = projectsPage
        self.projectsTotalPages = projectsTotalPages
        self.recruiters = recruiters
        self.managers = managers
    }
}

public struct DistributionBucket: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let count: Int
    public let percentage: Double

    public init(id: String, label: String, count: Int = 0, percentage: Double = 0.0) {
        self.id = id
        self.label = label
        self.count = count
        self.percentage = percentage
    }
}

public struct WorkforceDeepMetricsData: Equatable, Sendable {
    public let tenureBuckets: [DistributionBucket]
    public let ageBuckets: [DistributionBucket]
    public let genderBuckets: [DistributionBucket]
    public let contractBuckets: [DistributionBucket]
    public let resignReasonBuckets: [DistributionBucket]

    public init(
        tenureBuckets: [DistributionBucket] = [],
        ageBuckets: [DistributionBucket] = [],
        genderBuckets: [DistributionBucket] = [],
        contractBuckets: [DistributionBucket] = [],
        resignReasonBuckets: [DistributionBucket] = []
    ) {
        self.tenureBuckets = tenureBuckets
        self.ageBuckets = ageBuckets
        self.genderBuckets = genderBuckets
        self.contractBuckets = contractBuckets
        self.resignReasonBuckets = resignReasonBuckets
    }
}

public struct TeamSummaryRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let teamCode: String
    public let teamName: String
    public let leaderName: String
    public let memberCount: Int
    public let totalWorkers: Int
    public let activeWorkers: Int
    public let inactiveWorkers: Int
    public let newWorkers: Int
    public let activeRatePct: Double
    public let members: [PersonPerformanceRow]

    public init(
        id: String,
        teamCode: String,
        teamName: String,
        leaderName: String = "",
        memberCount: Int = 0,
        totalWorkers: Int = 0,
        activeWorkers: Int = 0,
        inactiveWorkers: Int = 0,
        newWorkers: Int = 0,
        activeRatePct: Double = 0.0,
        members: [PersonPerformanceRow] = []
    ) {
        self.id = id
        self.teamCode = teamCode
        self.teamName = teamName
        self.leaderName = leaderName
        self.memberCount = memberCount
        self.totalWorkers = totalWorkers
        self.activeWorkers = activeWorkers
        self.inactiveWorkers = inactiveWorkers
        self.newWorkers = newWorkers
        self.activeRatePct = activeRatePct
        self.members = members
    }
}

public struct TeamReportData: Equatable, Sendable {
    public let teams: [TeamSummaryRow]

    public init(teams: [TeamSummaryRow] = []) {
        self.teams = teams
    }
}

public struct BiBucketItem: Identifiable, Equatable, Sendable {
    public var id: String { key.isEmpty ? display : key }
    public let key: String
    public let display: String
    public let count: Int
    public let sharePct: Double
    public let onCount: Int?
    public let unconfirmedCount: Int?
    public let offCount: Int?

    public init(
        key: String,
        display: String,
        count: Int,
        sharePct: Double = 0.0,
        onCount: Int? = nil,
        unconfirmedCount: Int? = nil,
        offCount: Int? = nil
    ) {
        self.key = key
        self.display = display
        self.count = count
        self.sharePct = sharePct
        self.onCount = onCount
        self.unconfirmedCount = unconfirmedCount
        self.offCount = offCount
    }
}

public struct HiringDaySummary: Equatable, Sendable {
    public let activeHiringDays: Int
    public let avgPerActiveDay: Double?
    public let peakDailyCount: Int?
    public let peakDateIso: String?

    public init(
        activeHiringDays: Int = 0,
        avgPerActiveDay: Double? = nil,
        peakDailyCount: Int? = nil,
        peakDateIso: String? = nil
    ) {
        self.activeHiringDays = activeHiringDays
        self.avgPerActiveDay = avgPerActiveDay
        self.peakDailyCount = peakDailyCount
        self.peakDateIso = peakDateIso
    }
}

public struct GeneralOverviewSnapshot: Equatable, Sendable {
    public let asOfDate: String
    public let scopeDescription: String
    public let totalProfiles: Int
    public let workingCount: Int
    public let waitingCount: Int
    public let leftCount: Int
    public let audienceKind: String
    public let isPeriodFiltered: Bool
    public let workingRatePct: Double?
    public let placementRatePct: Double?
    public let retention7dPct: Double?
    public let retention30dPct: Double?
    public let closingTotalProfiles: Int?
    public let closingWorkingCount: Int?
    public let closingWaitingCount: Int?
    public let closingLeftCount: Int?
    public let projectCount: Int
    public let recruiterCount: Int
    public let managedTotal: Int?
    public let recruitedTotal: Int?
    public let teamTotal: Int?
    public let activeHiringDays: Int
    public let avgPerActiveDay: Double?
    public let peakDailyCount: Int?
    public let peakDateIso: String?
    public let leadingProject: BiBucketItem?
    public let byRecruiter: [BiBucketItem]
    public let byProject: [BiBucketItem]
    public let bySecondaryGroup: [BiBucketItem]
    public let secondaryGroupTitle: String
    public let byProvider: [BiBucketItem]
    public let periodFromDate: String?
    public let periodToDate: String?
    public let periodNewEpisodes: Int?
    public let periodOnInflow: Int?
    public let periodOffInflow: Int?
    public let periodNetOnChange: Int?
    public let allowedScopes: [String]
    public let dedupeKey: String?
    public let hiredInPeriodCount: Int?
    public let allScopeTotal: Int?
    public let providerFilter: String?
    public let temporaryLoanActiveCount: Int?
    public let temporaryLoanHiredCount: Int?

    /// Authoritative hired-in-period count from `kpi.hired_in_period_count` (distinct from `eligible_episode_total` / `totalProfiles`).
    public var resolvedHiredInPeriodCount: Int {
        hiredInPeriodCount ?? totalProfiles
    }

    public init(
        asOfDate: String = "",
        scopeDescription: String = "Toàn hệ thống",
        totalProfiles: Int = 0,
        workingCount: Int = 0,
        waitingCount: Int = 0,
        leftCount: Int = 0,
        audienceKind: String = "all",
        isPeriodFiltered: Bool = false,
        workingRatePct: Double? = nil,
        placementRatePct: Double? = nil,
        retention7dPct: Double? = nil,
        retention30dPct: Double? = nil,
        closingTotalProfiles: Int? = nil,
        closingWorkingCount: Int? = nil,
        closingWaitingCount: Int? = nil,
        closingLeftCount: Int? = nil,
        projectCount: Int = 0,
        recruiterCount: Int = 0,
        managedTotal: Int? = nil,
        recruitedTotal: Int? = nil,
        teamTotal: Int? = nil,
        activeHiringDays: Int = 0,
        avgPerActiveDay: Double? = nil,
        peakDailyCount: Int? = nil,
        peakDateIso: String? = nil,
        leadingProject: BiBucketItem? = nil,
        byRecruiter: [BiBucketItem] = [],
        byProject: [BiBucketItem] = [],
        bySecondaryGroup: [BiBucketItem] = [],
        secondaryGroupTitle: String = "Cơ cấu theo nhóm tuyển dụng",
        byProvider: [BiBucketItem] = [],
        periodFromDate: String? = nil,
        periodToDate: String? = nil,
        periodNewEpisodes: Int? = nil,
        periodOnInflow: Int? = nil,
        periodOffInflow: Int? = nil,
        periodNetOnChange: Int? = nil,
        allowedScopes: [String] = [],
        dedupeKey: String? = nil,
        hiredInPeriodCount: Int? = nil,
        allScopeTotal: Int? = nil,
        providerFilter: String? = nil,
        temporaryLoanActiveCount: Int? = nil,
        temporaryLoanHiredCount: Int? = nil
    ) {
        self.asOfDate = asOfDate
        self.scopeDescription = scopeDescription
        self.totalProfiles = totalProfiles
        self.workingCount = workingCount
        self.waitingCount = waitingCount
        self.leftCount = leftCount
        self.audienceKind = audienceKind
        self.isPeriodFiltered = isPeriodFiltered
        self.workingRatePct = workingRatePct
        self.placementRatePct = placementRatePct
        self.retention7dPct = retention7dPct
        self.retention30dPct = retention30dPct
        self.closingTotalProfiles = closingTotalProfiles
        self.closingWorkingCount = closingWorkingCount
        self.closingWaitingCount = closingWaitingCount
        self.closingLeftCount = closingLeftCount
        self.projectCount = projectCount
        self.recruiterCount = recruiterCount
        self.managedTotal = managedTotal
        self.recruitedTotal = recruitedTotal
        self.teamTotal = teamTotal
        self.activeHiringDays = activeHiringDays
        self.avgPerActiveDay = avgPerActiveDay
        self.peakDailyCount = peakDailyCount
        self.peakDateIso = peakDateIso
        self.leadingProject = leadingProject
        self.byRecruiter = byRecruiter
        self.byProject = byProject
        self.bySecondaryGroup = bySecondaryGroup
        self.secondaryGroupTitle = secondaryGroupTitle
        self.byProvider = byProvider
        self.periodFromDate = periodFromDate
        self.periodToDate = periodToDate
        self.periodNewEpisodes = periodNewEpisodes
        self.periodOnInflow = periodOnInflow
        self.periodOffInflow = periodOffInflow
        self.periodNetOnChange = periodNetOnChange
        self.allowedScopes = allowedScopes
        self.dedupeKey = dedupeKey
        self.hiredInPeriodCount = hiredInPeriodCount
        self.allScopeTotal = allScopeTotal
        self.providerFilter = providerFilter
        self.temporaryLoanActiveCount = temporaryLoanActiveCount
        self.temporaryLoanHiredCount = temporaryLoanHiredCount
    }
}

public struct DashboardPerfMeasurement: Equatable, Sendable {
    public let scenario: String
    public let audienceKind: String
    public let source: String
    public let datePreset: String
    public let httpRequestCount: Int
    public let pagesLoaded: Int
    public let hitPageCap: Bool
    public let primaryReadyMs: Int
    public let secondaryWaitMs: Int
    public let recordedAtIso: String

    public init(
        scenario: String,
        audienceKind: String,
        source: String,
        datePreset: String,
        httpRequestCount: Int,
        pagesLoaded: Int,
        hitPageCap: Bool,
        primaryReadyMs: Int,
        secondaryWaitMs: Int,
        recordedAtIso: String
    ) {
        self.scenario = scenario
        self.audienceKind = audienceKind
        self.source = source
        self.datePreset = datePreset
        self.httpRequestCount = httpRequestCount
        self.pagesLoaded = pagesLoaded
        self.hitPageCap = hitPageCap
        self.primaryReadyMs = primaryReadyMs
        self.secondaryWaitMs = secondaryWaitMs
        self.recordedAtIso = recordedAtIso
    }
}

public struct TeamDrillDownItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let businessDate: String
    public let projectDisplay: String
    public let recruiterDisplay: String
    public let providerTypeDisplay: String
    public let employmentTypeDisplay: String
    public let recruitedCount: Int
    public let firstWorkDate: String

    public init(
        id: String = UUID().uuidString,
        businessDate: String,
        projectDisplay: String,
        recruiterDisplay: String,
        providerTypeDisplay: String,
        employmentTypeDisplay: String,
        recruitedCount: Int,
        firstWorkDate: String = ""
    ) {
        self.id = id
        self.businessDate = businessDate
        self.projectDisplay = projectDisplay
        self.recruiterDisplay = recruiterDisplay
        self.providerTypeDisplay = providerTypeDisplay
        self.employmentTypeDisplay = employmentTypeDisplay
        self.recruitedCount = recruitedCount
        self.firstWorkDate = firstWorkDate.isEmpty ? businessDate : firstWorkDate
    }
}

public struct TeamReportSnapshot: Equatable, Sendable {
    public let bucketKey: String
    public let bucketDisplay: String
    public let totalRecruited: Int
    public var rows: [TeamDrillDownItem]
    public var nextCursor: String?
    public let activeRecruiterCount: Int
    public let activeProjectCount: Int
    public let activeHiringDays: Int
    public let avgPerActiveDay: Double?
    public let peakDailyCount: Int?
    public let peakDateIso: String?
    public let workingCount: Int?
    public let waitingCount: Int?
    public let leftCount: Int?
    public let byRecruiter: [BiBucketItem]
    public let byProject: [BiBucketItem]
    public let byEmployment: [BiBucketItem]
    public let byProvider: [BiBucketItem]

    public init(
        bucketKey: String,
        bucketDisplay: String,
        totalRecruited: Int = 0,
        rows: [TeamDrillDownItem] = [],
        nextCursor: String? = nil,
        activeRecruiterCount: Int = 0,
        activeProjectCount: Int = 0,
        activeHiringDays: Int = 0,
        avgPerActiveDay: Double? = nil,
        peakDailyCount: Int? = nil,
        peakDateIso: String? = nil,
        workingCount: Int? = nil,
        waitingCount: Int? = nil,
        leftCount: Int? = nil,
        byRecruiter: [BiBucketItem] = [],
        byProject: [BiBucketItem] = [],
        byEmployment: [BiBucketItem] = [],
        byProvider: [BiBucketItem] = []
    ) {
        self.bucketKey = bucketKey
        self.bucketDisplay = bucketDisplay
        self.totalRecruited = totalRecruited
        self.rows = rows
        self.nextCursor = nextCursor
        self.activeRecruiterCount = activeRecruiterCount
        self.activeProjectCount = activeProjectCount
        self.activeHiringDays = activeHiringDays
        self.avgPerActiveDay = avgPerActiveDay
        self.peakDailyCount = peakDailyCount
        self.peakDateIso = peakDateIso
        self.workingCount = workingCount
        self.waitingCount = waitingCount
        self.leftCount = leftCount
        self.byRecruiter = byRecruiter
        self.byProject = byProject
        self.byEmployment = byEmployment
        self.byProvider = byProvider
    }
}

public struct DuplicateCccdEpisode: Identifiable, Equatable, Sendable {
    public let id: String
    public let episodeId: Int64
    public let entryIdUuid: String
    public let entryVersion: Int
    public let maNld: String
    public let hoTen: String
    public let duAn: String
    public let quanLy: String
    public let nguoiTuyen: String
    public let trangThai: String
    public let ngayVaoLam: String
    public let canSelfWithdraw: Bool

    public init(
        id: String,
        episodeId: Int64,
        entryIdUuid: String = "",
        entryVersion: Int = 1,
        maNld: String = "",
        hoTen: String = "",
        duAn: String = "",
        quanLy: String = "",
        nguoiTuyen: String = "",
        trangThai: String = "",
        ngayVaoLam: String = "",
        canSelfWithdraw: Bool = false
    ) {
        self.id = id
        self.episodeId = episodeId
        self.entryIdUuid = entryIdUuid.isEmpty ? id : entryIdUuid
        self.entryVersion = entryVersion
        self.maNld = maNld
        self.hoTen = hoTen
        self.duAn = duAn
        self.quanLy = quanLy
        self.nguoiTuyen = nguoiTuyen
        self.trangThai = trangThai
        self.ngayVaoLam = ngayVaoLam
        self.canSelfWithdraw = canSelfWithdraw
    }
}

public struct DuplicateCccdGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let cccd: String
    public let workerCount: Int
    public let activeCount: Int
    public let episodes: [DuplicateCccdEpisode]

    public init(
        id: String,
        cccd: String,
        workerCount: Int = 0,
        activeCount: Int = 0,
        episodes: [DuplicateCccdEpisode] = []
    ) {
        self.id = id
        self.cccd = cccd
        self.workerCount = workerCount
        self.activeCount = activeCount
        self.episodes = episodes
    }
}

public struct DuplicateCccdReportData: Equatable, Sendable {
    public let totalGroups: Int
    public let groups: [DuplicateCccdGroup]
    public let page: Int
    public let totalPages: Int

    public init(
        totalGroups: Int = 0,
        groups: [DuplicateCccdGroup] = [],
        page: Int = 1,
        totalPages: Int = 1
    ) {
        self.totalGroups = totalGroups
        self.groups = groups
        self.page = page
        self.totalPages = totalPages
    }
}

public struct CccdComparisonRow: Identifiable, Equatable, Sendable {
    public var id: String { field }
    public let field: String
    public let label: String
    public let enteredValue: String
    public let qrValue: String
    public let status: String

    public init(
        field: String,
        label: String,
        enteredValue: String = "",
        qrValue: String = "",
        status: String = "MATCH"
    ) {
        self.field = field
        self.label = label
        self.enteredValue = enteredValue
        self.qrValue = qrValue
        self.status = status
    }
}

public struct CccdReviewItem: Identifiable, Equatable, Sendable {
    public var id: Int64 { entryId }
    public let entryId: Int64
    public let entryIdUuid: String
    public let entryVersion: Int
    public let maNld: String
    public let hoTen: String
    public let duAn: String
    public let quanLy: String
    public let nguoiTuyen: String
    public let reviewStatus: String
    public let enteredCccd: String
    public let qrCccd: String
    public let frontPreviewUrl: String?
    public let backPreviewUrl: String?
    public let comparisons: [CccdComparisonRow]

    public init(
        entryId: Int64,
        entryIdUuid: String = "",
        entryVersion: Int = 1,
        maNld: String = "",
        hoTen: String = "",
        duAn: String = "",
        quanLy: String = "",
        nguoiTuyen: String = "",
        reviewStatus: String = "PENDING_QR",
        enteredCccd: String = "",
        qrCccd: String = "",
        frontPreviewUrl: String? = nil,
        backPreviewUrl: String? = nil,
        comparisons: [CccdComparisonRow] = []
    ) {
        self.entryId = entryId
        self.entryIdUuid = entryIdUuid.isEmpty ? String(entryId) : entryIdUuid
        self.entryVersion = entryVersion
        self.maNld = maNld
        self.hoTen = hoTen
        self.duAn = duAn
        self.quanLy = quanLy
        self.nguoiTuyen = nguoiTuyen
        self.reviewStatus = reviewStatus
        self.enteredCccd = enteredCccd
        self.qrCccd = qrCccd
        self.frontPreviewUrl = frontPreviewUrl
        self.backPreviewUrl = backPreviewUrl
        self.comparisons = comparisons
    }
}

// MARK: - Direct Entry ("Cấp mới") & Workers Models

public struct DirectEntryCatalogProject: Identifiable, Equatable, Sendable {
    public var id: String { projectId }
    public let projectId: String
    public let displayName: String

    public init(projectId: String, displayName: String) {
        self.projectId = projectId
        self.displayName = displayName
    }
}

public enum WorkerSourceMode: String, CaseIterable, Identifiable, Equatable, Sendable, Codable {
    case hrpDirect = "hrp_direct"
    case vendor = "vendor"
    case ctv = "hrp_ctv"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .hrpDirect: return "HRP trực tiếp"
        case .vendor: return "Vendor"
        case .ctv: return "CTV"
        }
    }

    public var shortDisplayTitle: String {
        switch self {
        case .hrpDirect: return "HRP"
        case .vendor: return "Vendor"
        case .ctv: return "CTV"
        }
    }

    public var apiProviderType: String {
        self == .vendor ? "vendor" : "hrp"
    }

    public static func resolve(providerType: String, collaboratorId: String?) -> WorkerSourceMode {
        let normalizedProvider = providerType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalizedProvider == "vendor" {
            return .vendor
        }
        if normalizedProvider == "hrp_ctv" || normalizedProvider == "ctv" {
            return .ctv
        }
        let cleanCollab = (collaboratorId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanCollab.isEmpty && cleanCollab != "__system_vendor__" {
            return .ctv
        }
        return .hrpDirect
    }
}

public enum WorkerDirectorySourceFilter: String, CaseIterable, Identifiable, Equatable, Sendable {
    case all = ""
    case hrpDirect = "hrp_direct"
    case ctv = "hrp_ctv"
    case vendor = "vendor"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .all: return "Tất cả"
        case .hrpDirect: return "HRP trực tiếp"
        case .ctv: return "CTV"
        case .vendor: return "Vendor"
        }
    }

    /// Only valid as `GET /api/direct-entry/workers` query `provider_type`. Never use in create/edit payloads.
    public var queryValue: String? {
        rawValue.isEmpty ? nil : rawValue
    }
}

public struct DirectEntryCatalogCollaborator: Identifiable, Equatable, Sendable {
    public var id: String { collaboratorId }
    public let collaboratorId: String
    public let displayName: String
    public let active: Bool

    public var displayLabelWithStatus: String {
        active ? displayName : "\(displayName) (Ngừng HĐ)"
    }

    public static func isValidId(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "__system_vendor__", trimmed.count <= 128 else {
            return false
        }
        return trimmed.range(of: #"^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$"#, options: .regularExpression) != nil
    }

    public init(collaboratorId: String, displayName: String, active: Bool = true) {
        self.collaboratorId = collaboratorId
        self.displayName = displayName
        self.active = active
    }
}

public struct DirectEntryCatalogRecruiter: Identifiable, Equatable, Sendable {
    public var id: String { recruiterId }
    public let recruiterId: String
    public let displayName: String
    public let personnelCode: String
    public let providerType: String
    public let vendorId: String?
    public let teamId: String?
    public let teamDisplayName: String?
    public let label: String

    public init(
        recruiterId: String,
        displayName: String,
        personnelCode: String = "",
        providerType: String = "hrp",
        vendorId: String? = nil,
        teamId: String? = nil,
        teamDisplayName: String? = nil,
        label: String = ""
    ) {
        self.recruiterId = recruiterId
        self.displayName = displayName
        self.personnelCode = personnelCode
        self.providerType = providerType.lowercased() == "vendor" ? "vendor" : "hrp"
        self.vendorId = vendorId
        self.teamId = teamId
        self.teamDisplayName = teamDisplayName
        if !label.isEmpty {
            self.label = label
        } else if !personnelCode.isEmpty {
            self.label = "\(displayName) (\(personnelCode))"
        } else {
            self.label = displayName
        }
    }
}

public struct DirectEntryCatalogBank: Identifiable, Equatable, Sendable {
    public var id: String { bankId }
    public let bankId: String
    public let displayName: String

    public init(bankId: String, displayName: String) {
        self.bankId = bankId
        self.displayName = displayName
    }
}

public struct DirectEntryCatalogLaborType: Identifiable, Equatable, Sendable {
    public var id: String { laborTypeKey }
    public let laborTypeKey: String
    public let displayName: String
    public let sortOrder: Int

    public init(laborTypeKey: String, displayName: String, sortOrder: Int = 100) {
        self.laborTypeKey = laborTypeKey
        self.displayName = displayName
        self.sortOrder = sortOrder
    }
}

public struct LocalAttachmentItem: Identifiable, Equatable, Sendable, Codable {
    public let id: String
    public let fileName: String
    public let mimeType: String
    public let data: Data

    public var fileSizeBytes: Int {
        data.count
    }

    public var isPdf: Bool {
        mimeType.lowercased().contains("pdf") || fileName.lowercased().hasSuffix(".pdf")
    }

    public init(
        id: String = UUID().uuidString,
        fileName: String,
        mimeType: String,
        data: Data
    ) {
        self.id = id
        self.fileName = fileName
        self.mimeType = mimeType
        self.data = data
    }
}

// MARK: - Worker Identity Phase 4 Models

public enum WorkerLookupStatus: String, Codable, Equatable, Sendable {
    case idle
    case loading
    case existing
    case notFound
    case needsReconciliation
    case networkError
}

public struct WorkerIdentityAllowedActions: Codable, Equatable, Sendable {
    public let canIntakeEdit: Bool
    public let canPrivilegedEdit: Bool
    public let canPrivilegedEditCccd: Bool
    public let canAttachProject: Bool

    public init(
        canIntakeEdit: Bool = false,
        canPrivilegedEdit: Bool = false,
        canPrivilegedEditCccd: Bool = false,
        canAttachProject: Bool = false
    ) {
        self.canIntakeEdit = canIntakeEdit
        self.canPrivilegedEdit = canPrivilegedEdit
        self.canPrivilegedEditCccd = canPrivilegedEditCccd
        self.canAttachProject = canAttachProject
    }
}

public enum BorrowedIdDisplay {
    public static func formatBadge(
        isBorrowedId: Bool,
        holderFullName: String?,
        holderCccdMasked: String?,
        holderCccd: String? = nil,
        preferFullCccd: Bool = false
    ) -> String? {
        guard isBorrowedId else { return nil }
        let trimmedName = holderFullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let holderName = trimmedName.isEmpty ? "Chủ CCCD" : trimmedName
        let full = holderCccd?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let masked = holderCccdMasked?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cccdLabel: String
        if preferFullCccd && !full.isEmpty {
            cccdLabel = full
        } else if !masked.isEmpty {
            cccdLabel = masked
        } else {
            cccdLabel = full
        }
        if cccdLabel.isEmpty {
            return "Mượn CCCD: \(holderName)"
        }
        return "Mượn CCCD: \(holderName) (\(cccdLabel))"
    }
}

public struct WorkerProfileEpisodeSummary: Identifiable, Codable, Equatable, Sendable {
    public var id: String { entryId }
    public let entryId: String
    public let employeeCode: String
    public let projectId: String
    public let projectName: String
    public let firstWorkDate: String
    public let submissionId: String
    public let submissionState: String
    public let employmentStatus: String
    public let laborType: String
    public let providerType: String
    public let recruiterId: String
    public let teamId: String?
    public let version: Int
    public let createdAt: String
    public let isBorrowedId: Bool
    public let borrowedHolderFullName: String?
    public let borrowedHolderCccdMasked: String?

    public var borrowedIdBadgeText: String? {
        BorrowedIdDisplay.formatBadge(
            isBorrowedId: isBorrowedId,
            holderFullName: borrowedHolderFullName,
            holderCccdMasked: borrowedHolderCccdMasked
        )
    }

    enum CodingKeys: String, CodingKey {
        case entryId, employeeCode, projectId, projectName, firstWorkDate
        case submissionId, submissionState, employmentStatus, laborType
        case providerType, recruiterId, teamId, version, createdAt
        case isBorrowedId, borrowedHolderFullName, borrowedHolderCccdMasked
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.entryId = try c.decodeIfPresent(String.self, forKey: .entryId) ?? ""
        self.employeeCode = try c.decodeIfPresent(String.self, forKey: .employeeCode) ?? ""
        self.projectId = try c.decodeIfPresent(String.self, forKey: .projectId) ?? ""
        self.projectName = try c.decodeIfPresent(String.self, forKey: .projectName) ?? ""
        self.firstWorkDate = try c.decodeIfPresent(String.self, forKey: .firstWorkDate) ?? ""
        self.submissionId = try c.decodeIfPresent(String.self, forKey: .submissionId) ?? ""
        self.submissionState = try c.decodeIfPresent(String.self, forKey: .submissionState) ?? "SUBMITTED"
        self.employmentStatus = try c.decodeIfPresent(String.self, forKey: .employmentStatus) ?? "ON"
        self.laborType = try c.decodeIfPresent(String.self, forKey: .laborType) ?? ""
        self.providerType = try c.decodeIfPresent(String.self, forKey: .providerType) ?? "hrp"
        self.recruiterId = try c.decodeIfPresent(String.self, forKey: .recruiterId) ?? ""
        self.teamId = try c.decodeIfPresent(String.self, forKey: .teamId)
        self.version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        self.isBorrowedId = try c.decodeIfPresent(Bool.self, forKey: .isBorrowedId) ?? false
        self.borrowedHolderFullName = try c.decodeIfPresent(String.self, forKey: .borrowedHolderFullName)
        self.borrowedHolderCccdMasked = try c.decodeIfPresent(String.self, forKey: .borrowedHolderCccdMasked)
    }

    public init(
        entryId: String,
        employeeCode: String = "",
        projectId: String = "",
        projectName: String = "",
        firstWorkDate: String = "",
        submissionId: String = "",
        submissionState: String = "SUBMITTED",
        employmentStatus: String = "ON",
        laborType: String = "",
        providerType: String = "hrp",
        recruiterId: String = "",
        teamId: String? = nil,
        version: Int = 1,
        createdAt: String = "",
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String? = nil,
        borrowedHolderCccdMasked: String? = nil
    ) {
        self.entryId = entryId
        self.employeeCode = employeeCode
        self.projectId = projectId
        self.projectName = projectName
        self.firstWorkDate = firstWorkDate
        self.submissionId = submissionId
        self.submissionState = submissionState
        self.employmentStatus = employmentStatus
        self.laborType = laborType
        self.providerType = providerType
        self.recruiterId = recruiterId
        self.teamId = teamId
        self.version = version
        self.createdAt = createdAt
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderFullName : nil
        self.borrowedHolderCccdMasked = borrowedHolderCccdMasked?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderCccdMasked : nil
    }
}

public enum HrpMaskedPhone {
    public static func isMasked(_ phone: String?, phoneMaskedFlag: Bool = false) -> Bool {
        if phoneMaskedFlag { return true }
        guard let phone else { return false }
        return phone.contains("*")
    }

    public static func placeholder(maskedPhone: String?) -> String {
        let trimmed = maskedPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { return "Nhập số điện thoại mới nếu cần đổi" }
        return "Đã ẩn (\(trimmed)) — nhập SĐT mới nếu cần đổi"
    }

    public static let keepUnchangedHint = "Để trống để giữ nguyên số điện thoại hiện tại."

    public static func readOnlyDisplay(_ phone: String?, phoneMaskedFlag: Bool = false) -> String {
        let trimmed = phone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { return "—" }
        return isMasked(trimmed, phoneMaskedFlag: phoneMaskedFlag) ? "\(trimmed) (đã ẩn một phần)" : trimmed
    }
}

public struct WorkerLoanHomeCandidate: Identifiable, Equatable, Sendable, Codable {
    public var id: String { entryId }
    public let entryId: String
    public let employeeCode: String
    public let projectId: String
    public let projectName: String
    public let firstWorkDate: String

    public init(
        entryId: String,
        employeeCode: String = "",
        projectId: String = "",
        projectName: String = "",
        firstWorkDate: String = ""
    ) {
        self.entryId = entryId
        self.employeeCode = employeeCode
        self.projectId = projectId
        self.projectName = projectName
        self.firstWorkDate = firstWorkDate
    }
}

public struct WorkerProfileSummary: Identifiable, Codable, Equatable, Sendable {
    public var id: String { workerId }
    public let workerId: String
    public let workerCode: String
    public let identityStatus: String
    public let displayName: String
    public let dateOfBirth: String?
    public let gender: String?
    public let phone: String?
    public let phoneMasked: Bool
    public let address: String?
    public let nationalIdKind: String?
    public let nationalId: String?
    public let nationalIdMasked: String?
    public let cccdRef: String?
    public let nationalIdIssuedAt: String?
    public let nationalIdIssuedPlace: String?
    public let version: Int
    public let cccdLocked: Bool
    public let createdAt: String
    public let createdByDisplayName: String?
    public let updatedAt: String
    public let allowedActions: WorkerIdentityAllowedActions
    public let episodeCount: Int
    public let activeEpisodes: [WorkerProfileEpisodeSummary]
    public let loanHomeCandidates: [WorkerLoanHomeCandidate]
    public let piiRedacted: Bool

    private enum CodingKeys: String, CodingKey {
        case workerId, workerCode, identityStatus, displayName, dateOfBirth, gender
        case phone, phoneMasked, address, nationalIdKind, nationalId, nationalIdMasked
        case cccdRef, nationalIdIssuedAt, nationalIdIssuedPlace, version, cccdLocked
        case createdAt, createdByDisplayName, updatedAt, allowedActions, episodeCount, activeEpisodes, loanHomeCandidates
        case workerIdSnake = "worker_id"
        case workerCodeSnake = "worker_code"
        case displayNameSnake = "display_name"
        case createdAtSnake = "created_at"
        case createdByDisplayNameSnake = "created_by_display_name"
        case updatedAtSnake = "updated_at"
        case piiRedacted = "pii_redacted"
        case piiRedactedCamel = "piiRedacted"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.workerId = try c.decodeIfPresent(String.self, forKey: .workerId)
            ?? c.decode(String.self, forKey: .workerIdSnake)
        self.workerCode = try c.decodeIfPresent(String.self, forKey: .workerCode)
            ?? c.decodeIfPresent(String.self, forKey: .workerCodeSnake)
            ?? ""
        self.identityStatus = try c.decodeIfPresent(String.self, forKey: .identityStatus) ?? "VERIFIED"
        self.displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
            ?? c.decodeIfPresent(String.self, forKey: .displayNameSnake)
            ?? ""
        self.dateOfBirth = try c.decodeIfPresent(String.self, forKey: .dateOfBirth)
        self.gender = try c.decodeIfPresent(String.self, forKey: .gender)
        self.phone = try c.decodeIfPresent(String.self, forKey: .phone)
        self.phoneMasked = try c.decodeIfPresent(Bool.self, forKey: .phoneMasked) ?? false
        self.address = try c.decodeIfPresent(String.self, forKey: .address)
        self.nationalIdKind = try c.decodeIfPresent(String.self, forKey: .nationalIdKind)
        self.nationalId = try c.decodeIfPresent(String.self, forKey: .nationalId)
        self.nationalIdMasked = try c.decodeIfPresent(String.self, forKey: .nationalIdMasked)
        self.cccdRef = try c.decodeIfPresent(String.self, forKey: .cccdRef)
        self.nationalIdIssuedAt = try c.decodeIfPresent(String.self, forKey: .nationalIdIssuedAt)
        self.nationalIdIssuedPlace = try c.decodeIfPresent(String.self, forKey: .nationalIdIssuedPlace)
        self.version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.cccdLocked = try c.decodeIfPresent(Bool.self, forKey: .cccdLocked) ?? false
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
            ?? c.decodeIfPresent(String.self, forKey: .createdAtSnake)
            ?? ""
        let rawCreator = try c.decodeIfPresent(String.self, forKey: .createdByDisplayName)
            ?? c.decodeIfPresent(String.self, forKey: .createdByDisplayNameSnake)
        let cleanCreator = rawCreator?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdByDisplayName = (cleanCreator?.isEmpty == false) ? cleanCreator : nil
        self.updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
            ?? c.decodeIfPresent(String.self, forKey: .updatedAtSnake)
            ?? ""
        self.allowedActions = try c.decodeIfPresent(WorkerIdentityAllowedActions.self, forKey: .allowedActions) ?? WorkerIdentityAllowedActions()
        self.episodeCount = try c.decodeIfPresent(Int.self, forKey: .episodeCount) ?? 0
        self.activeEpisodes = try c.decodeIfPresent([WorkerProfileEpisodeSummary].self, forKey: .activeEpisodes) ?? []
        self.loanHomeCandidates = try c.decodeIfPresent([WorkerLoanHomeCandidate].self, forKey: .loanHomeCandidates) ?? []
        self.piiRedacted = try c.decodeIfPresent(Bool.self, forKey: .piiRedacted)
            ?? c.decodeIfPresent(Bool.self, forKey: .piiRedactedCamel)
            ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(workerId, forKey: .workerId)
        try c.encode(workerCode, forKey: .workerCode)
        try c.encode(identityStatus, forKey: .identityStatus)
        try c.encode(displayName, forKey: .displayName)
        try c.encodeIfPresent(dateOfBirth, forKey: .dateOfBirth)
        try c.encodeIfPresent(gender, forKey: .gender)
        try c.encodeIfPresent(phone, forKey: .phone)
        try c.encode(phoneMasked, forKey: .phoneMasked)
        try c.encodeIfPresent(address, forKey: .address)
        try c.encodeIfPresent(nationalIdKind, forKey: .nationalIdKind)
        try c.encodeIfPresent(nationalId, forKey: .nationalId)
        try c.encodeIfPresent(nationalIdMasked, forKey: .nationalIdMasked)
        try c.encodeIfPresent(cccdRef, forKey: .cccdRef)
        try c.encodeIfPresent(nationalIdIssuedAt, forKey: .nationalIdIssuedAt)
        try c.encodeIfPresent(nationalIdIssuedPlace, forKey: .nationalIdIssuedPlace)
        try c.encode(version, forKey: .version)
        try c.encode(cccdLocked, forKey: .cccdLocked)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(createdByDisplayName, forKey: .createdByDisplayName)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(allowedActions, forKey: .allowedActions)
        try c.encode(episodeCount, forKey: .episodeCount)
        try c.encode(activeEpisodes, forKey: .activeEpisodes)
        try c.encode(loanHomeCandidates, forKey: .loanHomeCandidates)
        try c.encode(piiRedacted, forKey: .piiRedacted)
    }

    public init(
        workerId: String,
        workerCode: String = "",
        identityStatus: String = "VERIFIED",
        displayName: String = "",
        dateOfBirth: String? = nil,
        gender: String? = nil,
        phone: String? = nil,
        phoneMasked: Bool = false,
        address: String? = nil,
        nationalIdKind: String? = nil,
        nationalId: String? = nil,
        nationalIdMasked: String? = nil,
        cccdRef: String? = nil,
        nationalIdIssuedAt: String? = nil,
        nationalIdIssuedPlace: String? = nil,
        version: Int = 1,
        cccdLocked: Bool = false,
        createdAt: String = "",
        updatedAt: String = "",
        allowedActions: WorkerIdentityAllowedActions = WorkerIdentityAllowedActions(),
        episodeCount: Int = 0,
        activeEpisodes: [WorkerProfileEpisodeSummary] = [],
        loanHomeCandidates: [WorkerLoanHomeCandidate] = [],
        piiRedacted: Bool = false,
        createdByDisplayName: String? = nil
    ) {
        self.workerId = workerId
        self.workerCode = workerCode
        self.identityStatus = identityStatus
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.gender = gender
        self.phone = phone
        self.phoneMasked = phoneMasked
        self.address = address
        self.nationalIdKind = nationalIdKind
        self.nationalId = nationalId
        self.nationalIdMasked = nationalIdMasked
        self.cccdRef = cccdRef
        self.nationalIdIssuedAt = nationalIdIssuedAt
        self.nationalIdIssuedPlace = nationalIdIssuedPlace
        self.version = version
        self.cccdLocked = cccdLocked
        self.createdAt = createdAt
        let cleanCreator = createdByDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdByDisplayName = (cleanCreator?.isEmpty == false) ? cleanCreator : nil
        self.updatedAt = updatedAt
        self.allowedActions = allowedActions
        self.episodeCount = episodeCount
        self.activeEpisodes = activeEpisodes
        self.loanHomeCandidates = loanHomeCandidates
        self.piiRedacted = piiRedacted
    }
}

public struct WorkerLookupReconciliation: Codable, Equatable, Sendable {
    public let reason: String
    public let holdId: String?
    public let holdReason: String?
    public let unmappedEntryCount: Int

    public init(
        reason: String,
        holdId: String? = nil,
        holdReason: String? = nil,
        unmappedEntryCount: Int = 0
    ) {
        self.reason = reason
        self.holdId = holdId
        self.holdReason = holdReason
        self.unmappedEntryCount = unmappedEntryCount
    }
}

public struct WorkerProfileLookupResult: Equatable, Sendable {
    public let status: WorkerLookupStatus
    public let rawStatus: String
    public let cccdRef: String
    public let nationalId: String?
    public let nationalIdMasked: String
    public let profile: WorkerProfileSummary?
    public let reconciliation: WorkerLookupReconciliation?

    public init(
        status: WorkerLookupStatus,
        rawStatus: String,
        cccdRef: String = "",
        nationalId: String? = nil,
        nationalIdMasked: String = "",
        profile: WorkerProfileSummary? = nil,
        reconciliation: WorkerLookupReconciliation? = nil
    ) {
        self.status = status
        self.rawStatus = rawStatus
        self.cccdRef = cccdRef
        self.nationalId = nationalId
        self.nationalIdMasked = nationalIdMasked
        self.profile = profile
        self.reconciliation = reconciliation
    }
}

public struct WorkerProfileRevision: Identifiable, Equatable, Sendable {
    public var id: String { revisionId }
    public let revisionId: String
    public let version: Int
    public let sourceFlow: String
    public let actorUserId: String?
    public let actorDisplayName: String?
    public let changedFields: [String]
    public let beforeSnapshot: [String: String]
    public let afterSnapshot: [String: String]
    public let reasonId: String?
    public let reasonNote: String?
    public let createdAt: String

    public init(
        revisionId: String,
        version: Int = 1,
        sourceFlow: String = "",
        actorUserId: String? = nil,
        actorDisplayName: String? = nil,
        changedFields: [String] = [],
        beforeSnapshot: [String: String] = [:],
        afterSnapshot: [String: String] = [:],
        reasonId: String? = nil,
        reasonNote: String? = nil,
        createdAt: String = ""
    ) {
        self.revisionId = revisionId
        self.version = version
        self.sourceFlow = sourceFlow
        self.actorUserId = actorUserId
        self.actorDisplayName = actorDisplayName
        self.changedFields = changedFields
        self.beforeSnapshot = beforeSnapshot
        self.afterSnapshot = afterSnapshot
        self.reasonId = reasonId
        self.reasonNote = reasonNote
        self.createdAt = createdAt
    }
}

public struct WorkerProfileDetail: Identifiable, Equatable, Sendable {
    public var id: String { workerId }
    public let workerId: String
    public let requestedWorkerId: String
    public let mergedFromWorkerId: String?
    public let workerCode: String
    public let identityStatus: String
    public let displayName: String
    public let dateOfBirth: String?
    public let gender: String?
    public let phone: String?
    public let phoneMasked: Bool
    public let address: String?
    public let nationalIdKind: String?
    public let nationalId: String?
    public let nationalIdMasked: String?
    public let cccdRef: String?
    public let nationalIdIssuedAt: String?
    public let nationalIdIssuedPlace: String?
    public let version: Int
    public let cccdLocked: Bool
    public let createdAt: String
    public let createdByDisplayName: String?
    public let updatedAt: String
    public let allowedActions: WorkerIdentityAllowedActions
    public let episodeCount: Int
    public let episodes: [WorkerProfileEpisodeSummary]
    public let revisions: [WorkerProfileRevision]?
    public let loanHomeCandidates: [WorkerLoanHomeCandidate]
    public let piiRedacted: Bool

    public init(
        workerId: String,
        requestedWorkerId: String? = nil,
        mergedFromWorkerId: String? = nil,
        workerCode: String = "",
        identityStatus: String = "VERIFIED",
        displayName: String = "",
        dateOfBirth: String? = nil,
        gender: String? = nil,
        phone: String? = nil,
        phoneMasked: Bool = false,
        address: String? = nil,
        nationalIdKind: String? = nil,
        nationalId: String? = nil,
        nationalIdMasked: String? = nil,
        cccdRef: String? = nil,
        nationalIdIssuedAt: String? = nil,
        nationalIdIssuedPlace: String? = nil,
        version: Int = 1,
        cccdLocked: Bool = false,
        createdAt: String = "",
        updatedAt: String = "",
        allowedActions: WorkerIdentityAllowedActions = WorkerIdentityAllowedActions(),
        episodeCount: Int = 0,
        episodes: [WorkerProfileEpisodeSummary] = [],
        revisions: [WorkerProfileRevision]? = nil,
        loanHomeCandidates: [WorkerLoanHomeCandidate] = [],
        piiRedacted: Bool = false,
        createdByDisplayName: String? = nil
    ) {
        self.workerId = workerId
        self.requestedWorkerId = requestedWorkerId ?? workerId
        self.mergedFromWorkerId = mergedFromWorkerId
        self.workerCode = workerCode
        self.identityStatus = identityStatus
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.gender = gender
        self.phone = phone
        self.phoneMasked = phoneMasked
        self.address = address
        self.nationalIdKind = nationalIdKind
        self.nationalId = nationalId
        self.nationalIdMasked = nationalIdMasked
        self.cccdRef = cccdRef
        self.nationalIdIssuedAt = nationalIdIssuedAt
        self.nationalIdIssuedPlace = nationalIdIssuedPlace
        self.version = version
        self.cccdLocked = cccdLocked
        self.createdAt = createdAt
        let cleanCreator = createdByDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdByDisplayName = (cleanCreator?.isEmpty == false) ? cleanCreator : nil
        self.updatedAt = updatedAt
        self.allowedActions = allowedActions
        self.episodeCount = episodeCount
        self.episodes = episodes
        self.revisions = revisions
        self.loanHomeCandidates = loanHomeCandidates
        self.piiRedacted = piiRedacted
    }
}

public struct WorkerSearchHit: Identifiable, Equatable, Sendable {
    public var id: String { workerId }
    public let workerId: String
    public let workerCode: String
    public let identityStatus: String
    public let displayName: String
    public let dateOfBirth: String?
    public let gender: String?
    public let phone: String?
    public let phoneMasked: Bool
    public let address: String?
    public let nationalIdKind: String?
    public let nationalId: String?
    public let nationalIdMasked: String?
    public let cccdRef: String?
    public let version: Int
    public let cccdLocked: Bool
    public let workerAccountId: String?
    public let workerAccountLinked: Bool?
    public let canResetWorkerPassword: Bool?
    public let workerAccountState: String?
    public let episodeCount: Int
    public let activeEpisodeCount: Int?
    public let offEpisodeCount: Int?
    public let matchedVia: String
    public let matchedEntryId: String?
    public let createdAt: String
    public let updatedAt: String

    public init(
        workerId: String,
        workerCode: String = "",
        identityStatus: String = "VERIFIED",
        displayName: String = "",
        dateOfBirth: String? = nil,
        gender: String? = nil,
        phone: String? = nil,
        phoneMasked: Bool = false,
        address: String? = nil,
        nationalIdKind: String? = nil,
        nationalId: String? = nil,
        nationalIdMasked: String? = nil,
        cccdRef: String? = nil,
        version: Int = 1,
        cccdLocked: Bool = false,
        workerAccountId: String? = nil,
        workerAccountLinked: Bool? = nil,
        canResetWorkerPassword: Bool? = nil,
        workerAccountState: String? = nil,
        episodeCount: Int = 0,
        activeEpisodeCount: Int? = nil,
        offEpisodeCount: Int? = nil,
        matchedVia: String = "NAME",
        matchedEntryId: String? = nil,
        createdAt: String = "",
        updatedAt: String = ""
    ) {
        self.workerId = workerId
        self.workerCode = workerCode
        self.identityStatus = identityStatus
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.gender = gender
        self.phone = phone
        self.phoneMasked = phoneMasked
        self.address = address
        self.nationalIdKind = nationalIdKind
        self.nationalId = nationalId
        self.nationalIdMasked = nationalIdMasked
        self.cccdRef = cccdRef
        self.version = version
        self.cccdLocked = cccdLocked
        self.workerAccountId = workerAccountId
        self.workerAccountLinked = workerAccountLinked
        self.canResetWorkerPassword = canResetWorkerPassword
        self.workerAccountState = workerAccountState
        self.episodeCount = episodeCount
        self.activeEpisodeCount = activeEpisodeCount
        self.offEpisodeCount = offEpisodeCount
        self.matchedVia = matchedVia
        self.matchedEntryId = matchedEntryId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct WorkerSearchPage: Equatable, Sendable {
    public let items: [WorkerSearchHit]
    public let total: Int
    public let pageSize: Int
    public let offset: Int

    public init(items: [WorkerSearchHit], total: Int, pageSize: Int, offset: Int) {
        self.items = items
        self.total = total
        self.pageSize = pageSize
        self.offset = offset
    }
}

public struct WorkerTransferNotificationItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String { notificationId }
    public let notificationId: String
    public let eventKey: String
    public let workerId: String
    public let workerDisplayName: String
    public let sourceEntryId: String
    public let sourceProjectId: String
    public let sourceProjectName: String
    public let targetEntryId: String
    public let targetProjectId: String
    public let targetProjectName: String?
    public let targetFirstWorkDate: String?
    public let actionSummary: String
    public let deepLinkPath: String
    public let channelState: String
    public let readAt: String?
    public let resolvedAt: String?
    public let resolutionReason: String?
    public let createdAt: String
    public let notificationKind: String?

    public var isTemporaryLoanNotification: Bool {
        notificationKind?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "TEMPORARY_LOAN"
    }

    public var isRead: Bool {
        guard let readAt else { return false }
        return !readAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var isResolved: Bool {
        guard let resolvedAt else { return false }
        return !resolvedAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private enum CodingKeys: String, CodingKey {
        case notificationId = "notification_id"
        case eventKey = "event_key"
        case workerId = "worker_id"
        case workerDisplayName = "worker_display_name"
        case sourceEntryId = "source_entry_id"
        case sourceProjectId = "source_project_id"
        case sourceProjectName = "source_project_name"
        case targetEntryId = "target_entry_id"
        case targetProjectId = "target_project_id"
        case targetProjectName = "target_project_name"
        case targetFirstWorkDate = "target_first_work_date"
        case actionSummary = "action_summary"
        case deepLinkPath = "deep_link_path"
        case channelState = "channel_state"
        case readAt = "read_at"
        case resolvedAt = "resolved_at"
        case resolutionReason = "resolution_reason"
        case createdAt = "created_at"
        case notificationKind = "notification_kind"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            notificationId: try c.decodeIfPresent(String.self, forKey: .notificationId) ?? "",
            eventKey: try c.decodeIfPresent(String.self, forKey: .eventKey) ?? "",
            workerId: try c.decodeIfPresent(String.self, forKey: .workerId) ?? "",
            workerDisplayName: try c.decodeIfPresent(String.self, forKey: .workerDisplayName) ?? "",
            sourceEntryId: try c.decodeIfPresent(String.self, forKey: .sourceEntryId) ?? "",
            sourceProjectId: try c.decodeIfPresent(String.self, forKey: .sourceProjectId) ?? "",
            sourceProjectName: try c.decodeIfPresent(String.self, forKey: .sourceProjectName) ?? "",
            targetEntryId: try c.decodeIfPresent(String.self, forKey: .targetEntryId) ?? "",
            targetProjectId: try c.decodeIfPresent(String.self, forKey: .targetProjectId) ?? "",
            actionSummary: try c.decodeIfPresent(String.self, forKey: .actionSummary) ?? "",
            deepLinkPath: try c.decodeIfPresent(String.self, forKey: .deepLinkPath) ?? "",
            channelState: try c.decodeIfPresent(String.self, forKey: .channelState) ?? "",
            readAt: try c.decodeIfPresent(String.self, forKey: .readAt),
            resolvedAt: try c.decodeIfPresent(String.self, forKey: .resolvedAt),
            resolutionReason: try c.decodeIfPresent(String.self, forKey: .resolutionReason),
            createdAt: try c.decodeIfPresent(String.self, forKey: .createdAt) ?? "",
            notificationKind: try c.decodeIfPresent(String.self, forKey: .notificationKind),
            targetProjectName: try c.decodeIfPresent(String.self, forKey: .targetProjectName),
            targetFirstWorkDate: try c.decodeIfPresent(String.self, forKey: .targetFirstWorkDate)
        )
    }

    public init(
        notificationId: String,
        eventKey: String = "",
        workerId: String = "",
        workerDisplayName: String = "",
        sourceEntryId: String = "",
        sourceProjectId: String = "",
        sourceProjectName: String = "",
        targetEntryId: String = "",
        targetProjectId: String = "",
        actionSummary: String = "",
        deepLinkPath: String = "",
        channelState: String = "",
        readAt: String? = nil,
        resolvedAt: String? = nil,
        resolutionReason: String? = nil,
        createdAt: String = "",
        notificationKind: String? = nil,
        targetProjectName: String? = nil,
        targetFirstWorkDate: String? = nil
    ) {
        self.notificationId = notificationId
        self.eventKey = eventKey
        self.workerId = workerId
        self.workerDisplayName = workerDisplayName
        self.sourceEntryId = sourceEntryId
        self.sourceProjectId = sourceProjectId
        self.sourceProjectName = sourceProjectName
        self.targetEntryId = targetEntryId
        self.targetProjectId = targetProjectId
        let cleanTargetProj = targetProjectName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetProjectName = (cleanTargetProj?.isEmpty == false) ? cleanTargetProj : nil
        let cleanTargetDate = targetFirstWorkDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetFirstWorkDate = (cleanTargetDate?.isEmpty == false) ? cleanTargetDate : nil
        self.actionSummary = actionSummary
        self.deepLinkPath = deepLinkPath
        self.channelState = channelState
        self.readAt = readAt
        self.resolvedAt = resolvedAt
        self.resolutionReason = resolutionReason
        self.createdAt = createdAt
        let cleanKind = notificationKind?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notificationKind = (cleanKind?.isEmpty == false) ? cleanKind?.uppercased() : nil
    }
}

public struct WorkerProfileCreateResult: Equatable, Sendable {
    public let outcome: String
    public let created: Bool
    public let replayed: Bool
    public let profile: WorkerProfileSummary

    public init(outcome: String, created: Bool, replayed: Bool, profile: WorkerProfileSummary) {
        self.outcome = outcome
        self.created = created
        self.replayed = replayed
        self.profile = profile
    }
}

public struct WorkerProfilePatchResult: Equatable, Sendable {
    public let workerId: String
    public let version: Int
    public let changedFields: [String]
    public let syncedEntryCount: Int?
    public let replayed: Bool
    public let profile: WorkerProfileSummary

    public init(
        workerId: String,
        version: Int,
        changedFields: [String] = [],
        syncedEntryCount: Int? = nil,
        replayed: Bool = false,
        profile: WorkerProfileSummary
    ) {
        self.workerId = workerId
        self.version = version
        self.changedFields = changedFields
        self.syncedEntryCount = syncedEntryCount
        self.replayed = replayed
        self.profile = profile
    }
}

public struct WorkerAttachConflictingEpisode: Equatable, Sendable {
    public let entryId: String
    public let projectId: String
    public let projectName: String

    public init(entryId: String, projectId: String, projectName: String) {
        self.entryId = entryId
        self.projectId = projectId
        self.projectName = projectName
    }
}

public struct WorkerAttachPaymentInput: Equatable, Sendable {
    public let state: String
    public let accountNumber: String?
    public let bankId: String?
    public let bankName: String?
    public let accountHolderName: String?

    public init(
        state: String = "omitted",
        accountNumber: String? = nil,
        bankId: String? = nil,
        bankName: String? = nil,
        accountHolderName: String? = nil
    ) {
        self.state = state
        self.accountNumber = accountNumber
        self.bankId = bankId
        self.bankName = bankName
        self.accountHolderName = accountHolderName
    }
}

public struct WorkerProfileAttachResult: Equatable, Sendable {
    public let outcome: String
    public let created: Bool
    public let replayed: Bool
    public let workerId: String
    public let workerCode: String
    public let entryId: String?
    public let employeeCode: String?
    public let submissionId: String?
    public let submissionState: String
    public let projectId: String
    public let firstWorkDate: String
    public let visible: Bool
    public let intakeConfirmationStatus: String?
    public let intakeConfirmedAt: String?
    public let transferSourceEntryId: String?
    public let conflictingEpisode: WorkerAttachConflictingEpisode?
    public let reconciliationHoldId: String?
    // Temporary Loan fields (PR #101)
    public let assignmentKind: String?
    public let loanHomeEntryId: String?
    public let loanHomeProjectName: String?
    public let countsForRecruitmentKpi: Bool?
    public let activeLoanOutProjectName: String?
    public let pendingLoanTargetEntryId: String?
    public let pendingLoanTargetProjectName: String?
    // Borrowed CCCD fields (PR #132)
    public let isBorrowedId: Bool
    public let borrowedHolderFullName: String?
    public let borrowedHolderCccdMasked: String?

    public var isTemporaryLoan: Bool {
        assignmentKind?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "TEMPORARY_LOAN"
    }

    public var borrowedIdBadgeText: String? {
        BorrowedIdDisplay.formatBadge(
            isBorrowedId: isBorrowedId,
            holderFullName: borrowedHolderFullName,
            holderCccdMasked: borrowedHolderCccdMasked
        )
    }

    public init(
        outcome: String,
        created: Bool,
        replayed: Bool,
        workerId: String,
        workerCode: String,
        entryId: String? = nil,
        employeeCode: String? = nil,
        submissionId: String? = nil,
        submissionState: String = "SUBMITTED",
        projectId: String = "",
        firstWorkDate: String = "",
        visible: Bool = true,
        intakeConfirmationStatus: String? = nil,
        intakeConfirmedAt: String? = nil,
        transferSourceEntryId: String? = nil,
        conflictingEpisode: WorkerAttachConflictingEpisode? = nil,
        reconciliationHoldId: String? = nil,
        assignmentKind: String? = nil,
        loanHomeEntryId: String? = nil,
        loanHomeProjectName: String? = nil,
        countsForRecruitmentKpi: Bool? = nil,
        activeLoanOutProjectName: String? = nil,
        pendingLoanTargetEntryId: String? = nil,
        pendingLoanTargetProjectName: String? = nil,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String? = nil,
        borrowedHolderCccdMasked: String? = nil
    ) {
        self.outcome = outcome
        self.created = created
        self.replayed = replayed
        self.workerId = workerId
        self.workerCode = workerCode
        self.entryId = entryId
        self.employeeCode = employeeCode
        self.submissionId = submissionId
        self.submissionState = submissionState
        self.projectId = projectId
        self.firstWorkDate = firstWorkDate
        self.visible = visible
        self.intakeConfirmationStatus = intakeConfirmationStatus
        self.intakeConfirmedAt = intakeConfirmedAt
        self.transferSourceEntryId = transferSourceEntryId
        self.conflictingEpisode = conflictingEpisode
        self.reconciliationHoldId = reconciliationHoldId
        let cleanKind = assignmentKind?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.assignmentKind = (cleanKind?.isEmpty == false) ? cleanKind?.uppercased() : nil
        self.loanHomeEntryId = loanHomeEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? loanHomeEntryId : nil
        self.loanHomeProjectName = loanHomeProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? loanHomeProjectName : nil
        self.countsForRecruitmentKpi = countsForRecruitmentKpi
        self.activeLoanOutProjectName = activeLoanOutProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? activeLoanOutProjectName : nil
        self.pendingLoanTargetEntryId = pendingLoanTargetEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? pendingLoanTargetEntryId : nil
        self.pendingLoanTargetProjectName = pendingLoanTargetProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? pendingLoanTargetProjectName : nil
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderFullName : nil
        self.borrowedHolderCccdMasked = borrowedHolderCccdMasked?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderCccdMasked : nil
    }
}

public struct NewWorkerEntryDraft: Identifiable, Equatable, Sendable, Codable {
    public var id: String { rowId }
    public var rowId: String

    // Canonical Android fields + backward-compatible iOS properties
    public var projectId: String
    public var duAn: String // projectDisplay
    public var providerType: String // "hrp" | "vendor"
    public var sourceMode: WorkerSourceMode
    public var collaboratorId: String
    public var collaboratorDisplayName: String
    public var recruiterId: String
    public var nguoiTuyen: String // recruiterDisplay
    public var laborTypeKey: String
    public var nganhNghe: String // laborTypeDisplay
    public var ngayVaoLam: String // firstWorkDateUi (dd/MM/yyyy)
    public var trangThai: String // employmentStatusUi ("Đang làm" | "Đang chờ việc")
    public var soCccd: String // cccd (12 digits)
    public var hoTen: String // fullName
    public var gioiTinh: String // genderUi ("" | "Nam" | "Nữ")
    public var sdt: String // phone
    public var queQuan: String // address
    public var ngaySinh: String // birthDateUi (dd/MM/yyyy)
    public var ngayCap: String // cccdIssueDateUi (dd/MM/yyyy)
    public var noiCapCccd: String // national_id_issued_place
    public var soTaiKhoan: String // bankAccountNumber
    public var bankAccountHolder: String // bankAccountHolder
    public var nganHang: String // bankName
    public var ghiChu: String // note
    public var quanLy: String // legacy/optional manager display
    public var portraitFile: LocalAttachmentItem?
    public var cccdFrontFile: LocalAttachmentItem?
    public var cccdBackFile: LocalAttachmentItem?
    public var contractFiles: [LocalAttachmentItem]
    // Phase 4 canonical Worker Identity fields (persisted for restart/offline recovery)
    public var workerId: String?
    public var workerCode: String?
    public var profileVersion: Int?
    public var createIdempotencyKey: String?
    public var patchIdempotencyKey: String?
    public var attachIdempotencyKey: String?
    public var lookupStatus: WorkerLookupStatus
    public var lookupProfile: WorkerProfileSummary?
    public var lookupErrorMessage: String?
    public var reconciliationMessage: String?
    // Temporary Loan & Masked Phone fields (PR #101)
    public var assignmentKind: String
    public var loanHomeEntryId: String?
    public var phoneMasked: Bool
    public var maskedPhoneDisplay: String?
    // Borrowed CCCD fields (PR #132)
    public var allowWithoutNationalId: Bool
    public var isBorrowedId: Bool
    public var borrowedHolderFullName: String
    public var borrowedHolderCccd: String

    public var isTemporaryLoan: Bool {
        assignmentKind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "TEMPORARY_LOAN"
    }

    public var effectiveSourceMode: WorkerSourceMode {
        if providerType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "vendor" {
            return .vendor
        }
        if sourceMode == .ctv || !collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .ctv
        }
        return .hrpDirect
    }

    public mutating func switchSourceMode(to newMode: WorkerSourceMode) {
        let previousMode = effectiveSourceMode
        sourceMode = newMode
        providerType = newMode.apiProviderType
        if newMode != .ctv {
            collaboratorId = ""
            collaboratorDisplayName = ""
        }
        // Changing to/from Vendor invalidates recruiter list (`vendor` vs `hrp`), while `.ctv <-> .hrpDirect` preserves HRP recruiter
        if (previousMode == .vendor) != (newMode == .vendor) {
            recruiterId = ""
            nguoiTuyen = ""
        }
    }

    public mutating func applyTemporaryLoan(loanCandidates: [WorkerLoanHomeCandidate]) {
        assignmentKind = "TEMPORARY_LOAN"
        if loanHomeEntryId == nil || !loanCandidates.contains(where: { $0.entryId == loanHomeEntryId }) {
            loanHomeEntryId = loanCandidates.first?.entryId
        }
        if effectiveSourceMode != .hrpDirect {
            switchSourceMode(to: .hrpDirect)
        }
        if trangThai != "Đang làm" {
            trangThai = "Đang làm"
        }
    }

    public static func defaultTodayDateUi() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter.string(from: Date())
    }

    public var isReadyForSubmit: Bool {
        let hasProject = !duAn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !projectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let cccdDigits = soCccd.filter(\.isNumber)
        let hasIdentity = cccdDigits.count == 12 || !hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isBorrowedId {
            return hasProject && !hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && validateBorrowedIdFields() == nil && !trangThai.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return hasProject && hasIdentity && !trangThai.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func validateBorrowedIdFields() -> String? {
        guard isBorrowedId else { return nil }
        let normalizedName = borrowedHolderFullName
            .precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        if normalizedName.isEmpty || normalizedName.count > 256 ||
            normalizedName.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
            return BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_NAME_REQUIRED"]
                ?? "Vui lòng nhập họ tên người cho mượn CCCD."
        }
        if DirectEntryContract.normalizeCccd12(borrowedHolderCccd) == nil {
            return BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_CCCD_INVALID"]
                ?? "Số CCCD người cho mượn phải gồm đúng 12 chữ số hợp lệ (giữ nguyên số 0 ở đầu)."
        }
        return nil
    }

    public func validateAndroidContractError() -> String? {
        if duAn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && projectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Dự án."
        }
        if nguoiTuyen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && recruiterId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Người tuyển / Vendor."
        }
        if effectiveSourceMode == .ctv && !DirectEntryCatalogCollaborator.isValidId(collaboratorId) {
            return "Vui lòng chọn Cộng tác viên (CTV) đang hoạt động."
        }
        if nganhNghe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Loại hình lao động."
        }
        if ngayVaoLam.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Ngày bắt đầu làm việc."
        }
        let cccdDigits = soCccd.filter(\.isNumber)
        if isBorrowedId {
            if !cccdDigits.isEmpty && DirectEntryContract.normalizeCccd12(soCccd) == nil {
                return BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                    ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ)."
            }
            if hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Vui lòng nhập họ và tên người lao động."
            }
            if let borrowedErr = validateBorrowedIdFields() {
                return borrowedErr
            }
        } else if cccdDigits.count != 12 {
            return "Số CCCD bắt buộc gồm đúng 12 chữ số."
        }
        if let bankErr = DirectEntryContract.validatePaymentAccountNumber(soTaiKhoan, allowEmpty: true) {
            return bankErr
        }
        return nil
    }

    public func validateIntakeError(isLegacyMode: Bool) -> String? {
        if isLegacyMode {
            return validateAndroidContractError()
        }

        // Step 1: Validate 12-digit CCCD & canonical lookup status FIRST
        // When `allowWithoutNationalId == true` and own CCCD is empty, allow creating root profile without 12-digit CCCD.
        let cccdDigits = soCccd.filter { $0.isASCII && $0.isNumber }
        let skipOwnCccdLookup = allowWithoutNationalId && cccdDigits.isEmpty
        if skipOwnCccdLookup {
            if (workerId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Vui lòng nhập họ và tên người lao động để tạo hồ sơ gốc."
            }
        } else {
            if cccdDigits.count != 12 {
                return "Số CCCD bắt buộc gồm đúng 12 chữ số."
            }
            if !DirectEntryContract.isValidCccd12(cccdDigits) {
                return BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                    ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ)."
            }

            switch lookupStatus {
            case .idle:
                return "Vui lòng hoàn tất tra cứu số CCCD trước khi lưu."
            case .loading:
                return "Đang tra cứu hồ sơ gốc theo số CCCD, vui lòng chờ hoàn tất."
            case .needsReconciliation:
                let msg = (reconciliationMessage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return msg.isEmpty ? "Hồ sơ CCCD này đang chờ đối chiếu định danh, chưa thể lưu cấp mới." : msg
            case .networkError:
                let msg = (lookupErrorMessage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return msg.isEmpty ? "Chưa thể tra cứu CCCD do lỗi kết nối. Vui lòng bấm Thử lại tra cứu." : msg
            case .existing:
                if (workerId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return "Không tìm thấy mã hồ sơ gốc từ kết quả tra cứu CCCD. Vui lòng tra cứu lại."
                }
            case .notFound:
                if hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return "Vui lòng nhập họ và tên người lao động để tạo hồ sơ gốc."
                }
            }
        }

        // Step 2: Validate Project Attach fields
        if duAn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && projectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Dự án."
        }
        if nguoiTuyen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && recruiterId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Người tuyển / Vendor."
        }
        if effectiveSourceMode == .ctv && !DirectEntryCatalogCollaborator.isValidId(collaboratorId) {
            return "Vui lòng chọn Cộng tác viên (CTV) đang hoạt động."
        }
        if nganhNghe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Loại hình lao động."
        }
        if ngayVaoLam.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Ngày bắt đầu làm việc."
        }
        if isTemporaryLoan && (loanHomeEntryId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Vui lòng chọn Dự án gốc đang làm việc cho tăng cường tạm thời."
        }
        if let borrowedErr = validateBorrowedIdFields() {
            return borrowedErr
        }
        if let bankErr = DirectEntryContract.validatePaymentAccountNumber(soTaiKhoan, allowEmpty: true) {
            return bankErr
        }
        return nil
    }

    public func isReadyForIntake(isLegacyMode: Bool) -> Bool {
        if isLegacyMode {
            return isReadyForSubmit
        }
        return validateIntakeError(isLegacyMode: false) == nil
            && !trangThai.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    enum CodingKeys: String, CodingKey {
        case rowId, projectId, duAn, providerType, sourceMode, collaboratorId, collaboratorDisplayName
        case recruiterId, nguoiTuyen, laborTypeKey, nganhNghe, ngayVaoLam, trangThai, soCccd, hoTen
        case gioiTinh, sdt, queQuan, ngaySinh, ngayCap, noiCapCccd, soTaiKhoan, bankAccountHolder, nganHang
        case ghiChu, quanLy, portraitFile, cccdFrontFile, cccdBackFile, contractFiles
        case workerId, workerCode, profileVersion
        case createIdempotencyKey, patchIdempotencyKey, attachIdempotencyKey
        case lookupStatus, lookupProfile, lookupErrorMessage, reconciliationMessage
        case assignmentKind, loanHomeEntryId, phoneMasked, maskedPhoneDisplay
        case allowWithoutNationalId, isBorrowedId, borrowedHolderFullName, borrowedHolderCccd
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.rowId = try c.decodeIfPresent(String.self, forKey: .rowId) ?? UUID().uuidString
        self.projectId = try c.decodeIfPresent(String.self, forKey: .projectId) ?? ""
        self.duAn = try c.decodeIfPresent(String.self, forKey: .duAn) ?? ""
        let rawProvider = try c.decodeIfPresent(String.self, forKey: .providerType) ?? "hrp"
        let cleanProvider = rawProvider.lowercased() == "vendor" ? "vendor" : "hrp"
        let decodedCollabId = try c.decodeIfPresent(String.self, forKey: .collaboratorId) ?? ""
        let decodedSource = try c.decodeIfPresent(WorkerSourceMode.self, forKey: .sourceMode)
            ?? WorkerSourceMode.resolve(providerType: cleanProvider, collaboratorId: decodedCollabId)
        self.sourceMode = decodedSource
        self.providerType = decodedSource.apiProviderType
        self.collaboratorId = decodedSource == .ctv ? decodedCollabId : ""
        self.collaboratorDisplayName = decodedSource == .ctv
            ? (try c.decodeIfPresent(String.self, forKey: .collaboratorDisplayName) ?? "")
            : ""
        self.recruiterId = try c.decodeIfPresent(String.self, forKey: .recruiterId) ?? ""
        self.nguoiTuyen = try c.decodeIfPresent(String.self, forKey: .nguoiTuyen) ?? ""
        let rawLt = try c.decodeIfPresent(String.self, forKey: .laborTypeKey) ?? "SEASONAL"
        self.laborTypeKey = rawLt.isEmpty ? "SEASONAL" : rawLt
        let rawNg = try c.decodeIfPresent(String.self, forKey: .nganhNghe) ?? "Thời vụ"
        self.nganhNghe = rawNg.isEmpty ? "Thời vụ" : rawNg
        let rawStart = try c.decodeIfPresent(String.self, forKey: .ngayVaoLam) ?? ""
        self.ngayVaoLam = rawStart.isEmpty ? Self.defaultTodayDateUi() : rawStart
        self.trangThai = try c.decodeIfPresent(String.self, forKey: .trangThai) ?? "Đang làm"
        self.soCccd = try c.decodeIfPresent(String.self, forKey: .soCccd) ?? ""
        self.hoTen = try c.decodeIfPresent(String.self, forKey: .hoTen) ?? ""
        self.gioiTinh = try c.decodeIfPresent(String.self, forKey: .gioiTinh) ?? ""
        self.sdt = try c.decodeIfPresent(String.self, forKey: .sdt) ?? ""
        self.queQuan = try c.decodeIfPresent(String.self, forKey: .queQuan) ?? ""
        self.ngaySinh = try c.decodeIfPresent(String.self, forKey: .ngaySinh) ?? ""
        self.ngayCap = try c.decodeIfPresent(String.self, forKey: .ngayCap) ?? ""
        self.noiCapCccd = try c.decodeIfPresent(String.self, forKey: .noiCapCccd) ?? ""
        self.soTaiKhoan = try c.decodeIfPresent(String.self, forKey: .soTaiKhoan) ?? ""
        self.bankAccountHolder = try c.decodeIfPresent(String.self, forKey: .bankAccountHolder) ?? ""
        self.nganHang = try c.decodeIfPresent(String.self, forKey: .nganHang) ?? ""
        self.ghiChu = try c.decodeIfPresent(String.self, forKey: .ghiChu) ?? ""
        self.quanLy = try c.decodeIfPresent(String.self, forKey: .quanLy) ?? ""
        self.portraitFile = try c.decodeIfPresent(LocalAttachmentItem.self, forKey: .portraitFile)
        self.cccdFrontFile = try c.decodeIfPresent(LocalAttachmentItem.self, forKey: .cccdFrontFile)
        self.cccdBackFile = try c.decodeIfPresent(LocalAttachmentItem.self, forKey: .cccdBackFile)
        self.contractFiles = try c.decodeIfPresent([LocalAttachmentItem].self, forKey: .contractFiles) ?? []
        self.workerId = try c.decodeIfPresent(String.self, forKey: .workerId)
        self.workerCode = try c.decodeIfPresent(String.self, forKey: .workerCode)
        self.profileVersion = try c.decodeIfPresent(Int.self, forKey: .profileVersion)
        self.createIdempotencyKey = try c.decodeIfPresent(String.self, forKey: .createIdempotencyKey)
        self.patchIdempotencyKey = try c.decodeIfPresent(String.self, forKey: .patchIdempotencyKey)
        self.attachIdempotencyKey = try c.decodeIfPresent(String.self, forKey: .attachIdempotencyKey)
        let decodedLookupStatus = try c.decodeIfPresent(WorkerLookupStatus.self, forKey: .lookupStatus) ?? .idle
        self.lookupStatus = decodedLookupStatus == .loading ? .idle : decodedLookupStatus
        self.lookupProfile = try c.decodeIfPresent(WorkerProfileSummary.self, forKey: .lookupProfile)
        self.lookupErrorMessage = try c.decodeIfPresent(String.self, forKey: .lookupErrorMessage)
        self.reconciliationMessage = try c.decodeIfPresent(String.self, forKey: .reconciliationMessage)
        let decodedKind = try c.decodeIfPresent(String.self, forKey: .assignmentKind) ?? "STANDARD"
        self.assignmentKind = decodedKind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "STANDARD" : decodedKind
        self.loanHomeEntryId = try c.decodeIfPresent(String.self, forKey: .loanHomeEntryId)
        self.phoneMasked = try c.decodeIfPresent(Bool.self, forKey: .phoneMasked) ?? false
        self.maskedPhoneDisplay = try c.decodeIfPresent(String.self, forKey: .maskedPhoneDisplay)
        self.allowWithoutNationalId = try c.decodeIfPresent(Bool.self, forKey: .allowWithoutNationalId) ?? false
        let decodedIsBorrowed = try c.decodeIfPresent(Bool.self, forKey: .isBorrowedId) ?? false
        self.isBorrowedId = decodedIsBorrowed
        self.borrowedHolderFullName = decodedIsBorrowed
            ? (try c.decodeIfPresent(String.self, forKey: .borrowedHolderFullName) ?? "")
            : ""
        self.borrowedHolderCccd = decodedIsBorrowed
            ? (try c.decodeIfPresent(String.self, forKey: .borrowedHolderCccd) ?? "")
            : ""
    }

    public init(
        rowId: String = UUID().uuidString,
        projectId: String = "",
        hoTen: String = "",
        soCccd: String = "",
        duAn: String = "",
        providerType: String = "hrp",
        sourceMode: WorkerSourceMode? = nil,
        collaboratorId: String = "",
        collaboratorDisplayName: String = "",
        recruiterId: String = "",
        laborTypeKey: String = "SEASONAL",
        trangThai: String = "Đang làm",
        sdt: String = "",
        ngaySinh: String = "",
        gioiTinh: String = "",
        ngayCap: String = "",
        noiCapCccd: String = "",
        ngayVaoLam: String = NewWorkerEntryDraft.defaultTodayDateUi(),
        quanLy: String = "",
        nguoiTuyen: String = "",
        nganhNghe: String = "Thời vụ",
        queQuan: String = "",
        ghiChu: String = "",
        soTaiKhoan: String = "",
        bankAccountHolder: String = "",
        nganHang: String = "",
        portraitFile: LocalAttachmentItem? = nil,
        cccdFrontFile: LocalAttachmentItem? = nil,
        cccdBackFile: LocalAttachmentItem? = nil,
        contractFiles: [LocalAttachmentItem] = [],
        workerId: String? = nil,
        workerCode: String? = nil,
        profileVersion: Int? = nil,
        createIdempotencyKey: String? = nil,
        patchIdempotencyKey: String? = nil,
        attachIdempotencyKey: String? = nil,
        lookupStatus: WorkerLookupStatus = .idle,
        lookupProfile: WorkerProfileSummary? = nil,
        lookupErrorMessage: String? = nil,
        reconciliationMessage: String? = nil,
        assignmentKind: String = "STANDARD",
        loanHomeEntryId: String? = nil,
        phoneMasked: Bool = false,
        maskedPhoneDisplay: String? = nil,
        allowWithoutNationalId: Bool = false,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String = "",
        borrowedHolderCccd: String = ""
    ) {
        self.rowId = rowId
        self.projectId = projectId
        self.hoTen = hoTen
        self.soCccd = soCccd
        self.duAn = duAn
        let cleanCollab = collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSource = sourceMode ?? WorkerSourceMode.resolve(providerType: providerType, collaboratorId: cleanCollab)
        self.sourceMode = resolvedSource
        self.providerType = resolvedSource.apiProviderType
        self.collaboratorId = resolvedSource == .ctv ? cleanCollab : ""
        self.collaboratorDisplayName = resolvedSource == .ctv ? collaboratorDisplayName : ""
        self.recruiterId = recruiterId
        self.laborTypeKey = laborTypeKey.isEmpty ? "SEASONAL" : laborTypeKey
        self.trangThai = trangThai
        self.sdt = sdt
        self.ngaySinh = ngaySinh
        self.gioiTinh = gioiTinh
        self.ngayCap = ngayCap
        self.noiCapCccd = noiCapCccd
        self.ngayVaoLam = ngayVaoLam.isEmpty ? Self.defaultTodayDateUi() : ngayVaoLam
        self.quanLy = quanLy
        self.nguoiTuyen = nguoiTuyen
        self.nganhNghe = nganhNghe.isEmpty ? "Thời vụ" : nganhNghe
        self.queQuan = queQuan
        self.ghiChu = ghiChu
        self.soTaiKhoan = soTaiKhoan
        self.bankAccountHolder = bankAccountHolder
        self.nganHang = nganHang
        self.portraitFile = portraitFile
        self.cccdFrontFile = cccdFrontFile
        self.cccdBackFile = cccdBackFile
        self.contractFiles = contractFiles
        self.workerId = workerId
        self.workerCode = workerCode
        self.profileVersion = profileVersion
        self.createIdempotencyKey = createIdempotencyKey
        self.patchIdempotencyKey = patchIdempotencyKey
        self.attachIdempotencyKey = attachIdempotencyKey
        self.lookupStatus = lookupStatus
        self.lookupProfile = lookupProfile
        self.lookupErrorMessage = lookupErrorMessage
        self.reconciliationMessage = reconciliationMessage
        let cleanKind = assignmentKind.trimmingCharacters(in: .whitespacesAndNewlines)
        self.assignmentKind = cleanKind.isEmpty ? "STANDARD" : cleanKind
        self.loanHomeEntryId = loanHomeEntryId
        self.phoneMasked = phoneMasked
        self.maskedPhoneDisplay = maskedPhoneDisplay
        self.allowWithoutNationalId = allowWithoutNationalId
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName
        self.borrowedHolderCccd = borrowedHolderCccd
    }
}

public enum DirectEntryDraftStore {
    private static let keyPrefix = "hrpbi.direct_entry.drafts.v1."

    private static func storageKey(forUserId userId: String) -> String {
        let clean = userId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return keyPrefix + (clean.isEmpty ? "anonymous" : clean)
    }

    public static func save(
        _ drafts: [NewWorkerEntryDraft],
        forUserId userId: String,
        defaults: UserDefaults = .standard
    ) {
        let key = storageKey(forUserId: userId)
        guard !drafts.isEmpty else {
            defaults.removeObject(forKey: key)
            return
        }
        if let encoded = try? JSONEncoder().encode(drafts) {
            defaults.set(encoded, forKey: key)
        }
    }

    public static func load(
        forUserId userId: String,
        defaults: UserDefaults = .standard
    ) -> [NewWorkerEntryDraft] {
        let key = storageKey(forUserId: userId)
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([NewWorkerEntryDraft].self, from: data) else {
            return []
        }
        return decoded
    }

    public static func clear(forUserId userId: String, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey(forUserId: userId))
    }
}

public struct DirectEntryAssigneeOptions: Equatable, Sendable {
    public let projects: [String]
    public let managers: [String]
    public let recruiters: [String]
    public let banks: [String]
    public let catalogProjects: [DirectEntryCatalogProject]
    public let catalogRecruiters: [DirectEntryCatalogRecruiter]
    public let catalogCollaborators: [DirectEntryCatalogCollaborator]
    public let supportsCollaborators: Bool
    public let catalogBanks: [DirectEntryCatalogBank]
    public let catalogLaborTypes: [DirectEntryCatalogLaborType]

    public var activeCollaborators: [DirectEntryCatalogCollaborator] {
        catalogCollaborators.filter(\.active)
    }

    public static let fallbackLaborTypes: [DirectEntryCatalogLaborType] = [
        DirectEntryCatalogLaborType(laborTypeKey: "SEASONAL", displayName: "Thời vụ", sortOrder: 10),
        DirectEntryCatalogLaborType(laborTypeKey: "OFFICIAL", displayName: "Chính thức", sortOrder: 20)
    ]

    public init(
        projects: [String] = [],
        managers: [String] = [],
        recruiters: [String] = [],
        banks: [String] = [],
        catalogProjects: [DirectEntryCatalogProject] = [],
        catalogRecruiters: [DirectEntryCatalogRecruiter] = [],
        catalogCollaborators: [DirectEntryCatalogCollaborator] = [],
        supportsCollaborators: Bool = false,
        catalogBanks: [DirectEntryCatalogBank] = [],
        catalogLaborTypes: [DirectEntryCatalogLaborType] = DirectEntryAssigneeOptions.fallbackLaborTypes
    ) {
        self.projects = projects
        self.managers = managers
        self.recruiters = recruiters
        self.banks = banks
        self.catalogProjects = catalogProjects
        self.catalogRecruiters = catalogRecruiters
        self.catalogCollaborators = catalogCollaborators
        self.supportsCollaborators = supportsCollaborators
        self.catalogBanks = catalogBanks
        self.catalogLaborTypes = catalogLaborTypes.isEmpty ? Self.fallbackLaborTypes : catalogLaborTypes
    }
}

public struct DirectEntryBatchHistoryItem: Identifiable, Equatable, Sendable {
    public var id: Int64 { batchId }
    public let batchId: Int64
    public let submissionIdUuid: String
    public let status: String
    public let totalRows: Int
    public let approvedRows: Int
    public let pendingRows: Int
    public let createdAt: String

    public init(
        batchId: Int64,
        submissionIdUuid: String = "",
        status: String = "COMPLETED",
        totalRows: Int = 0,
        approvedRows: Int = 0,
        pendingRows: Int = 0,
        createdAt: String = ""
    ) {
        self.batchId = batchId
        self.submissionIdUuid = submissionIdUuid
        self.status = status
        self.totalRows = totalRows
        self.approvedRows = approvedRows
        self.pendingRows = pendingRows
        self.createdAt = createdAt
    }
}

public struct OwnSubmissionsPage: Equatable, Sendable {
    public let items: [DirectEntryBatchHistoryItem]
    public let nextCursor: String?
    public let hasMore: Bool

    public init(
        items: [DirectEntryBatchHistoryItem] = [],
        nextCursor: String? = nil,
        hasMore: Bool = false
    ) {
        self.items = items
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }
}

public struct DirectEntryDuplicateCandidate: Identifiable, Equatable, Sendable {
    public let id: String
    public let cccd: String
    public let hoTen: String
    public let duAn: String
    public let maNld: String
    public let trangThai: String

    public init(
        id: String = UUID().uuidString,
        cccd: String,
        hoTen: String,
        duAn: String,
        maNld: String = "",
        trangThai: String = ""
    ) {
        self.id = id
        self.cccd = cccd
        self.hoTen = hoTen
        self.duAn = duAn
        self.maNld = maNld
        self.trangThai = trangThai
    }
}

public struct DirectEntryBatchSubmitOutcome: Equatable, Sendable {
    public let batchId: Int64
    public let submissionIdUuid: String
    public let createdCount: Int
    public let entryIdByRowId: [String: Int64]
    public let entryIdUuidByRowId: [String: String]

    public init(
        batchId: Int64 = 0,
        submissionIdUuid: String = "",
        createdCount: Int,
        entryIdByRowId: [String: Int64] = [:],
        entryIdUuidByRowId: [String: String] = [:]
    ) {
        self.batchId = batchId
        self.submissionIdUuid = submissionIdUuid
        self.createdCount = createdCount
        self.entryIdByRowId = entryIdByRowId
        self.entryIdUuidByRowId = entryIdUuidByRowId
    }
}

public struct WorkerItem: Identifiable, Equatable, Sendable {
    public var id: String { maNld }
    public let entryId: String
    public let maNld: String
    public let employeeCode: String
    public let entryVersion: Int
    public let hoTen: String
    public let duAn: String
    public let quanLy: String
    public let nguoiTuyen: String
    public let ngayVaoLam: String
    public let ngayNghiViec: String
    public let trangThai: String
    public let sdt: String
    public let soCccd: String
    public let ngaySinh: String
    public let gioiTinh: String
    public let queQuan: String
    public let ngayCap: String
    public let noiCapCccd: String
    public var ngayCapCccd: String { ngayCap }
    public let nganhNghe: String
    public let nhom: String
    public let soTaiKhoan: String
    public let nganHang: String
    public let chuTaiKhoan: String
    public let ghiChu: String
    public let lyDoNghi: String
    public let phanLoaiNghi: String
    public var contractFileUrl: String?
    public var cccdFrontUrl: String?
    public var cccdBackUrl: String?
    public let uploaderCode: String
    public let canView: Bool
    public let canProposeChange: Bool
    public var canDirectEdit: Bool
    public let isProjectManager: Bool
    public let projectId: String
    public let recruiterId: String
    public let laborTypeKey: String
    public let employmentStatusCode: String
    public let employmentEffectiveDate: String
    public let teamId: String
    public let providerType: String
    public let collaboratorId: String?
    public let collaboratorDisplayName: String?
    // Additive Phase 4 Worker Identity fields
    public let workerId: String?
    public let workerCode: String?
    public let workerProfileVersion: Int?
    public let intakeConfirmationStatus: String?
    public let intakeConfirmedAt: String?
    public let transferSourceEntryId: String?
    public let inheritedFromEntryId: String?
    // Masked Phone & Temporary Loan fields (PR #101)
    public let phoneMasked: Bool
    public let assignmentKind: String?
    public let loanHomeEntryId: String?
    public let loanHomeProjectName: String?
    public let countsForRecruitmentKpi: Bool?
    public let activeLoanOutProjectName: String?
    public let pendingLoanTargetEntryId: String?
    public let pendingLoanTargetProjectName: String?
    // Borrowed CCCD fields (PR #132)
    public let isBorrowedId: Bool
    public let borrowedHolderFullName: String?
    public let borrowedHolderCccdMasked: String?
    // Smart off-date & subsequent episode fields (PR #139 / PR #140)
    public let suggestedOffDate: String?
    public let subsequentEpisodeFirstWorkDate: String?
    public let subsequentEpisodeProjectName: String?
    // Root profile audit fields when surfaced on unassigned root rows
    public let createdByDisplayName: String?
    public let createdAt: String?
    // PR #142 BoD/Admin Episode Deletion capability
    public let canAdminDeleteEpisode: Bool

    public var isTemporaryLoan: Bool {
        assignmentKind?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "TEMPORARY_LOAN"
    }

    public var borrowedIdBadgeText: String? {
        BorrowedIdDisplay.formatBadge(
            isBorrowedId: isBorrowedId,
            holderFullName: borrowedHolderFullName,
            holderCccdMasked: borrowedHolderCccdMasked
        )
    }

    public var employmentStatusLabel: String {
        switch employmentStatusCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "ON": return "Đang làm"
        case "UNCONFIRMED": return "Đang chờ việc"
        case "OFF": return "Đã nghỉ"
        default: return trangThai.isEmpty ? "Đang làm" : trangThai
        }
    }

    public var intakeConfirmationLabel: String? {
        switch (intakeConfirmationStatus ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PENDING": return "Chờ xác nhận"
        case "CONFIRMED": return "Đã xác nhận"
        default: return nil
        }
    }

    public var isPendingIntakeConfirmation: Bool {
        (intakeConfirmationStatus ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "PENDING"
    }

    public var resolvedSourceMode: WorkerSourceMode {
        WorkerSourceMode.resolve(providerType: providerType, collaboratorId: collaboratorId)
    }

    public var sourceDisplayLabel: String {
        resolvedSourceMode.shortDisplayTitle
    }

    public var resolvedCollaboratorDisplay: String? {
        guard resolvedSourceMode == .ctv else { return nil }
        let name = (collaboratorDisplayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        let cid = (collaboratorId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return cid.isEmpty ? nil : cid
    }

    public static func isUuidLike(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count == 36 && trimmed.filter({ $0 == "-" }).count == 4 {
            return true
        }
        return UUID(uuidString: trimmed) != nil
    }

    public var displayEmployeeCode: String {
        let cleanEmp = employeeCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEmp.isEmpty && !Self.isUuidLike(cleanEmp) {
            return cleanEmp
        }
        let cleanMa = maNld.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanMa.isEmpty && !Self.isUuidLike(cleanMa) {
            return cleanMa
        }
        return ""
    }

    public var canonicalDedupeKey: String {
        let explicit = entryId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !explicit.isEmpty {
            return explicit
        }
        return maNld.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public init(
        entryId: String = "",
        maNld: String,
        employeeCode: String = "",
        entryVersion: Int = 1,
        hoTen: String = "",
        duAn: String = "",
        quanLy: String = "",
        nguoiTuyen: String = "",
        ngayVaoLam: String = "",
        ngayNghiViec: String = "",
        trangThai: String = "Đang làm việc",
        sdt: String = "",
        soCccd: String = "",
        ngaySinh: String = "",
        gioiTinh: String = "",
        queQuan: String = "",
        ngayCap: String = "",
        noiCapCccd: String = "",
        nganhNghe: String = "",
        nhom: String = "",
        soTaiKhoan: String = "",
        nganHang: String = "",
        chuTaiKhoan: String = "",
        ghiChu: String = "",
        lyDoNghi: String = "",
        phanLoaiNghi: String = "",
        contractFileUrl: String? = nil,
        cccdFrontUrl: String? = nil,
        cccdBackUrl: String? = nil,
        uploaderCode: String = "",
        canView: Bool = true,
        canProposeChange: Bool = false,
        canDirectEdit: Bool = false,
        isProjectManager: Bool = false,
        projectId: String = "",
        recruiterId: String = "",
        laborTypeKey: String = "",
        employmentStatusCode: String = "ON",
        employmentEffectiveDate: String = "",
        teamId: String = "",
        providerType: String = "",
        collaboratorId: String? = nil,
        collaboratorDisplayName: String? = nil,
        workerId: String? = nil,
        workerCode: String? = nil,
        workerProfileVersion: Int? = nil,
        intakeConfirmationStatus: String? = nil,
        intakeConfirmedAt: String? = nil,
        transferSourceEntryId: String? = nil,
        inheritedFromEntryId: String? = nil,
        phoneMasked: Bool = false,
        assignmentKind: String? = nil,
        loanHomeEntryId: String? = nil,
        loanHomeProjectName: String? = nil,
        countsForRecruitmentKpi: Bool? = nil,
        activeLoanOutProjectName: String? = nil,
        pendingLoanTargetEntryId: String? = nil,
        pendingLoanTargetProjectName: String? = nil,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String? = nil,
        borrowedHolderCccdMasked: String? = nil,
        suggestedOffDate: String? = nil,
        subsequentEpisodeFirstWorkDate: String? = nil,
        subsequentEpisodeProjectName: String? = nil,
        createdByDisplayName: String? = nil,
        createdAt: String? = nil,
        canAdminDeleteEpisode: Bool = false
    ) {
        self.entryId = entryId
        self.maNld = maNld
        self.employeeCode = employeeCode
        self.entryVersion = entryVersion
        self.hoTen = hoTen
        self.duAn = duAn
        self.quanLy = quanLy
        self.nguoiTuyen = nguoiTuyen
        self.ngayVaoLam = ngayVaoLam
        self.ngayNghiViec = ngayNghiViec
        self.trangThai = trangThai
        self.sdt = sdt
        self.soCccd = soCccd
        self.ngaySinh = ngaySinh
        self.gioiTinh = gioiTinh
        self.queQuan = queQuan
        self.ngayCap = ngayCap
        self.noiCapCccd = noiCapCccd
        self.nganhNghe = nganhNghe
        self.nhom = nhom
        self.soTaiKhoan = soTaiKhoan
        self.nganHang = nganHang
        self.chuTaiKhoan = chuTaiKhoan
        self.ghiChu = ghiChu
        self.lyDoNghi = lyDoNghi
        self.phanLoaiNghi = phanLoaiNghi
        self.contractFileUrl = contractFileUrl
        self.cccdFrontUrl = cccdFrontUrl
        self.cccdBackUrl = cccdBackUrl
        self.uploaderCode = uploaderCode
        self.canView = canView
        self.canProposeChange = canProposeChange
        self.canDirectEdit = canDirectEdit
        self.isProjectManager = isProjectManager
        self.projectId = projectId
        self.recruiterId = recruiterId
        self.laborTypeKey = laborTypeKey
        self.employmentStatusCode = employmentStatusCode
        self.employmentEffectiveDate = employmentEffectiveDate
        self.teamId = teamId
        self.providerType = providerType
        let cleanCollabId = collaboratorId?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.collaboratorId = (cleanCollabId?.isEmpty == false && cleanCollabId != "__system_vendor__") ? cleanCollabId : nil
        let cleanCollabName = collaboratorDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.collaboratorDisplayName = (cleanCollabName?.isEmpty == false) ? cleanCollabName : nil
        self.workerId = workerId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? workerId : nil
        self.workerCode = workerCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? workerCode : nil
        self.workerProfileVersion = workerProfileVersion
        self.intakeConfirmationStatus = intakeConfirmationStatus?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? intakeConfirmationStatus?.uppercased() : nil
        self.intakeConfirmedAt = intakeConfirmedAt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? intakeConfirmedAt : nil
        self.transferSourceEntryId = transferSourceEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? transferSourceEntryId : nil
        self.inheritedFromEntryId = inheritedFromEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? inheritedFromEntryId : nil
        self.phoneMasked = phoneMasked
        let cleanKind = assignmentKind?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.assignmentKind = (cleanKind?.isEmpty == false) ? cleanKind?.uppercased() : nil
        self.loanHomeEntryId = loanHomeEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? loanHomeEntryId : nil
        self.loanHomeProjectName = loanHomeProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? loanHomeProjectName : nil
        self.countsForRecruitmentKpi = countsForRecruitmentKpi
        self.activeLoanOutProjectName = activeLoanOutProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? activeLoanOutProjectName : nil
        self.pendingLoanTargetEntryId = pendingLoanTargetEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? pendingLoanTargetEntryId : nil
        self.pendingLoanTargetProjectName = pendingLoanTargetProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? pendingLoanTargetProjectName : nil
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderFullName : nil
        self.borrowedHolderCccdMasked = borrowedHolderCccdMasked?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderCccdMasked : nil
        let cleanSuggestedOff = suggestedOffDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.suggestedOffDate = (cleanSuggestedOff?.isEmpty == false) ? cleanSuggestedOff : nil
        let cleanNextStart = subsequentEpisodeFirstWorkDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.subsequentEpisodeFirstWorkDate = (cleanNextStart?.isEmpty == false) ? cleanNextStart : nil
        let cleanNextProj = subsequentEpisodeProjectName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.subsequentEpisodeProjectName = (cleanNextProj?.isEmpty == false) ? cleanNextProj : nil
        let cleanCreatedBy = createdByDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdByDisplayName = (cleanCreatedBy?.isEmpty == false) ? cleanCreatedBy : nil
        let cleanCreatedAt = createdAt?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdAt = (cleanCreatedAt?.isEmpty == false) ? cleanCreatedAt : nil
        self.canAdminDeleteEpisode = canAdminDeleteEpisode
    }
}

// MARK: - Direct Edit Worker Profile Models & VietQR 60-Bank Catalog

public typealias WorkerDocumentItem = WorkerDocumentSummary

public struct WorkerDocumentSummary: Identifiable, Equatable, Sendable {
    public var id: String { documentType }
    public let documentType: String
    public var docType: String { documentType }
    public let uploadStatus: String
    public let fileVersion: Int
    public let downloadPath: String?
    public let previewPath: String?
    public let hasFile: Bool
    public let inheritedFromEntryId: String?

    public init(
        documentType: String,
        uploadStatus: String = "READY",
        fileVersion: Int = 1,
        downloadPath: String? = nil,
        previewPath: String? = nil,
        hasFile: Bool = true,
        inheritedFromEntryId: String? = nil
    ) {
        self.documentType = documentType
        self.uploadStatus = uploadStatus
        self.fileVersion = fileVersion
        self.downloadPath = downloadPath
        self.previewPath = previewPath
        self.hasFile = hasFile
        self.inheritedFromEntryId = inheritedFromEntryId
    }
}

public struct WorkerEntryDetail: Equatable, Sendable {
    public let entryId: String
    public var entryIdUuid: String { entryId }
    public let submissionId: String
    public var version: Int
    public var entryVersion: Int {
        get { version }
        set { version = newValue }
    }
    public let projectId: String
    public let projectDisplay: String
    public let firstWorkDate: String
    public let employeeCode: String
    public var maNld: String { employeeCode }
    public let recruiterId: String
    public let recruiterDisplay: String
    public let teamId: String?
    public let providerType: String
    public let collaboratorId: String?
    public let collaboratorDisplayName: String?
    public let laborType: String
    public let laborTypeDisplay: String
    public let displayName: String
    public var hoTen: String { displayName }
    public let gender: String?
    public let dateOfBirth: String?
    public var ngaySinh: String { DirectEntryContract.isoDateToUiDate(dateOfBirth ?? "") }
    public var ngayVaoLam: String { DirectEntryContract.isoDateToUiDate(firstWorkDate) }
    public let nationalId: String?
    public let nationalIdIssuedAt: String?
    public let nationalIdIssuedPlace: String?
    public let address: String?
    public let phone: String?
    public let generalNote: String?
    public let paymentState: String
    public let bankId: String?
    public let bankName: String?
    public let rawBankName: String?
    public let accountNumber: String?
    public let accountHolderName: String?
    public let employmentStatus: String
    public let employmentEffectiveDate: String
    public let employmentStatusVersion: Int
    public let employmentLeaveDate: String?
    public let employmentLeaveReason: String?
    public var leaveDate: String? { employmentLeaveDate }
    public var leaveReason: String? { employmentLeaveReason }
    public let portraitPreviewPath: String?
    public let portraitDownloadPath: String?
    public let documents: [WorkerDocumentSummary]
    public let workerDetailsStates: [String: String]
    public let fileVersions: [String: Int]
    public let canDirectEdit: Bool
    public let canAdminDeleteEpisode: Bool
    // Additive Phase 4 Worker Identity fields
    public let workerId: String?
    public let workerCode: String?
    public let workerProfileVersion: Int?
    public let intakeConfirmationStatus: String?
    public let intakeConfirmedAt: String?
    public let transferSourceEntryId: String?
    public let inheritedFromEntryId: String?
    // Masked Phone & Temporary Loan fields (PR #101)
    public let phoneMasked: Bool
    public let assignmentKind: String?
    public let loanHomeEntryId: String?
    public let loanHomeProjectName: String?
    public let countsForRecruitmentKpi: Bool?
    public let activeLoanOutProjectName: String?
    public let pendingLoanTargetEntryId: String?
    public let pendingLoanTargetProjectName: String?
    // Borrowed CCCD fields (PR #132)
    public let isBorrowedId: Bool
    public let borrowedHolderFullName: String?
    public let borrowedHolderCccdMasked: String?
    public let borrowedHolderCccd: String?
    // Smart off-date & subsequent episode fields (PR #139 / PR #140)
    public let suggestedOffDate: String?
    public let subsequentEpisodeFirstWorkDate: String?
    public let subsequentEpisodeProjectName: String?

    public var isTemporaryLoan: Bool {
        assignmentKind?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "TEMPORARY_LOAN"
    }

    public var borrowedIdBadgeText: String? {
        BorrowedIdDisplay.formatBadge(
            isBorrowedId: isBorrowedId,
            holderFullName: borrowedHolderFullName,
            holderCccdMasked: borrowedHolderCccdMasked,
            holderCccd: borrowedHolderCccd
        )
    }

    public var resolvedSourceMode: WorkerSourceMode {
        WorkerSourceMode.resolve(providerType: providerType, collaboratorId: collaboratorId)
    }

    public var sourceDisplayLabel: String {
        resolvedSourceMode.shortDisplayTitle
    }

    public var resolvedCollaboratorDisplay: String? {
        guard resolvedSourceMode == .ctv else { return nil }
        let name = (collaboratorDisplayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        let cid = (collaboratorId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return cid.isEmpty ? nil : cid
    }

    // Vietnamese UI convenience aliases for read-only detail display
    public var soCccd: String { nationalId ?? "" }
    public var gioiTinh: String {
        switch (gender ?? "").uppercased() {
        case "MALE", "NAM": return "Nam"
        case "FEMALE", "NỮ", "NU": return "Nữ"
        default: return gender ?? ""
        }
    }
    public var ngayCapCccd: String { DirectEntryContract.isoDateToUiDate(nationalIdIssuedAt ?? "") }
    public var noiCapCccd: String { nationalIdIssuedPlace ?? "" }
    public var queQuan: String { address ?? "" }
    public var sdt: String { phone ?? "" }
    public var duAn: String { projectDisplay }
    public var nganhNghe: String { laborTypeDisplay }
    public var nguoiTuyen: String { recruiterDisplay }
    public var trangThaiLabel: String {
        switch employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "ON": return "Đang làm việc"
        case "UNCONFIRMED": return "Đang chờ việc"
        case "OFF": return "Đã nghỉ"
        default: return "Đang làm việc"
        }
    }
    public var employmentStatusLabel: String {
        switch employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "ON": return "Đang làm"
        case "UNCONFIRMED": return "Đang chờ việc"
        case "OFF": return "Đã nghỉ"
        default: return "Đang làm"
        }
    }
    public var intakeConfirmationLabel: String? {
        switch (intakeConfirmationStatus ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PENDING": return "Chờ xác nhận"
        case "CONFIRMED": return "Đã xác nhận"
        default: return nil
        }
    }
    public var chuTaiKhoan: String { accountHolderName ?? "" }
    public var soTaiKhoan: String { accountNumber ?? "" }
    public var nganHang: String {
        if let bn = bankName, !bn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return bn
        }
        return rawBankName ?? ""
    }

    public init(
        entryId: String,
        submissionId: String = "",
        version: Int = 1,
        projectId: String = "",
        projectDisplay: String = "",
        firstWorkDate: String = "",
        employeeCode: String = "",
        recruiterId: String = "",
        recruiterDisplay: String = "",
        teamId: String? = nil,
        providerType: String = "hrp",
        collaboratorId: String? = nil,
        collaboratorDisplayName: String? = nil,
        laborType: String = "TEMPORARY",
        laborTypeDisplay: String = "Thời vụ",
        displayName: String = "",
        gender: String? = nil,
        dateOfBirth: String? = nil,
        nationalId: String? = nil,
        nationalIdIssuedAt: String? = nil,
        nationalIdIssuedPlace: String? = nil,
        address: String? = nil,
        phone: String? = nil,
        generalNote: String? = nil,
        paymentState: String = "empty",
        bankId: String? = nil,
        bankName: String? = nil,
        rawBankName: String? = nil,
        accountNumber: String? = nil,
        accountHolderName: String? = nil,
        employmentStatus: String = "ON",
        employmentEffectiveDate: String = "",
        employmentStatusVersion: Int = 1,
        employmentLeaveDate: String? = nil,
        employmentLeaveReason: String? = nil,
        portraitPreviewPath: String? = nil,
        portraitDownloadPath: String? = nil,
        documents: [WorkerDocumentSummary] = [],
        workerDetailsStates: [String: String] = [:],
        fileVersions: [String: Int] = [:],
        canDirectEdit: Bool = false,
        canAdminDeleteEpisode: Bool = false,
        workerId: String? = nil,
        workerCode: String? = nil,
        workerProfileVersion: Int? = nil,
        intakeConfirmationStatus: String? = nil,
        intakeConfirmedAt: String? = nil,
        transferSourceEntryId: String? = nil,
        inheritedFromEntryId: String? = nil,
        phoneMasked: Bool = false,
        assignmentKind: String? = nil,
        loanHomeEntryId: String? = nil,
        loanHomeProjectName: String? = nil,
        countsForRecruitmentKpi: Bool? = nil,
        activeLoanOutProjectName: String? = nil,
        pendingLoanTargetEntryId: String? = nil,
        pendingLoanTargetProjectName: String? = nil,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String? = nil,
        borrowedHolderCccdMasked: String? = nil,
        borrowedHolderCccd: String? = nil,
        suggestedOffDate: String? = nil,
        subsequentEpisodeFirstWorkDate: String? = nil,
        subsequentEpisodeProjectName: String? = nil
    ) {
        self.entryId = entryId
        self.submissionId = submissionId
        self.version = version
        self.projectId = projectId
        self.projectDisplay = projectDisplay
        self.firstWorkDate = firstWorkDate
        self.employeeCode = employeeCode
        self.recruiterId = recruiterId
        self.recruiterDisplay = recruiterDisplay
        self.teamId = teamId
        self.providerType = providerType
        let cleanCollabId = collaboratorId?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.collaboratorId = (cleanCollabId?.isEmpty == false && cleanCollabId != "__system_vendor__") ? cleanCollabId : nil
        let cleanCollabName = collaboratorDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.collaboratorDisplayName = (cleanCollabName?.isEmpty == false) ? cleanCollabName : nil
        self.laborType = laborType
        self.laborTypeDisplay = laborTypeDisplay
        self.displayName = displayName
        self.gender = gender
        self.dateOfBirth = dateOfBirth
        self.nationalId = nationalId
        self.nationalIdIssuedAt = nationalIdIssuedAt
        self.nationalIdIssuedPlace = nationalIdIssuedPlace
        self.address = address
        self.phone = phone
        self.generalNote = generalNote
        self.paymentState = paymentState
        self.bankId = bankId
        self.bankName = bankName
        self.rawBankName = rawBankName
        self.accountNumber = accountNumber
        self.accountHolderName = accountHolderName
        self.employmentStatus = employmentStatus
        self.employmentEffectiveDate = employmentEffectiveDate
        self.employmentStatusVersion = employmentStatusVersion
        let cleanLeaveDate = employmentLeaveDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.employmentLeaveDate = (cleanLeaveDate?.isEmpty == false) ? cleanLeaveDate : nil
        self.employmentLeaveReason = employmentLeaveReason
        self.portraitPreviewPath = portraitPreviewPath
        self.portraitDownloadPath = portraitDownloadPath
        self.documents = documents
        self.workerDetailsStates = workerDetailsStates
        self.fileVersions = fileVersions
        self.canDirectEdit = canDirectEdit
        self.canAdminDeleteEpisode = canAdminDeleteEpisode
        self.workerId = workerId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? workerId : nil
        self.workerCode = workerCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? workerCode : nil
        self.workerProfileVersion = workerProfileVersion
        self.intakeConfirmationStatus = intakeConfirmationStatus?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? intakeConfirmationStatus?.uppercased() : nil
        self.intakeConfirmedAt = intakeConfirmedAt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? intakeConfirmedAt : nil
        self.transferSourceEntryId = transferSourceEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? transferSourceEntryId : nil
        self.inheritedFromEntryId = inheritedFromEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? inheritedFromEntryId : nil
        self.phoneMasked = phoneMasked
        let cleanKind = assignmentKind?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.assignmentKind = (cleanKind?.isEmpty == false) ? cleanKind?.uppercased() : nil
        self.loanHomeEntryId = loanHomeEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? loanHomeEntryId : nil
        self.loanHomeProjectName = loanHomeProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? loanHomeProjectName : nil
        self.countsForRecruitmentKpi = countsForRecruitmentKpi
        self.activeLoanOutProjectName = activeLoanOutProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? activeLoanOutProjectName : nil
        self.pendingLoanTargetEntryId = pendingLoanTargetEntryId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? pendingLoanTargetEntryId : nil
        self.pendingLoanTargetProjectName = pendingLoanTargetProjectName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? pendingLoanTargetProjectName : nil
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderFullName : nil
        self.borrowedHolderCccdMasked = borrowedHolderCccdMasked?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderCccdMasked : nil
        self.borrowedHolderCccd = borrowedHolderCccd?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? borrowedHolderCccd : nil
        let cleanSuggestedOff = suggestedOffDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.suggestedOffDate = (cleanSuggestedOff?.isEmpty == false) ? cleanSuggestedOff : nil
        let cleanNextStart = subsequentEpisodeFirstWorkDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.subsequentEpisodeFirstWorkDate = (cleanNextStart?.isEmpty == false) ? cleanNextStart : nil
        let cleanNextProj = subsequentEpisodeProjectName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.subsequentEpisodeProjectName = (cleanNextProj?.isEmpty == false) ? cleanNextProj : nil
    }
}

public struct DirectEditFormInput: Equatable, Sendable {
    // Work section
    public var employeeCode: String
    public var projectId: String
    public var projectDisplay: String
    public var firstWorkDateUi: String
    public var sourceMode: WorkerSourceMode
    public var collaboratorId: String
    public var collaboratorDisplayName: String
    public var recruiterId: String
    public var recruiterDisplay: String

    public mutating func switchSourceMode(to newMode: WorkerSourceMode) {
        let previousMode = sourceMode
        sourceMode = newMode
        if newMode != .ctv {
            collaboratorId = ""
            collaboratorDisplayName = ""
        }
        if (previousMode == .vendor) != (newMode == .vendor) {
            recruiterId = ""
            recruiterDisplay = ""
        }
    }
    public var laborTypeKey: String
    public var laborTypeDisplay: String
    public var statusCode: String
    public var statusEffectiveDateUi: String
    public var leaveReason: String

    // Personal section
    public var displayName: String
    public var gender: String // "MALE" | "FEMALE" | ""
    public var dateOfBirthUi: String
    public var nationalId: String
    public var nationalIdIssuedAtUi: String
    public var nationalIdIssuedPlace: String
    public var address: String
    public var phone: String

    // Bank section
    public var accountHolderName: String
    public var accountNumber: String
    public var bankId: String?
    public var bankName: String
    public var isCustomBank: Bool

    // Borrowed CCCD section (PR #132)
    public var isBorrowedId: Bool
    public var borrowedHolderFullName: String
    public var borrowedHolderCccd: String

    // Vietnamese UI convenience aliases
    public var maNld: String {
        get { employeeCode }
        set { employeeCode = newValue }
    }
    public var duAn: String {
        get { projectDisplay }
        set { projectDisplay = newValue }
    }
    public var nganhNghe: String {
        get { laborTypeDisplay }
        set { laborTypeDisplay = newValue }
    }
    public var nguoiTuyen: String {
        get { recruiterDisplay }
        set { recruiterDisplay = newValue }
    }
    public var ngayVaoLam: String {
        get { firstWorkDateUi }
        set { firstWorkDateUi = newValue }
    }
    public var trangThai: String {
        get { statusCode.uppercased() == "OFF" ? "Đã nghỉ" : "Đang làm" }
        set { statusCode = newValue.lowercased().contains("nghỉ") ? "OFF" : "ON" }
    }
    public var employmentStatusCode: String {
        get { statusCode }
        set { statusCode = newValue }
    }
    public var employmentEffectiveDate: String {
        get { statusEffectiveDateUi }
        set { statusEffectiveDateUi = newValue }
    }
    public var hoTen: String {
        get { displayName }
        set { displayName = newValue }
    }
    public var gioiTinh: String {
        get {
            switch gender.uppercased() {
            case "MALE", "NAM": return "Nam"
            case "FEMALE", "NỮ", "NU": return "Nữ"
            default: return ""
            }
        }
        set {
            let u = newValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if u == "NAM" || u == "MALE" { gender = "MALE" }
            else if u == "NỮ" || u == "NU" || u == "FEMALE" { gender = "FEMALE" }
            else { gender = "" }
        }
    }
    public var ngaySinh: String {
        get { dateOfBirthUi }
        set { dateOfBirthUi = newValue }
    }
    public var soCccd: String {
        get { nationalId }
        set { nationalId = newValue }
    }
    public var ngayCapCccd: String {
        get { nationalIdIssuedAtUi }
        set { nationalIdIssuedAtUi = newValue }
    }
    public var noiCapCccd: String {
        get { nationalIdIssuedPlace }
        set { nationalIdIssuedPlace = newValue }
    }
    public var queQuan: String {
        get { address }
        set { address = newValue }
    }
    public var sdt: String {
        get { phone }
        set { phone = newValue }
    }
    public var chuTaiKhoan: String {
        get { accountHolderName }
        set { accountHolderName = newValue }
    }
    public var soTaiKhoan: String {
        get { accountNumber }
        set { accountNumber = newValue }
    }
    public var nganHang: String {
        get { bankName }
        set {
            bankName = newValue
            let resolved = VietQrBankCatalog.resolveForInitialValue(bankId: nil, bankName: newValue)
            bankId = resolved.bankId
            if !newValue.isEmpty {
                isCustomBank = (resolved.bankId == nil)
            }
        }
    }
    public var customBankName: String {
        get { isCustomBank ? bankName : "" }
        set {
            bankName = newValue
            if isCustomBank {
                bankId = nil
            }
        }
    }

    public init(
        employeeCode: String = "",
        projectId: String = "",
        projectDisplay: String = "",
        firstWorkDateUi: String = "",
        sourceMode: WorkerSourceMode = .hrpDirect,
        collaboratorId: String = "",
        collaboratorDisplayName: String = "",
        recruiterId: String = "",
        recruiterDisplay: String = "",
        laborTypeKey: String = "",
        laborTypeDisplay: String = "",
        statusCode: String = "ON",
        statusEffectiveDateUi: String = "",
        leaveReason: String = "",
        displayName: String = "",
        gender: String = "",
        dateOfBirthUi: String = "",
        nationalId: String = "",
        nationalIdIssuedAtUi: String = "",
        nationalIdIssuedPlace: String = "",
        address: String = "",
        phone: String = "",
        accountHolderName: String = "",
        accountNumber: String = "",
        bankId: String? = nil,
        bankName: String = "",
        isCustomBank: Bool = false,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String = "",
        borrowedHolderCccd: String = ""
    ) {
        self.employeeCode = employeeCode
        self.projectId = projectId
        self.projectDisplay = projectDisplay
        self.firstWorkDateUi = firstWorkDateUi
        let cleanCollab = collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.sourceMode = (!cleanCollab.isEmpty && sourceMode != .vendor) ? .ctv : sourceMode
        self.collaboratorId = self.sourceMode == .ctv ? cleanCollab : ""
        self.collaboratorDisplayName = self.sourceMode == .ctv ? collaboratorDisplayName : ""
        self.recruiterId = recruiterId
        self.recruiterDisplay = recruiterDisplay
        self.laborTypeKey = laborTypeKey
        self.laborTypeDisplay = laborTypeDisplay
        self.statusCode = statusCode
        self.statusEffectiveDateUi = statusEffectiveDateUi
        self.leaveReason = leaveReason
        self.displayName = displayName
        self.gender = gender
        self.dateOfBirthUi = dateOfBirthUi
        self.nationalId = nationalId
        self.nationalIdIssuedAtUi = nationalIdIssuedAtUi
        self.nationalIdIssuedPlace = nationalIdIssuedPlace
        self.address = address
        self.phone = phone
        self.accountHolderName = accountHolderName
        self.accountNumber = accountNumber
        self.bankId = bankId
        self.bankName = bankName
        self.isCustomBank = isCustomBank
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName
        self.borrowedHolderCccd = borrowedHolderCccd
    }
}

public enum DirectEditFileState: String, Equatable, Sendable {
    case idle = "IDLE"
    case pending = "PENDING"
    case uploading = "UPLOADING"
    case saved = "SAVED"
    case error = "ERROR"

    public static var success: DirectEditFileState { .saved }
}

public struct DirectEditFileStatus: Identifiable, Equatable, Sendable {
    public var id: String { documentType }
    public let documentType: String
    public var fileName: String
    public var state: DirectEditFileState
    public var status: DirectEditFileState {
        get { state }
        set { state = newValue }
    }
    public var message: String
    public var attachment: LocalAttachmentItem?
    public var documentVersion: Int?

    public init(
        documentType: String,
        fileName: String = "",
        state: DirectEditFileState,
        message: String,
        attachment: LocalAttachmentItem? = nil,
        documentVersion: Int? = nil
    ) {
        self.documentType = documentType
        self.fileName = fileName
        self.state = state
        self.message = message
        self.attachment = attachment
        self.documentVersion = documentVersion
    }

    public init(
        docType: String,
        fileName: String = "",
        status: DirectEditFileState,
        message: String
    ) {
        self.documentType = docType
        self.fileName = fileName
        self.state = status
        self.message = message
        self.attachment = nil
        self.documentVersion = nil
    }
}

public struct VietQrBankOption: Identifiable, Equatable, Sendable {
    public var id: String { code }
    public let code: String
    public let shortName: String
    public let fullName: String
    public let bin: String

    public var displayLabel: String {
        "\(shortName) (\(code)) — \(fullName)"
    }

    public init(code: String, shortName: String, fullName: String, bin: String = "") {
        self.code = code
        self.shortName = shortName
        self.fullName = fullName
        self.bin = bin
    }
}

public enum VietQrBankCatalog {
    public static var banks: [VietQrBankOption] { allBanks }
    public static let allBanks: [VietQrBankOption] = [
        VietQrBankOption(code: "ICB", shortName: "VietinBank", fullName: "Ngân hàng TMCP Công thương Việt Nam", bin: "970415"),
        VietQrBankOption(code: "VCB", shortName: "Vietcombank", fullName: "Ngân hàng TMCP Ngoại Thương Việt Nam", bin: "970436"),
        VietQrBankOption(code: "BIDV", shortName: "BIDV", fullName: "Ngân hàng TMCP Đầu tư và Phát triển Việt Nam", bin: "970418"),
        VietQrBankOption(code: "VBA", shortName: "Agribank", fullName: "Ngân hàng Nông nghiệp và Phát triển Nông thôn Việt Nam", bin: "970405"),
        VietQrBankOption(code: "OCB", shortName: "OCB", fullName: "Ngân hàng TMCP Phương Đông", bin: "970448"),
        VietQrBankOption(code: "MB", shortName: "MBBank", fullName: "Ngân hàng TMCP Quân đội", bin: "970422"),
        VietQrBankOption(code: "TCB", shortName: "Techcombank", fullName: "Ngân hàng TMCP Kỹ thương Việt Nam", bin: "970407"),
        VietQrBankOption(code: "ACB", shortName: "ACB", fullName: "Ngân hàng TMCP Á Châu", bin: "970416"),
        VietQrBankOption(code: "VPB", shortName: "VPBank", fullName: "Ngân hàng TMCP Việt Nam Thịnh Vượng", bin: "970432"),
        VietQrBankOption(code: "TPB", shortName: "TPBank", fullName: "Ngân hàng TMCP Tiên Phong", bin: "970423"),
        VietQrBankOption(code: "STB", shortName: "Sacombank", fullName: "Ngân hàng TMCP Sài Gòn Thương Tín", bin: "970403"),
        VietQrBankOption(code: "HDB", shortName: "HDBank", fullName: "Ngân hàng TMCP Phát triển Thành phố Hồ Chí Minh", bin: "970437"),
        VietQrBankOption(code: "VCCB", shortName: "VietCapitalBank", fullName: "Ngân hàng TMCP Bản Việt", bin: "970454"),
        VietQrBankOption(code: "SCB", shortName: "SCB", fullName: "Ngân hàng TMCP Sài Gòn", bin: "970429"),
        VietQrBankOption(code: "VIB", shortName: "VIB", fullName: "Ngân hàng TMCP Quốc tế Việt Nam", bin: "970441"),
        VietQrBankOption(code: "SHB", shortName: "SHB", fullName: "Ngân hàng TMCP Sài Gòn - Hà Nội", bin: "970443"),
        VietQrBankOption(code: "EIB", shortName: "Eximbank", fullName: "Ngân hàng TMCP Xuất Nhập khẩu Việt Nam", bin: "970431"),
        VietQrBankOption(code: "MSB", shortName: "MSB", fullName: "Ngân hàng TMCP Hàng Hải Việt Nam", bin: "970426"),
        VietQrBankOption(code: "CAKE", shortName: "CAKE", fullName: "TMCP Việt Nam Thịnh Vượng - Ngân hàng số CAKE by VPBank", bin: "546034"),
        VietQrBankOption(code: "Ubank", shortName: "Ubank", fullName: "TMCP Việt Nam Thịnh Vượng - Ngân hàng số Ubank by VPBank", bin: "546035"),
        VietQrBankOption(code: "TIMO", shortName: "Timo", fullName: "Ngân hàng số Timo by Ban Viet Bank", bin: "963388"),
        VietQrBankOption(code: "VTLMONEY", shortName: "ViettelMoney", fullName: "Tổng Công ty Dịch vụ Số Viettel", bin: "971005"),
        VietQrBankOption(code: "VNPTMONEY", shortName: "VNPTMoney", fullName: "VNPT Money", bin: "971011"),
        VietQrBankOption(code: "SGICB", shortName: "SaigonBank", fullName: "Ngân hàng TMCP Sài Gòn Công Thương", bin: "970400"),
        VietQrBankOption(code: "BAB", shortName: "BacABank", fullName: "Ngân hàng TMCP Bắc Á", bin: "970409"),
        VietQrBankOption(code: "PVCB", shortName: "PVcomBank", fullName: "Ngân hàng TMCP Đại Chúng Việt Nam", bin: "970412"),
        VietQrBankOption(code: "MBV", shortName: "MBV", fullName: "Ngân hàng TNHH MTV Việt Nam Hiện Đại", bin: "970414"),
        VietQrBankOption(code: "NCB", shortName: "NCB", fullName: "Ngân hàng TMCP Quốc Dân", bin: "970419"),
        VietQrBankOption(code: "SHBVN", shortName: "ShinhanBank", fullName: "Ngân hàng TNHH MTV Shinhan Việt Nam", bin: "970424"),
        VietQrBankOption(code: "ABB", shortName: "ABBANK", fullName: "Ngân hàng TMCP An Bình", bin: "970425"),
        VietQrBankOption(code: "VAB", shortName: "VietABank", fullName: "Ngân hàng TMCP Việt Á", bin: "970427"),
        VietQrBankOption(code: "NAB", shortName: "NamABank", fullName: "Ngân hàng TMCP Nam Á", bin: "970428"),
        VietQrBankOption(code: "PGB", shortName: "PGBank", fullName: "Ngân hàng TMCP Thịnh vượng và Phát triển", bin: "970430"),
        VietQrBankOption(code: "VIETBANK", shortName: "VietBank", fullName: "Ngân hàng TMCP Việt Nam Thương Tín", bin: "970433"),
        VietQrBankOption(code: "BVB", shortName: "BaoVietBank", fullName: "Ngân hàng TMCP Bảo Việt", bin: "970438"),
        VietQrBankOption(code: "SEAB", shortName: "SeABank", fullName: "Ngân hàng TMCP Đông Nam Á", bin: "970440"),
        VietQrBankOption(code: "COOPBANK", shortName: "COOPBANK", fullName: "Ngân hàng Hợp tác xã Việt Nam", bin: "970446"),
        VietQrBankOption(code: "LPB", shortName: "LPBank", fullName: "Ngân hàng TMCP Lộc Phát Việt Nam", bin: "970449"),
        VietQrBankOption(code: "KLB", shortName: "KienLongBank", fullName: "Ngân hàng TMCP Kiên Long", bin: "970452"),
        VietQrBankOption(code: "KBank", shortName: "KBank", fullName: "Ngân hàng Đại chúng TNHH Kasikornbank", bin: "668888"),
        VietQrBankOption(code: "KBHN", shortName: "KookminHN", fullName: "Ngân hàng Kookmin - Chi nhánh Hà Nội", bin: "970462"),
        VietQrBankOption(code: "KEBHANAHCM", shortName: "KEBHanaHCM", fullName: "Ngân hàng KEB Hana – Chi nhánh TP.HCM", bin: "970466"),
        VietQrBankOption(code: "KEBHANAHN", shortName: "KEBHanaHN", fullName: "Ngân hàng KEB Hana – Chi nhánh Hà Nội", bin: "970467"),
        VietQrBankOption(code: "MAFC", shortName: "MAFC", fullName: "Công ty Tài chính TNHH MTV Mirae Asset (Việt Nam)", bin: "977777"),
        VietQrBankOption(code: "CITIBANK", shortName: "Citibank", fullName: "Ngân hàng Citibank, N.A. - Chi nhánh Hà Nội", bin: "533948"),
        VietQrBankOption(code: "KBHCM", shortName: "KookminHCM", fullName: "Ngân hàng Kookmin - Chi nhánh TP.HCM", bin: "970463"),
        VietQrBankOption(code: "VBSP", shortName: "VBSP", fullName: "Ngân hàng Chính sách Xã hội", bin: "999888"),
        VietQrBankOption(code: "WVN", shortName: "Woori", fullName: "Ngân hàng TNHH MTV Woori Việt Nam", bin: "970457"),
        VietQrBankOption(code: "VRB", shortName: "VRB", fullName: "Ngân hàng Liên doanh Việt - Nga", bin: "970421"),
        VietQrBankOption(code: "UOB", shortName: "UnitedOverseas", fullName: "Ngân hàng United Overseas - Chi nhánh TP.HCM", bin: "970458"),
        VietQrBankOption(code: "SCVN", shortName: "StandardChartered", fullName: "Ngân hàng TNHH MTV Standard Chartered Bank Việt Nam", bin: "970410"),
        VietQrBankOption(code: "PBVN", shortName: "PublicBank", fullName: "Ngân hàng TNHH MTV Public Việt Nam", bin: "970439"),
        VietQrBankOption(code: "NHB HN", shortName: "Nonghyup", fullName: "Ngân hàng Nonghyup - Chi nhánh Hà Nội", bin: "801011"),
        VietQrBankOption(code: "IVB", shortName: "IndovinaBank", fullName: "Ngân hàng TNHH Indovina", bin: "970434"),
        VietQrBankOption(code: "IBK - HCM", shortName: "IBKHCM", fullName: "Ngân hàng Công nghiệp Hàn Quốc - Chi nhánh TP. Hồ Chí Minh", bin: "970456"),
        VietQrBankOption(code: "IBK - HN", shortName: "IBKHN", fullName: "Ngân hàng Công nghiệp Hàn Quốc - Chi nhánh Hà Nội", bin: "970455"),
        VietQrBankOption(code: "HSBC", shortName: "HSBC", fullName: "Ngân hàng TNHH MTV HSBC (Việt Nam)", bin: "458761"),
        VietQrBankOption(code: "HLBVN", shortName: "HongLeong", fullName: "Ngân hàng TNHH MTV Hong Leong Việt Nam", bin: "970442"),
        VietQrBankOption(code: "GPB", shortName: "GPBank", fullName: "Ngân hàng Thương mại TNHH MTV Dầu Khí Toàn Cầu", bin: "970408"),
        VietQrBankOption(code: "Vikki", shortName: "Vikki", fullName: "Ngân hàng TNHH MTV Số Vikki", bin: "970406"),
        VietQrBankOption(code: "DBS", shortName: "DBSBank", fullName: "DBS Bank Ltd - Chi nhánh Thành phố Hồ Chí Minh", bin: "796500"),
        VietQrBankOption(code: "CIMB", shortName: "CIMB", fullName: "Ngân hàng TNHH MTV CIMB Việt Nam", bin: "422589"),
        VietQrBankOption(code: "CBB", shortName: "CBBank", fullName: "Ngân hàng Thương mại TNHH MTV Xây dựng Việt Nam", bin: "970444")
    ]

    public static func normalizeSearchToken(_ text: String) -> String {
        let folded = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
            .lowercased()
        return folded.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func search(_ query: String, catalogBanks: [DirectEntryCatalogBank] = []) -> [VietQrBankOption] {
        var merged: [VietQrBankOption] = allBanks
        for cb in catalogBanks {
            let cleanId = cb.bankId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanId.isEmpty else { continue }
            if !merged.contains(where: { $0.code.caseInsensitiveCompare(cleanId) == .orderedSame }) {
                merged.append(
                    VietQrBankOption(
                        code: cleanId,
                        shortName: cb.displayName.isEmpty ? cleanId : cb.displayName,
                        fullName: cb.displayName.isEmpty ? cleanId : cb.displayName
                    )
                )
            }
        }
        let token = normalizeSearchToken(query)
        guard !token.isEmpty else { return merged }
        return merged.filter { option in
            normalizeSearchToken(option.code).contains(token) ||
            normalizeSearchToken(option.shortName).contains(token) ||
            normalizeSearchToken(option.fullName).contains(token) ||
            option.bin.contains(token)
        }
    }

    public static func resolveForInitialValue(bankId: String?, bankName: String?) -> (bankId: String?, bankName: String) {
        let cleanId = bankId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanName = bankName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanId.isEmpty {
            if let match = allBanks.first(where: { $0.code.caseInsensitiveCompare(cleanId) == .orderedSame }) {
                return (match.code, cleanName.isEmpty ? match.shortName : cleanName)
            }
            return (cleanId, cleanName.isEmpty ? cleanId : cleanName)
        }
        if !cleanName.isEmpty {
            let norm = normalizeSearchToken(cleanName)
            if let match = allBanks.first(where: {
                normalizeSearchToken($0.code) == norm ||
                normalizeSearchToken($0.shortName) == norm ||
                normalizeSearchToken($0.fullName) == norm
            }) {
                return (match.code, match.shortName)
            }
            return (nil, cleanName)
        }
        return (nil, "")
    }
}

// MARK: - Attendance Offline Outbox Model

public struct AttendanceOutboxItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String { localId }
    public let localId: String
    public let userKey: String
    public let idempotencyKey: String
    public let clientCapturedAt: String
    public let timeSource: String
    public var timeToken: String?
    public var anchorSyncedAtEpochMs: Int64?
    public var elapsedSinceAnchorMs: Int64?
    public var deviceClockSkewMs: Int64?
    public let lat: Double
    public let lng: Double
    public let accuracyM: Double?
    public var locationCapturedAt: String?
    public var photoLocalPath: String?
    public let photoSha256: String
    public let photoSizeBytes: Int64
    public let mimeType: String
    public let note: String
    public var uploadedObjectKey: String?
    public var status: String
    public var attemptCount: Int
    public var lastErrorCode: String?
    public var lastErrorMessage: String?
    public var serverRecordId: Int64?
    public var serverCheckinId: String?
    public var serverReceivedAt: String?
    public let createdAtEpochMs: Int64

    public init(
        localId: String,
        userKey: String,
        idempotencyKey: String,
        clientCapturedAt: String,
        timeSource: String,
        timeToken: String? = nil,
        anchorSyncedAtEpochMs: Int64? = nil,
        elapsedSinceAnchorMs: Int64? = nil,
        deviceClockSkewMs: Int64? = nil,
        lat: Double,
        lng: Double,
        accuracyM: Double? = nil,
        locationCapturedAt: String? = nil,
        photoLocalPath: String? = nil,
        photoSha256: String,
        photoSizeBytes: Int64,
        mimeType: String = "image/jpeg",
        note: String = "",
        uploadedObjectKey: String? = nil,
        status: String = "PENDING",
        attemptCount: Int = 0,
        lastErrorCode: String? = nil,
        lastErrorMessage: String? = nil,
        serverRecordId: Int64? = nil,
        serverCheckinId: String? = nil,
        serverReceivedAt: String? = nil,
        createdAtEpochMs: Int64
    ) {
        self.localId = localId
        self.userKey = userKey
        self.idempotencyKey = idempotencyKey
        self.clientCapturedAt = clientCapturedAt
        self.timeSource = timeSource
        self.timeToken = timeToken
        self.anchorSyncedAtEpochMs = anchorSyncedAtEpochMs
        self.elapsedSinceAnchorMs = elapsedSinceAnchorMs
        self.deviceClockSkewMs = deviceClockSkewMs
        self.lat = lat
        self.lng = lng
        self.accuracyM = accuracyM
        self.locationCapturedAt = locationCapturedAt
        self.photoLocalPath = photoLocalPath
        self.photoSha256 = photoSha256
        self.photoSizeBytes = photoSizeBytes
        self.mimeType = mimeType
        self.note = note
        self.uploadedObjectKey = uploadedObjectKey
        self.status = status
        self.attemptCount = attemptCount
        self.lastErrorCode = lastErrorCode
        self.lastErrorMessage = lastErrorMessage
        self.serverRecordId = serverRecordId
        self.serverCheckinId = serverCheckinId
        self.serverReceivedAt = serverReceivedAt
        self.createdAtEpochMs = createdAtEpochMs
    }
}

// MARK: - Work Reports & Overdue Models

public struct WorkReportFieldOption: Identifiable, Equatable, Sendable {
    public var id: String { value }
    public let value: String
    public let label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

public struct WorkReportFieldSchema: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let type: String
    public let required: Bool
    public let placeholder: String?
    public let defaultValue: String?
    public let options: [WorkReportFieldOption]
    public let min: Double?
    public let max: Double?

    public var isBooleanType: Bool {
        ["boolean", "bool", "checkbox", "switch"].contains(type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    public init(
        id: String,
        label: String,
        type: String = "text",
        required: Bool = false,
        placeholder: String? = nil,
        defaultValue: String? = nil,
        options: [WorkReportFieldOption] = [],
        min: Double? = nil,
        max: Double? = nil
    ) {
        self.id = id
        self.label = label
        self.type = type
        self.required = required
        self.placeholder = placeholder
        self.defaultValue = defaultValue
        self.options = options
        self.min = min
        self.max = max
    }
}

public struct WorkReportSectionSchema: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let description: String?
    public let fields: [WorkReportFieldSchema]

    public init(
        id: String,
        title: String,
        description: String? = nil,
        fields: [WorkReportFieldSchema]
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.fields = fields
    }
}

public struct WorkReportObligationItem: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var obligationIdUuid: String
    public var submissionId: Int64?
    public var submissionIdUuid: String?
    public var submissionVersion: Int?
    public var templateCode: String
    public var templateName: String
    public var periodType: String
    public var periodKey: String
    public var dueAt: String?
    public var obligationStatus: String
    public var submissionState: String
    public var isOverdue: Bool
    public var version: Int
    public var submittedAt: String?
    public var reviewedAt: String?
    public var reviewerName: String?
    public var reviewComment: String?
    public var unitName: String?
    public var assigneeUserId: String
    public var assigneeDisplayName: String
    public var sections: [WorkReportSectionSchema]
    public var formPayload: [String: String]

    public init(
        id: Int64,
        obligationIdUuid: String = "",
        submissionId: Int64? = nil,
        submissionIdUuid: String? = nil,
        submissionVersion: Int? = nil,
        templateCode: String = "",
        templateName: String,
        periodType: String = "WEEKLY",
        periodKey: String = "",
        dueAt: String? = nil,
        obligationStatus: String = "ACTIVE",
        submissionState: String = "NOT_STARTED",
        isOverdue: Bool = false,
        version: Int = 1,
        submittedAt: String? = nil,
        reviewedAt: String? = nil,
        reviewerName: String? = nil,
        reviewComment: String? = nil,
        unitName: String? = nil,
        assigneeUserId: String = "",
        assigneeDisplayName: String = "",
        sections: [WorkReportSectionSchema] = [],
        formPayload: [String: String] = [:]
    ) {
        self.id = id
        self.obligationIdUuid = obligationIdUuid.isEmpty ? String(id) : obligationIdUuid
        self.submissionId = submissionId
        self.submissionIdUuid = submissionIdUuid
        self.submissionVersion = submissionVersion
        self.templateCode = templateCode
        self.templateName = templateName
        self.periodType = periodType
        self.periodKey = periodKey
        self.dueAt = dueAt
        self.obligationStatus = obligationStatus
        self.submissionState = submissionState
        self.isOverdue = isOverdue
        self.version = version
        self.submittedAt = submittedAt
        self.reviewedAt = reviewedAt
        self.reviewerName = reviewerName
        self.reviewComment = reviewComment
        self.unitName = unitName
        self.assigneeUserId = assigneeUserId
        self.assigneeDisplayName = assigneeDisplayName
        self.sections = sections
        self.formPayload = formPayload
    }
}

public struct WorkReportReviewItem: Identifiable, Equatable, Sendable {
    public let id: Int64
    public let submissionIdUuid: String
    public let obligationId: Int64
    public let obligationIdUuid: String
    public let templateName: String
    public let periodType: String
    public let periodKey: String
    public let reporterName: String
    public let reporterCode: String
    public let unitName: String
    public let submittedAt: String?
    public let submissionState: String
    public let version: Int
    public let sections: [WorkReportSectionSchema]
    public let formPayload: [String: String]

    public init(
        id: Int64,
        submissionIdUuid: String = "",
        obligationId: Int64,
        obligationIdUuid: String = "",
        templateName: String,
        periodType: String = "WEEKLY",
        periodKey: String = "",
        reporterName: String = "",
        reporterCode: String = "",
        unitName: String = "",
        submittedAt: String? = nil,
        submissionState: String = "SUBMITTED",
        version: Int = 1,
        sections: [WorkReportSectionSchema] = [],
        formPayload: [String: String] = [:]
    ) {
        self.id = id
        self.submissionIdUuid = submissionIdUuid.isEmpty ? String(id) : submissionIdUuid
        self.obligationId = obligationId
        self.obligationIdUuid = obligationIdUuid.isEmpty ? String(obligationId) : obligationIdUuid
        self.templateName = templateName
        self.periodType = periodType
        self.periodKey = periodKey
        self.reporterName = reporterName
        self.reporterCode = reporterCode
        self.unitName = unitName
        self.submittedAt = submittedAt
        self.submissionState = submissionState
        self.version = version
        self.sections = sections
        self.formPayload = formPayload
    }
}

public struct WorkReportTemplateOption: Identifiable, Equatable, Sendable {
    public var id: String { templateId.isEmpty ? code : templateId }
    public let templateId: String
    public let code: String
    public let name: String
    public let periodType: String

    public init(templateId: String = "", code: String, name: String, periodType: String = "WEEKLY") {
        self.templateId = templateId
        self.code = code
        self.name = name
        self.periodType = periodType
    }
}

public struct WorkReportAnalyticsFilterOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public struct WorkReportAnalyticsOptions: Equatable, Sendable {
    public let effectiveScope: String
    public let templates: [WorkReportTemplateOption]
    public let teams: [WorkReportAnalyticsFilterOption]
    public let assignees: [WorkReportAnalyticsFilterOption]

    public init(
        effectiveScope: String = "",
        templates: [WorkReportTemplateOption] = [],
        teams: [WorkReportAnalyticsFilterOption] = [],
        assignees: [WorkReportAnalyticsFilterOption] = []
    ) {
        self.effectiveScope = effectiveScope
        self.templates = templates
        self.teams = teams
        self.assignees = assignees
    }
}

public struct WorkReportAnalyticsMetricRow: Identifiable, Equatable, Sendable {
    public var id: String { metricKey }
    public let metricKey: String
    public let label: String
    public let unit: String
    public let sumValue: Double?
    public let avgValue: Double?
    public let countValid: Int

    public init(
        metricKey: String,
        label: String,
        unit: String = "",
        sumValue: Double? = nil,
        avgValue: Double? = nil,
        countValid: Int = 0
    ) {
        self.metricKey = metricKey
        self.label = label
        self.unit = unit
        self.sumValue = sumValue
        self.avgValue = avgValue
        self.countValid = countValid
    }
}

public struct WorkReportAnalyticsKpis: Equatable, Sendable {
    public let totalObligations: Int
    public let submittedCount: Int
    public let approvedCount: Int
    public let rejectedCount: Int
    public let overdueCount: Int
    public let completionRate: Double
    public let onTimeRate: Double
    public let onTimeCount: Int
    public let lateSubmittedCount: Int
    public let pendingDueCount: Int
    public let exemptedCount: Int
    public let pendingReviewCount: Int

    public init(
        totalObligations: Int = 0,
        submittedCount: Int = 0,
        approvedCount: Int = 0,
        rejectedCount: Int = 0,
        overdueCount: Int = 0,
        completionRate: Double = 0.0,
        onTimeRate: Double = 0.0,
        onTimeCount: Int = 0,
        lateSubmittedCount: Int = 0,
        pendingDueCount: Int = 0,
        exemptedCount: Int = 0,
        pendingReviewCount: Int = 0
    ) {
        self.totalObligations = totalObligations
        self.submittedCount = submittedCount
        self.approvedCount = approvedCount
        self.rejectedCount = rejectedCount
        self.overdueCount = overdueCount
        self.completionRate = completionRate
        self.onTimeRate = onTimeRate
        self.onTimeCount = onTimeCount
        self.lateSubmittedCount = lateSubmittedCount
        self.pendingDueCount = pendingDueCount
        self.exemptedCount = exemptedCount
        self.pendingReviewCount = pendingReviewCount
    }
}

public struct WorkReportAnalyticsGroupRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let groupLabel: String
    public let totalObligations: Int
    public let submittedCount: Int
    public let approvedCount: Int
    public let overdueCount: Int
    public let completionRate: Double

    public init(
        id: String,
        groupLabel: String,
        totalObligations: Int = 0,
        submittedCount: Int = 0,
        approvedCount: Int = 0,
        overdueCount: Int = 0,
        completionRate: Double = 0.0
    ) {
        self.id = id
        self.groupLabel = groupLabel
        self.totalObligations = totalObligations
        self.submittedCount = submittedCount
        self.approvedCount = approvedCount
        self.overdueCount = overdueCount
        self.completionRate = completionRate
    }
}

public struct WorkReportsAnalyticsSnapshot: Equatable, Sendable {
    public let kpis: WorkReportAnalyticsKpis
    public let byUnit: [WorkReportAnalyticsGroupRow]
    public let byTemplate: [WorkReportAnalyticsGroupRow]
    public let metrics: [WorkReportAnalyticsMetricRow]
    public let selectedTemplateId: String

    public init(
        kpis: WorkReportAnalyticsKpis = WorkReportAnalyticsKpis(),
        byUnit: [WorkReportAnalyticsGroupRow] = [],
        byTemplate: [WorkReportAnalyticsGroupRow] = [],
        metrics: [WorkReportAnalyticsMetricRow] = [],
        selectedTemplateId: String = ""
    ) {
        self.kpis = kpis
        self.byUnit = byUnit
        self.byTemplate = byTemplate
        self.metrics = metrics
        self.selectedTemplateId = selectedTemplateId
    }
}

// MARK: - Real-time & In-App Notification Model

public struct AppNotificationItem: Identifiable, Equatable, Sendable {
    public let id: Int64
    public let title: String
    public let body: String
    public let type: String
    public var isRead: Bool
    public let createdAt: String
    public let targetRoute: String?
    public let targetEntityId: String?
    public let metadata: [String: String]

    public init(
        id: Int64,
        title: String,
        body: String = "",
        type: String = "GENERAL",
        isRead: Bool = false,
        createdAt: String = "",
        targetRoute: String? = nil,
        targetEntityId: String? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.type = type
        self.isRead = isRead
        self.createdAt = createdAt
        self.targetRoute = targetRoute
        self.targetEntityId = targetEntityId
        self.metadata = metadata
    }
}

// MARK: - HRPartner Bulletin (Bản tin HRPartner) Models & Data Contract (/api/bulletins)

public enum HrpBulletinCategory: String, CaseIterable, Identifiable, Codable, Equatable, Sendable {
    case all = "ALL"
    case hrNews = "HR_NEWS"
    case holidaySchedule = "HOLIDAY_SCHEDULE"
    case internalPolicy = "INTERNAL_POLICY"
    case general = "GENERAL"

    public static let filterCases: [HrpBulletinCategory] = [
        .all,
        .hrNews,
        .holidaySchedule,
        .internalPolicy
    ]

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .all:
            return "Tất cả"
        case .hrNews:
            return "Tin nhân sự"
        case .holidaySchedule:
            return "Lịch nghỉ lễ"
        case .internalPolicy:
            return "Vận hành"
        case .general:
            return "Thông báo chung"
        }
    }

    public var iconName: String {
        switch self {
        case .all:
            return "newspaper.fill"
        case .hrNews:
            return "person.2.wave.2.fill"
        case .holidaySchedule:
            return "calendar.badge.clock"
        case .internalPolicy:
            return "checkmark.shield.fill"
        case .general:
            return "megaphone.fill"
        }
    }

    public static func fromRaw(_ raw: String?) -> HrpBulletinCategory {
        guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              !normalized.isEmpty else {
            return .hrNews
        }
        return HrpBulletinCategory(rawValue: normalized) ?? .general
    }
}

public enum HrpBulletinAttachmentKind: String, Codable, Equatable, Sendable {
    case image = "IMAGE"
    case pdf = "PDF"

    public static func fromRaw(_ raw: String?, mimeType: String? = nil) -> HrpBulletinAttachmentKind {
        let upper = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if upper == "PDF" { return .pdf }
        if upper == "IMAGE" { return .image }
        let mimeLower = (mimeType ?? "").lowercased()
        if mimeLower.contains("pdf") { return .pdf }
        return .image
    }
}

public struct HrpBulletinAttachmentSummary: Codable, Equatable, Sendable {
    public let imageCount: Int
    public let pdfCount: Int

    public init(imageCount: Int = 0, pdfCount: Int = 0) {
        self.imageCount = max(0, imageCount)
        self.pdfCount = max(0, pdfCount)
    }

    public var hasAttachments: Bool {
        imageCount > 0 || pdfCount > 0
    }
}

public struct HrpBulletinAttachment: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: HrpBulletinAttachmentKind
    public let fileName: String
    public let title: String
    public let mimeType: String
    public let fileSizeBytes: Int
    public let url: String
    public let thumbnailUrl: String?
    public let width: Int?
    public let height: Int?
    public let pageCount: Int?
    public let sha256: String?

    public init(
        id: String,
        kind: HrpBulletinAttachmentKind,
        fileName: String,
        title: String,
        mimeType: String,
        fileSizeBytes: Int = 0,
        url: String = "",
        thumbnailUrl: String? = nil,
        width: Int? = nil,
        height: Int? = nil,
        pageCount: Int? = nil,
        sha256: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.fileName = fileName
        self.title = title
        self.mimeType = mimeType
        self.fileSizeBytes = max(0, fileSizeBytes)
        self.url = url
        self.thumbnailUrl = thumbnailUrl
        self.width = width
        self.height = height
        self.pageCount = pageCount
        self.sha256 = sha256
    }

    public var formattedFileSize: String {
        guard fileSizeBytes > 0 else { return "" }
        if fileSizeBytes >= 1_048_576 {
            let mb = Double(fileSizeBytes) / 1_048_576.0
            return String(format: "%.1f MB", mb)
        }
        let kb = max(1, Int(round(Double(fileSizeBytes) / 1024.0)))
        return "\(kb) KB"
    }

    public var metadataSubtitle: String {
        var parts: [String] = []
        switch kind {
        case .pdf:
            parts.append("PDF")
            if let pages = pageCount, pages > 0 {
                parts.append("\(pages) trang")
            }
        case .image:
            parts.append("Hình ảnh")
            if let w = width, let h = height, w > 0, h > 0 {
                parts.append("\(w)×\(h)")
            }
        }
        let sizeText = formattedFileSize
        if !sizeText.isEmpty {
            parts.append(sizeText)
        }
        return parts.joined(separator: " · ")
    }
}

public struct HrpBulletinItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let category: HrpBulletinCategory
    public let categoryDisplay: String
    public let publishedAt: String
    public let publishedDateDisplay: String
    public let badgeText: String?
    public let isPinned: Bool
    public var isRead: Bool
    public let summary: String
    public let contentSections: [String]
    public let authorDisplay: String
    public let attachmentSummary: HrpBulletinAttachmentSummary
    public let attachments: [HrpBulletinAttachment]

    public init(
        id: String,
        title: String,
        category: HrpBulletinCategory,
        categoryDisplay: String? = nil,
        publishedAt: String = "2026-11-13T08:00:00Z",
        publishedDateDisplay: String,
        badgeText: String? = nil,
        isPinned: Bool = false,
        isRead: Bool = false,
        summary: String,
        contentSections: [String],
        authorDisplay: String = "Ban Nhân sự HRPartner",
        attachmentSummary: HrpBulletinAttachmentSummary? = nil,
        attachments: [HrpBulletinAttachment] = []
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.categoryDisplay = (categoryDisplay?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? categoryDisplay!
            : category.titleVi
        self.publishedAt = publishedAt
        self.publishedDateDisplay = publishedDateDisplay
        self.badgeText = badgeText
        self.isPinned = isPinned
        self.isRead = isRead
        self.summary = summary
        self.contentSections = contentSections
        self.authorDisplay = authorDisplay
        self.attachments = attachments
        if let explicitSummary = attachmentSummary {
            self.attachmentSummary = explicitSummary
        } else {
            let imgCount = attachments.filter { $0.kind == .image }.count
            let pdfCount = attachments.filter { $0.kind == .pdf }.count
            self.attachmentSummary = HrpBulletinAttachmentSummary(imageCount: imgCount, pdfCount: pdfCount)
        }
    }

    public var imageAttachments: [HrpBulletinAttachment] {
        attachments.filter { $0.kind == .image }
    }

    public var pdfAttachments: [HrpBulletinAttachment] {
        attachments.filter { $0.kind == .pdf }
    }

    public static let defaultMockupItems: [HrpBulletinItem] = [
        HrpBulletinItem(
            id: "bulletin-hr-news-2026-11-13",
            title: "Tin nhân sự ngày 13-11-2026",
            category: .hrNews,
            publishedAt: "2026-11-13T08:00:00Z",
            publishedDateDisplay: "13-11-2026",
            badgeText: "Mới",
            isPinned: true,
            isRead: false,
            summary: "Tổng hợp nhanh tình hình nhân sự, tiến độ tiếp nhận hồ sơ NLĐ mới và điều phối tại các KCN trọng điểm ngày 13-11-2026.",
            contentSections: [
                "1. Tiếp nhận & bố trí nhân sự: Các nhóm tuyển dụng hoàn tất rà soát danh sách ứng viên phỏng vấn và vào làm trong ngày 13-11-2026 tại các dự án KCN Bá Thiện, Bình Xuyên, Phú Hà và Cẩm Khê.",
                "2. Phối hợp vận hành tại dự án: Quản lý dự án (QLDA) và chuyên viên tuyển dụng cập nhật đầy đủ trạng thái NLĐ (Đang làm / Đang chờ việc / Đã nghỉ) trước 17:00 hàng ngày.",
                "3. Chuẩn hóa hồ sơ CCCD: Đảm bảo ảnh chụp CCCD 2 mặt rõ nét và khớp thông tin định danh khi tạo mới hồ sơ trên ứng dụng HRP BI."
            ],
            authorDisplay: "Ban Nhân sự & Tuyển dụng HRPartner",
            attachments: [
                HrpBulletinAttachment(
                    id: "att-img-hr-news-2026-11-13-1",
                    kind: .image,
                    fileName: "so-do-dieu-phoi-kcn-13-11-2026.jpg",
                    title: "Bảng tổng hợp điều phối nhân sự các KCN ngày 13-11-2026",
                    mimeType: "image/jpeg",
                    fileSizeBytes: 245_760,
                    url: "/api/bulletins/bulletin-hr-news-2026-11-13/attachments/att-img-hr-news-2026-11-13-1/content",
                    thumbnailUrl: "/api/bulletins/bulletin-hr-news-2026-11-13/attachments/att-img-hr-news-2026-11-13-1/thumbnail",
                    width: 1280,
                    height: 800
                ),
                HrpBulletinAttachment(
                    id: "att-pdf-hr-news-2026-11-13-1",
                    kind: .pdf,
                    fileName: "Bao-cao-nhanh-nhan-su-13-11-2026.pdf",
                    title: "Báo cáo nhanh tình hình nhân sự & tiếp nhận hồ sơ ngày 13-11-2026",
                    mimeType: "application/pdf",
                    fileSizeBytes: 389_120,
                    url: "/api/bulletins/bulletin-hr-news-2026-11-13/attachments/att-pdf-hr-news-2026-11-13-1/content",
                    pageCount: 2
                )
            ]
        ),
        HrpBulletinItem(
            id: "bulletin-holiday-vietnam-culture-day",
            title: "Lịch nghỉ lễ ngày Văn hóa Việt Nam",
            category: .holidaySchedule,
            publishedAt: "2026-11-13T07:30:00Z",
            publishedDateDisplay: "13-11-2026",
            badgeText: "Quan trọng",
            isPinned: true,
            isRead: false,
            summary: "Thông báo lịch nghỉ lễ ngày Văn hóa Việt Nam và hướng dẫn bố trí lịch trực vận hành, chấm công cho các bộ phận.",
            contentSections: [
                "1. Thời gian nghỉ lễ: Cán bộ nhân viên và người lao động thực hiện lịch nghỉ lễ ngày Văn hóa Việt Nam theo thông báo chính thức của Công ty và lịch điều phối tại từng dự án tiếp nhận.",
                "2. Công tác trực vận hành & hỗ trợ NLĐ: Các nhóm tuyển dụng và QLDA chủ động phân công nhân sự trực hỗ trợ người lao động tại các KCN có dây chuyền sản xuất hoạt động trong kỳ nghỉ.",
                "3. Chấm công & tính công ngày lễ: Dữ liệu chấm công và chế độ ngày lễ được hệ thống HRP BI ghi nhận tự động theo quy định hiện hành."
            ],
            authorDisplay: "Phòng Hành chính - Nhân sự HRPartner",
            attachments: [
                HrpBulletinAttachment(
                    id: "att-pdf-holiday-culture-day-2026",
                    kind: .pdf,
                    fileName: "Thong-bao-nghi-le-Van-hoa-VN-2026.pdf",
                    title: "Thông báo số 112/TB-HRP về lịch nghỉ lễ Ngày Văn hóa Việt Nam",
                    mimeType: "application/pdf",
                    fileSizeBytes: 412_800,
                    url: "/api/bulletins/bulletin-holiday-vietnam-culture-day/attachments/att-pdf-holiday-culture-day-2026/content",
                    pageCount: 2
                ),
                HrpBulletinAttachment(
                    id: "att-img-holiday-culture-day-2026",
                    kind: .image,
                    fileName: "lich-truc-van-hanh-kcn-le-2026.jpg",
                    title: "Sơ đồ phân công trực vận hành tại các KCN dịp lễ",
                    mimeType: "image/jpeg",
                    fileSizeBytes: 218_400,
                    url: "/api/bulletins/bulletin-holiday-vietnam-culture-day/attachments/att-img-holiday-culture-day-2026/content",
                    thumbnailUrl: "/api/bulletins/bulletin-holiday-vietnam-culture-day/attachments/att-img-holiday-culture-day-2026/thumbnail",
                    width: 1280,
                    height: 800
                )
            ]
        ),
        HrpBulletinItem(
            id: "bulletin-ops-attendance-nov-2026",
            title: "Hướng dẫn rà soát bảng công & giải trình chấm công tháng 11-2026",
            category: .internalPolicy,
            publishedAt: "2026-11-10T09:00:00Z",
            publishedDateDisplay: "10-11-2026",
            badgeText: nil,
            isPinned: false,
            isRead: false,
            summary: "Nhắc lịch kiểm tra dữ liệu chấm công GPS/Wi-Fi và gửi đơn giải trình, đơn nghỉ phép trên ứng dụng trước kỳ chốt công.",
            contentSections: [
                "1. CBNV chủ động theo dõi lịch sử chấm công hàng ngày tại mục Chấm công trên ứng dụng HRP BI.",
                "2. Trường hợp phát sinh công tác tại dự án hoặc quên chấm công, vui lòng tạo Giải trình chấm công hoặc Đơn nghỉ phép trực tiếp trên ứng dụng để cấp quản lý phê duyệt kịp thời."
            ],
            authorDisplay: "Ban Vận hành HRPartner",
            attachments: [
                HrpBulletinAttachment(
                    id: "att-img-ops-attendance-nov-2026",
                    kind: .image,
                    fileName: "quy-trinh-giai-trinh-cham-cong-hrpbi.jpg",
                    title: "Infographic quy trình gửi giải trình & duyệt phép trên HRP BI",
                    mimeType: "image/jpeg",
                    fileSizeBytes: 196_608,
                    url: "/api/bulletins/bulletin-ops-attendance-nov-2026/attachments/att-img-ops-attendance-nov-2026/content",
                    thumbnailUrl: "/api/bulletins/bulletin-ops-attendance-nov-2026/attachments/att-img-ops-attendance-nov-2026/thumbnail",
                    width: 1280,
                    height: 800
                )
            ]
        )
    ]
}

public struct HrpBulletinListPage: Equatable, Sendable {
    public let items: [HrpBulletinItem]
    public let unreadCount: Int
    public let nextCursor: String?
    public let hasMore: Bool

    public init(
        items: [HrpBulletinItem] = [],
        unreadCount: Int = 0,
        nextCursor: String? = nil,
        hasMore: Bool = false
    ) {
        self.items = items
        self.unreadCount = max(0, unreadCount)
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }
}

public enum HrpBulletinContract {
    public static let REMOTE_API_ENABLED: Bool = true
    public static let screenTitle: String = "Thông báo"
    public static let markAllReadPath: String = "/api/bulletins/read-all"
    public static let readBulletinIdsStorageKey: String = "hrpbi.bulletin.read_ids.v1"
    public static let notifiedBulletinIdsStorageKey: String = "hrpbi.bulletin.notified_ids.v1"
    public static let notificationRequestPrefix: String = "hrp_bulletin_new_"

    public static func buildListPath(
        category: HrpBulletinCategory = .all,
        pageSize: Int = 10,
        cursor: String? = nil
    ) -> String {
        var components = URLComponents()
        components.path = "/api/bulletins"
        var queryItems = buildListQueryItems(category: category, pageSize: pageSize, cursor: cursor)
        components.queryItems = queryItems
        return components.string ?? "/api/bulletins"
    }

    public static func buildListQueryItems(
        category: HrpBulletinCategory = .all,
        pageSize: Int = 10,
        cursor: String? = nil
    ) -> [URLQueryItem] {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "category", value: category.rawValue),
            URLQueryItem(name: "page_size", value: String(min(max(pageSize, 1), 50)))
        ]
        if let cursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        return queryItems
    }

    public static func buildDetailPath(bulletinId: String) -> String {
        let encoded = bulletinId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? bulletinId
        return "/api/bulletins/\(encoded)"
    }

    public static func buildMarkReadPath(bulletinId: String) -> String {
        "\(buildDetailPath(bulletinId: bulletinId))/read"
    }

    public static func buildAttachmentContentPath(bulletinId: String, attachmentId: String) -> String {
        let encBulletin = bulletinId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? bulletinId
        let encAttachment = attachmentId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? attachmentId
        return "/api/bulletins/\(encBulletin)/attachments/\(encAttachment)/content"
    }

    public static func parseListResponse(_ root: [String: Any]) -> HrpBulletinListPage {
        let dataObj = (root["data"] as? [String: Any]) ?? root
        let dataArr = dataObj.optObjectArray("items", "bulletins")
        let rawList = !dataArr.isEmpty ? dataArr : root.optObjectArray("items", "bulletins")
        let items = rawList.compactMap { parseBulletinItem($0) }
        let fallbackUnread = items.filter { !$0.isRead }.count
        let unreadCount = dataObj.optNullableInt("unread_count", "unreadCount")
            ?? root.optNullableInt("unread_count", "unreadCount")
            ?? fallbackUnread
        let rawCursor = dataObj.optNullableString("next_cursor", "nextCursor")
            ?? root.optNullableString("next_cursor", "nextCursor")
        let nextCursor = (rawCursor?.isEmpty == false) ? rawCursor : nil
        let hasMore = dataObj.optBool("has_more", "hasMore", defaultValue: nextCursor != nil) && nextCursor != nil
        return HrpBulletinListPage(
            items: items,
            unreadCount: unreadCount,
            nextCursor: nextCursor,
            hasMore: hasMore
        )
    }

    public static func parseDetailResponse(_ root: [String: Any]) -> HrpBulletinItem? {
        let dataObj = (root["data"] as? [String: Any]) ?? root
        let candidate = (dataObj["bulletin"] as? [String: Any])
            ?? (dataObj["item"] as? [String: Any])
            ?? (root["bulletin"] as? [String: Any])
            ?? (root["item"] as? [String: Any])
            ?? dataObj
        return parseBulletinItem(candidate)
    }

    public static func parseAttachment(_ dict: [String: Any]) -> HrpBulletinAttachment? {
        let id = dict.optString("attachment_id", "attachmentId", "id")
        guard !id.isEmpty else { return nil }
        let mime = dict.optString("mime_type", "mimeType", defaultValue: "application/octet-stream")
        let kind = HrpBulletinAttachmentKind.fromRaw(dict.optNullableString("kind", "type"), mimeType: mime)
        let fileName = dict.optString("file_name", "fileName", defaultValue: id)
        let title = dict.optString("title", "display_name", "displayName", defaultValue: fileName)
        return HrpBulletinAttachment(
            id: id,
            kind: kind,
            fileName: fileName,
            title: title,
            mimeType: mime,
            fileSizeBytes: dict.optInt("file_size_bytes", "fileSizeBytes", defaultValue: 0),
            url: dict.optString("url", "content_url", "contentUrl"),
            thumbnailUrl: dict.optNullableString("thumbnail_url", "thumbnailUrl"),
            width: dict.optNullableInt("width"),
            height: dict.optNullableInt("height"),
            pageCount: dict.optNullableInt("page_count", "pageCount"),
            sha256: dict.optNullableString("sha256")
        )
    }

    public static func parseBulletinItem(_ dict: [String: Any]) -> HrpBulletinItem? {
        let id = dict.optString("bulletin_id", "bulletinId", "id")
        let title = dict.optString("title")
        guard !id.isEmpty && !title.isEmpty else { return nil }

        let category = HrpBulletinCategory.fromRaw(dict.optNullableString("category"))
        let categoryDisplay = dict.optNullableString("category_display", "categoryDisplay")
        let publishedAt = dict.optString("published_at", "publishedAt")
        let publishedDateDisplay = dict.optString("published_date_display", "publishedDateDisplay", defaultValue: publishedAt)
        let badgeText = dict.optNullableString("badge_text", "badgeText")
        let isPinned = dict.optBool("is_pinned", "isPinned", defaultValue: false)
        let isRead = dict.optBool("is_read", "isRead", defaultValue: false)
        let summary = dict.optString("summary")
        let sections = dict.optStringArray("content_sections", "contentSections")
        let authorDisplay = dict.optString("author_display", "authorDisplay", defaultValue: "Ban Nhân sự HRPartner")

        let parsedAttachments = dict.optObjectArray("attachments").compactMap { parseAttachment($0) }
        var explicitSummary: HrpBulletinAttachmentSummary? = nil
        if let summaryDict = dict["attachment_summary"] as? [String: Any] ?? dict["attachmentSummary"] as? [String: Any] {
            explicitSummary = HrpBulletinAttachmentSummary(
                imageCount: summaryDict.optInt("image_count", "imageCount", defaultValue: parsedAttachments.filter { $0.kind == .image }.count),
                pdfCount: summaryDict.optInt("pdf_count", "pdfCount", defaultValue: parsedAttachments.filter { $0.kind == .pdf }.count)
            )
        }

        return HrpBulletinItem(
            id: id,
            title: title,
            category: category,
            categoryDisplay: categoryDisplay,
            publishedAt: publishedAt,
            publishedDateDisplay: publishedDateDisplay,
            badgeText: badgeText,
            isPinned: isPinned,
            isRead: isRead,
            summary: summary,
            contentSections: sections,
            authorDisplay: authorDisplay,
            attachmentSummary: explicitSummary,
            attachments: parsedAttachments
        )
    }
}

// MARK: - Safe Dictionary JSON Extraction Extensions

public extension Dictionary where Key == String, Value == Any {
    func optString(_ keys: String..., defaultValue: String = "") -> String {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let s = raw as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            } else if let n = raw as? NSNumber {
                return n.stringValue
            }
        }
        return defaultValue
    }

    func optNullableString(_ keys: String...) -> String? {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let s = raw as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && trimmed.lowercased() != "null" {
                    return trimmed
                }
            } else if let n = raw as? NSNumber {
                return n.stringValue
            }
        }
        return nil
    }

    func optInt(_ keys: String..., defaultValue: Int = 0) -> Int {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let i = raw as? Int { return i }
            if let n = raw as? NSNumber { return n.intValue }
            if let s = raw as? String, let parsed = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return defaultValue
    }

    func optNullableInt(_ keys: String...) -> Int? {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let i = raw as? Int { return i }
            if let n = raw as? NSNumber { return n.intValue }
            if let s = raw as? String, let parsed = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return nil
    }

    func optInt64(_ keys: String...) -> Int64? {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let i64 = raw as? Int64 { return i64 }
            if let i = raw as? Int { return Int64(i) }
            if let n = raw as? NSNumber { return n.int64Value }
            if let s = raw as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if let parsed = Int64(trimmed) {
                    return parsed
                }
                if !trimmed.isEmpty && trimmed.lowercased() != "null" {
                    var hash: UInt64 = 14695981039346656037
                    for byte in trimmed.utf8 {
                        hash ^= UInt64(byte)
                        hash = hash &* 1099511628211
                    }
                    let positive = Int64(hash & 0x3FFFFFFFFFFFFFFF)
                    return positive == 0 ? 1 : positive
                }
            }
        }
        return nil
    }

    func optDouble(_ keys: String..., defaultValue: Double = 0.0) -> Double {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let d = raw as? Double { return d }
            if let n = raw as? NSNumber { return n.doubleValue }
            if let s = raw as? String, let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return defaultValue
    }

    func optNullableDouble(_ keys: String...) -> Double? {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let d = raw as? Double { return d }
            if let n = raw as? NSNumber { return n.doubleValue }
            if let s = raw as? String, let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return nil
    }

    func optBool(_ keys: String..., defaultValue: Bool = false) -> Bool {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let b = raw as? Bool { return b }
            if let n = raw as? NSNumber { return n.boolValue }
            if let s = raw as? String {
                let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if ["true", "1", "yes"].contains(lower) { return true }
                if ["false", "0", "no"].contains(lower) { return false }
            }
        }
        return defaultValue
    }

    func optStringArray(_ keys: String...) -> [String] {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let arr = raw as? [String] {
                return arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            }
            if let anyArr = raw as? [Any] {
                let mapped = anyArr.compactMap { elem -> String? in
                    if let s = elem as? String {
                        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        return t.isEmpty ? nil : t
                    }
                    if let n = elem as? NSNumber {
                        return n.stringValue
                    }
                    return nil
                }
                if !mapped.isEmpty { return mapped }
            }
        }
        return []
    }

    func optObjectArray(_ keys: String...) -> [[String: Any]] {
        for key in keys {
            guard let raw = self[key], !(raw is NSNull) else { continue }
            if let arr = raw as? [[String: Any]] {
                return arr
            }
            if let anyArr = raw as? [Any] {
                let dicts = anyArr.compactMap { $0 as? [String: Any] }
                if !dicts.isEmpty { return dicts }
            }
        }
        return []
    }
}

// MARK: - CRM Dial Return & Copy Hygiene Contracts (v1.1.7)

public struct PendingCrmDialSession: Equatable, Sendable {
    public let careCycleId: String
    public let leadName: String
    public let phoneNumber: String
    public let startedAt: Date

    public init(
        careCycleId: String,
        leadName: String,
        phoneNumber: String,
        startedAt: Date = Date()
    ) {
        self.careCycleId = careCycleId
        self.leadName = leadName
        self.phoneNumber = phoneNumber
        self.startedAt = startedAt
    }
}

public enum HrpForbiddenCopyList {
    /// Raw backend enum/code tokens that must never leak verbatim into user-facing Vietnamese UI copy.
    public static let rawEnumTokens: [String] = [
        "TEMPORARY_LOAN",
        "LOAN_HOME_ENTRY",
        "PENDING_HANDOFF",
        "HANDOFF_PENDING",
        "MISMATCH_PENDING",
        "DISPUTE_OPEN",
        "MAINTENANCE_MODE",
        "AUTH_LOGIN_MODE_MISMATCH",
        "ACCOUNT_NOT_AVAILABLE",
        "CARE_CYCLE_NOT_FOUND",
        "LOAN_TARGET_NOT_FOUND",
        "CRM_VALIDATION_ERROR",
        "CSRF_ORIGIN_MISMATCH",
        "DISALLOWED_AUTHORITY_HEADER",
        "WORKER_CLOSED_EPISODE_OVERLAP",
        "CRM_ADS_LOCKED",
        "UNCONFIRMED"
    ]

    /// Developer placeholder markers that must never appear in shipped UI copy.
    public static let placeholderTokens: [String] = [
        "TODO",
        "FIXME",
        "Coming soon",
        "Lorem ipsum",
        "undefined",
        "NaN"
    ]

    /// Legacy partner login switcher labels removed after Partner/CTV portal closure.
    public static let deprecatedPartnerLoginLabels: [String] = [
        "Đăng nhập Đối tác",
        "Đăng nhập Vendor",
        "Cổng Đối tác (Vendor / CTV)"
    ]

    public static let all: [String] = rawEnumTokens + placeholderTokens + deprecatedPartnerLoginLabels

    public static func violations(in text: String) -> [String] {
        var hits: [String] = []
        for token in rawEnumTokens + placeholderTokens {
            if text.contains(token) {
                hits.append(token)
            }
        }
        for label in deprecatedPartnerLoginLabels {
            if text.localizedCaseInsensitiveContains(label) {
                hits.append(label)
            }
        }
        return hits
    }
}
