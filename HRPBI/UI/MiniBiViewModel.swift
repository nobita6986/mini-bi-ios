import Foundation
import Combine
#if canImport(UIKit)
import UIKit
#endif
#if DEBUG || UAT_DIAGNOSTICS
import os
#endif

// MARK: - Root ViewModel (Single Source of Truth for App State)
// Mirrors Android's `ui/MiniBiViewModel.kt` 100%

#if DEBUG || UAT_DIAGNOSTICS
private let dashboardPerfLogger = Logger(subsystem: "com.aistudio.minibi", category: "DashboardPerf")
#endif

public enum ChangePasswordOutcome: Equatable, Sendable {
    case success
    case validationError(String)
    case invalidCurrentPassword(String)
    case sessionExpired
    case failure(String, code: String?)
}

public enum RecruitmentPostsTab: String, CaseIterable, Equatable, Sendable {
    case published
    case mine

    public var titleVi: String {
        switch self {
        case .published: return "Tin đang tuyển"
        case .mine: return "Tin của tôi"
        }
    }
}

public enum RecruitmentPostEditorMode: Equatable, Sendable {
    case create
    case edit(briefId: String, expectedVersion: Int, projectName: String, industrialParkName: String)
    case repost(sourceBriefId: String)

    public var navigationTitle: String {
        switch self {
        case .create: return "Đăng tin tuyển dụng"
        case .edit: return "Chỉnh sửa tin tuyển dụng"
        case .repost: return "Đăng lại tin tuyển dụng"
        }
    }
}

public struct WorkerProfilePersonalEditInput: Equatable, Sendable {
    public var displayName: String
    public var dateOfBirth: String
    public var gender: String
    public var phone: String
    public var address: String
    public var nationalIdIssuedAt: String
    public var nationalIdIssuedPlace: String

    public init(
        displayName: String = "",
        dateOfBirth: String = "",
        gender: String = "",
        phone: String = "",
        address: String = "",
        nationalIdIssuedAt: String = "",
        nationalIdIssuedPlace: String = ""
    ) {
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.gender = gender
        self.phone = phone
        self.address = address
        self.nationalIdIssuedAt = nationalIdIssuedAt
        self.nationalIdIssuedPlace = nationalIdIssuedPlace
    }
}

public struct WorkerProfilePrivilegedEditInput: Equatable, Sendable {
    public var displayName: String
    public var nationalId: String
    public var dateOfBirth: String
    public var gender: String
    public var phone: String
    public var address: String
    public var nationalIdIssuedAt: String
    public var nationalIdIssuedPlace: String
    public var reason: String

    public init(
        displayName: String = "",
        nationalId: String = "",
        dateOfBirth: String = "",
        gender: String = "",
        phone: String = "",
        address: String = "",
        nationalIdIssuedAt: String = "",
        nationalIdIssuedPlace: String = "",
        reason: String = ""
    ) {
        self.displayName = displayName
        self.nationalId = nationalId
        self.dateOfBirth = dateOfBirth
        self.gender = gender
        self.phone = phone
        self.address = address
        self.nationalIdIssuedAt = nationalIdIssuedAt
        self.nationalIdIssuedPlace = nationalIdIssuedPlace
        self.reason = reason
    }
}

public enum OverviewDisplayMode: String, Equatable, Sendable {
    case mySpace
    case deepReporting
}

public enum CrmHubSubTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case profiles
    case inbox
    case manage

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .profiles: return "Hồ sơ"
        case .inbox: return "Hộp thư"
        case .manage: return "Quản lý"
        }
    }

    public var systemIconName: String {
        switch self {
        case .profiles: return "person.2.wave.2.fill"
        case .inbox: return "tray.full.fill"
        case .manage: return "slider.horizontal.3"
        }
    }
}

public enum CrmLeadsViewMode: String, Equatable, Sendable {
    case list
    case kanban
}

public struct TemporaryLoanDecisionContext: Identifiable, Equatable, Sendable {
    public var id: String { targetEntryId }
    public let targetEntryId: String
    public let workerName: String
    public let homeProjectName: String?
    public let targetProjectName: String?
    public let notificationId: String?

    public init(
        targetEntryId: String,
        workerName: String,
        homeProjectName: String? = nil,
        targetProjectName: String? = nil,
        notificationId: String? = nil
    ) {
        self.targetEntryId = targetEntryId
        self.workerName = workerName
        self.homeProjectName = homeProjectName
        self.targetProjectName = targetProjectName
        self.notificationId = notificationId
    }
}

@MainActor
public final class MiniBiViewModel: ObservableObject {
    // MARK: - Dependencies
    public let repository: MiniBiRepository
    public let directEntryService: DirectEntryService
    public let workReportsService: WorkReportsAndReportingService
    public let attendanceOutboxService: AttendanceOutboxService
    public let timeAnchorManager: AttendanceTimeAnchorManager
    public let notificationService: NotificationService
    public let leaveService: LeaveService
    public let attendanceExplanationService: AttendanceExplanationService
    public let salaryAdvanceService: SalaryAdvanceService
    public let recruitmentPostService: RecruitmentPostService
    public let publicJobsService: PublicJobsPortalService
    public let partnerFinanceService: PartnerFinanceService
    public let taskReminderManager: TaskReminderManager
    public let homeService: HomeService
    public let crmService: CrmService
    public let crmInboxService: CrmInboxService
    public let assetHoldingsService: AssetHoldingsService
    public let pushNotificationManager: PushNotificationManager
    private let draftStoreDefaults: UserDefaults
    private var isAppSceneActive: Bool = true
    @Published public private(set) var serverCrmUnreadBadgeCount: Int? = nil
    private var isUnfilteredFullCrmInboxLoaded: Bool = false
    private var crmInboxLastSyncedReadThroughByScopeConv: [String: TimeInterval] = [:]
    private var crmInboxInFlightReadSyncKeys: Set<String> = []
    public private(set) var lastPushUnregisterTask: Task<Bool, Never>? = nil

    // MARK: - Environment & Theme
    @Published public var environmentConfig: AppEnvironmentConfig = .current
    @Published public var selectedTheme: MiniBiThemePalette = MiniBiThemes.hrPartner

    // MARK: - Auth & Session State
    @Published public var isBootstrapping: Bool = false
    @Published public var isAuthenticated: Bool = false
    @Published public var currentUser: MiniBiUser?
    @Published public var savedAccounts: [SavedLoginAccount] = []
    @Published public var savedPartnerAccounts: [SavedLoginAccount] = []
    @Published public var loginIdentifierInput: String = ""
    @Published public var loginPasswordInput: String = ""
    @Published public var rememberLoginChecked: Bool = true
    @Published public var rememberPartnerLoginChecked: Bool = true

    public func savedAccounts(for accountKind: SavedLoginAccountKind) -> [SavedLoginAccount] {
        accountKind == .partner ? [] : savedAccounts
    }

    private func reloadSavedLoginAccounts() {
        savedAccounts = repository.getSavedLoginAccounts(accountKind: .hrp).filter {
            $0.accountKind == .hrp && SavedLoginAccount.inferLegacyAccountKind(role: $0.role) == .hrp
        }
        savedPartnerAccounts = []
    }
    @Published public var isLoggingIn: Bool = false
    @Published public var loginErrorMessage: String?
    /// Legacy login mode property retained for compatibility; Partner portal is closed in v1.1.7 (`nil` = HRP only).
    @Published public var pendingLoginMode: String? = nil

    // MARK: - Navigation & Global Banner
    @Published public var currentDestination: MiniBiNavDestination = .attendance {
        didSet { syncPushActiveConversationContext() }
    }
    @Published public var selectedPartnerTab: PartnerPortalTab = .recruitment
    @Published public var selectedPartnerAccountSubSection: PartnerAccountSubSection? = nil
    @Published public var selectedPartnerPublicJobId: String? = nil
    @Published public var bannerMessage: String?
    @Published public var bannerIsError: Bool = false
    public var bannerAutoDismissDurationNanoseconds: UInt64 = 3_000_000_000
    private var bannerTokenGen: Int = 0
    private var bannerAutoDismissTask: Task<Void, Never>?
    private var hasExplicitDestinationOverride: Bool = false
    private var initialAttendanceLoadedGeneration: Int64?
    public private(set) var hasLoadedAttendanceHistoryInSession: Bool = false
    public private(set) var isSyncingTimeAnchor: Bool = false
    public private(set) var timeAnchorBackoffAttempt: Int = 0
    public private(set) var nextAllowedTimeAnchorSyncElapsedMs: Int64 = 0
    public private(set) var outboxBackoffAttempt: Int = 0
    public private(set) var nextAllowedOutboxFlushElapsedMs: Int64 = 0
    public var backoffJitterProvider: () -> Double = { Double.random(in: 0.0...1.0) }

    // MARK: - Home, Card 0 Personal Profile, Smart Quick-Launch & Shell Sheets (v1.1.7)
    @Published public var homeSummary: HomeSummaryPayload? = nil
    @Published public var homeLoading: Bool = false
    @Published public var homeError: String? = nil
    @Published public var isHomeSummaryUnavailable: Bool = false
    @Published public var overviewDisplayMode: OverviewDisplayMode = .mySpace
    @Published public var hrpProfile: HrpProfilePayload? = nil
    @Published public var hrpProfileLoading: Bool = false
    @Published public var hrpProfileError: String? = nil
    @Published public var isHrpProfileSheetPresented: Bool = false
    @Published public var hrpProfileStartInEditMode: Bool = false
    @Published public var hrpProfileSaving: Bool = false
    @Published public var hrpProfileSaveError: String? = nil
    private var hrpProfileSelfEditIdempotencyKey: String? = nil
    private var hrpProfileSelfEditFingerprint: String? = nil
    @Published public var homeQuickLaunchSlots: [HomeQuickLaunchSlot] = []
    @Published public var homePinnedQuickLaunchIds: Set<String> = []
    @Published public var activeSafariWebUrl: URL? = nil
    @Published public var isMoreMenuSheetPresented: Bool = false
    @Published public var isAccountMenuSheetPresented: Bool = false

    // MARK: - CRM PR #99 State (v1.1.7)
    @Published public var crmAccess: CrmAccessContext = .denied
    @Published public var crmAccessLoaded: Bool = false
    @Published public var isCrmUnavailable: Bool = false
    @Published public var crmCatalogs: CrmCatalogs? = nil
    @Published public var crmSelectedSubTab: CrmHubSubTab = .profiles {
        didSet { syncPushActiveConversationContext() }
    }
    @Published public var crmViewMode: CrmLeadsViewMode = .list
    @Published public var crmQuery: CrmLeadsQuery = CrmLeadsQuery()
    @Published public var crmLeads: [CrmCareCycleItem] = []
    @Published public var crmLeadsTotal: Int = 0
    @Published public var crmLeadsHasMore: Bool = false
    @Published public var crmLeadsLoading: Bool = false
    @Published public var crmLeadsError: String? = nil
    @Published public var crmSelectedLeadDetail: CrmCareCycleDetail? = nil
    @Published public var crmLeadDetailLoading: Bool = false
    @Published public var crmLeadDetailError: String? = nil
    @Published public var crmPendingDialSession: PendingCrmDialSession? = nil
    @Published public var crmQuickLogTarget: CrmCareCycleItem? = nil
    @Published public var crmConvertTarget: CrmCareCycleItem? = nil
    @Published public var crmHandoffs: CrmPendingHandoffsResponse? = nil
    @Published public var crmHandoffsLoading: Bool = false
    @Published public var crmDisputes: [CrmAttributionDisputeItem] = []
    @Published public var crmDisputesTotal: Int = 0
    @Published public var crmDisputesLoading: Bool = false
    @Published public var crmDisputesError: String? = nil
    @Published public var crmPresets: [CrmFilterPreset] = []
    @Published public var crmPolicy: CrmPolicySettings? = nil
    @Published public var crmMutationBusy: Bool = false
    @Published public var crmMutationError: String? = nil
    @Published public var crmNotifications: [CrmNotificationItem] = []
    @Published public var unreadCrmNotificationCount: Int = 0
    @Published public var isCrmHandoffsSheetPresented: Bool = false

    // MARK: - CRM Mobile Đợt 2 — Omnichannel Inbox State (Zalo OA & Fanpage)
    @Published public var crmInboxQuery: CrmInboxConversationsQuery = CrmInboxConversationsQuery(bucket: .myAssigned)
    @Published public var crmInboxConversations: [CrmInboxConversationSummary] = []
    @Published public var crmInboxTotal: Int = 0
    @Published public var crmInboxHasMore: Bool = false
    @Published public var crmInboxBucketCounts: CrmInboxBucketCounts = .zero
    @Published public var crmInboxLoading: Bool = false
    @Published public var crmInboxError: String? = nil
    @Published public var crmInboxSelectedConversationId: String? = nil {
        didSet { syncPushActiveConversationContext() }
    }
    @Published public var crmInboxActiveThread: CrmInboxThreadDetail? = nil
    @Published public var crmInboxThreadLoading: Bool = false
    @Published public var crmInboxThreadError: String? = nil
    @Published public var crmInboxSendingMessage: Bool = false
    @Published public var crmInboxThreadMutating: Bool = false
    @Published public var crmInboxThreadMutationError: String? = nil
    @Published public var crmInboxLastSendErrorCode: String? = nil
    @Published public var crmInboxProtectedOwnerBanner: String? = nil
    @Published public var crmInboxQuickReplies: [CrmInboxQuickReply] = []
    @Published public var crmInboxQuickRepliesLoaded: Bool = false
    @Published public var crmInboxQuickRepliesLoading: Bool = false
    @Published public var crmLeadEmbeddedThread: CrmInboxThreadDetail? = nil
    @Published public var crmLeadEmbeddedThreadCycleId: String? = nil
    @Published public var crmLeadEmbeddedThreadLoading: Bool = false
    @Published public var crmLeadEmbeddedThreadError: String? = nil
    @Published public private(set) var crmInboxReadRevision: Int = 0
    public let crmInboxLocalReadStore: CrmInboxLocalReadStore

    public var crmInboxListPollIntervalNanoseconds: UInt64 = 6_000_000_000
    public var crmInboxThreadPollIntervalNanoseconds: UInt64 = 4_500_000_000
    private var crmInboxListPollingTask: Task<Void, Never>? = nil
    private var crmInboxThreadPollingTask: Task<Void, Never>? = nil
    private var crmInboxThreadFetchGeneration: Int64 = 0
    private var crmInboxIdempotencyByIntent: [String: (fingerprint: String, key: String)] = [:]

    public var isCrmInboxListPollingActive: Bool {
        if let task = crmInboxListPollingTask {
            return !task.isCancelled
        }
        return false
    }

    public var isCrmInboxThreadPollingActive: Bool {
        if let task = crmInboxThreadPollingTask {
            return !task.isCancelled
        }
        return false
    }

    public var canOperateCrmInbox: Bool {
        isAuthenticated
            && currentUser?.isPartner != true
            && !isCrmUnavailable
            && (crmAccess.canOperateLeads || crmAccess.isManagerOrAdmin)
            && !crmAccess.isPureBodViewer
    }

    // MARK: - Temporary Loan Decision State (PR #101)
    @Published public var activeTemporaryLoanDecisionContext: TemporaryLoanDecisionContext? = nil
    @Published public var temporaryLoanDecisionSubmitting: Bool = false
    @Published public var temporaryLoanDecisionError: String? = nil

    private var crmIdempotencyKeysByIntent: [String: String] = [:]
    private var temporaryLoanDecisionIdempotencyByIntent: [String: String] = [:]
    private var workerChangeRequestIdempotencyByIntent: [String: String] = [:]
    private static let crmViewModeDefaultsKey = "bi:crm:leads_view_mode:v1"

    // MARK: - Notifications (Transfer Polling + List), Local Task Reminders & HRPartner Bulletin
    @Published public var notifications: [AppNotificationItem] = []
    @Published public var unreadNotificationCount: Int = 0
    @Published public var transferNotifications: [WorkerTransferNotificationItem] = []
    @Published public var unreadTransferNotificationCount: Int = 0
    @Published public var isLoadingTransferNotifications: Bool = false
    @Published public var activeTransferDeepLinkEntryId: String? = nil
    @Published public var activeTransferDeepLinkProjectId: String? = nil
    @Published public var activeTransferNotificationContext: WorkerTransferNotificationItem? = nil
    @Published public var transferDeepLinkErrorBanner: String? = nil
    @Published public var isNotificationSheetPresented: Bool = false

    public var totalNotificationBellBadgeCount: Int {
        max(0, unreadTransferNotificationCount)
            + max(0, unreadCrmNotificationCount)
            + max(0, unreadNotificationCount)
            + max(0, myAssetsNotificationsUnreadCount)
    }

    public var shouldShowTransferNotificationBell: Bool {
        shouldShowTopBarBulletinAndReminder && (
            !isWorkerIdentityLegacyFallback
                || !isCrmUnavailable
                || unreadTransferNotificationCount > 0
                || unreadCrmNotificationCount > 0
                || myAssetsNotificationsUnreadCount > 0
                || !transferNotifications.isEmpty
                || !crmNotifications.isEmpty
                || !myAssetsNotifications.isEmpty
                || !notifications.isEmpty
        )
    }
    @Published public var isTaskReminderSheetPresented: Bool = false
    @Published public var taskReminders: [TaskReminderItem] = []
    @Published public var isBulletinSheetPresented: Bool = false
    @Published public var isHrpChangePasswordSheetPresented: Bool = false
    @Published public private(set) var isChangingPassword: Bool = false
    @Published public var bulletinItems: [HrpBulletinItem] = HrpBulletinContract.REMOTE_API_ENABLED ? [] : HrpBulletinItem.defaultMockupItems
    @Published public var selectedBulletinCategory: HrpBulletinCategory = .all
    @Published public var selectedBulletinDetailId: String? = nil
    @Published public var selectedBulletinDetail: HrpBulletinItem? = nil
    @Published public var bulletinUnreadTotal: Int = 0
    @Published public var bulletinNextCursor: String? = nil
    @Published public var bulletinHasMore: Bool = false
    @Published public var isLoadingBulletins: Bool = false
    @Published public var isLoadingMoreBulletins: Bool = false
    @Published public var isLoadingBulletinDetail: Bool = false
    private var announcedNotificationIds: Set<Int64> = []

    public var enabledRemindersCount: Int {
        taskReminders.filter { $0.isEnabled }.count
    }

    public var filteredBulletinItems: [HrpBulletinItem] {
        if selectedBulletinCategory == .all {
            return bulletinItems
        }
        return bulletinItems.filter { $0.category == selectedBulletinCategory }
    }

    public var pinnedBulletinCount: Int {
        bulletinItems.filter { $0.isPinned }.count
    }

    public var unreadBulletinCount: Int {
        if HrpBulletinContract.REMOTE_API_ENABLED {
            return max(0, bulletinUnreadTotal)
        }
        return bulletinItems.filter { !$0.isRead }.count
    }

    // MARK: - Dashboard & CCCD Review State
    @Published public var selectedDashboardSubTab: DashboardSubTab = .overview {
        didSet {
            if !DashboardSubTab.primaryTabs.contains(selectedDashboardSubTab) {
                selectedDashboardSubTab = .overview
            }
        }
    }
    @Published public var selectedDatePreset: DateFilterPreset = .thisMonth
    @Published public var filterStartDate: String = ""
    @Published public var filterEndDate: String = ""
    @Published public var dashboardScope: String = "all"
    @Published public var isLoadingDashboard: Bool = false
    @Published public var dashboardErrorMessage: String = ""
    @Published public var generalOverview: GeneralOverviewData = GeneralOverviewData()
    @Published public var generalOverviewSnapshot: GeneralOverviewSnapshot? = nil
    @Published public var workforceDeepMetrics: WorkforceDeepMetricsData = WorkforceDeepMetricsData()
    @Published public var teamReport: TeamReportData = TeamReportData()
    @Published public var teamScopeOptions: [BiBucketItem] = []
    @Published public var selectedTeamBucketKey: String? = nil
    public var lastSelectedTeamBucketKey: String? = nil
    @Published public var selectedTeamReport: TeamReportSnapshot? = nil
    @Published public var isLoadingTeamReport: Bool = false
    @Published public var isLoadingMoreTeamDrillDown: Bool = false
    @Published public var teamReportErrorMessage: String? = nil
    @Published public var canViewTeamReport: Bool = true
    private var scopedTeamReportsByKey: [String: TeamReportSnapshot] = [:]
    @Published public var duplicateCccdReport: DuplicateCccdReportData = DuplicateCccdReportData()
    @Published public var duplicateSearchQuery: String = ""

    @Published public var cccdReviewFilterStatus: String = "ALL"
    @Published public var cccdReviewSearchQuery: String = ""
    @Published public var cccdReviewItems: [CccdReviewItem] = []
    @Published public var cccdReviewTotal: Int = 0
    @Published public var selectedCccdReviewItem: CccdReviewItem?
    @Published public var isLoadingCccdReview: Bool = false
    @Published public private(set) var hasLoadedDashboardInSession: Bool = false
    @Published public private(set) var lastDashboardPerfMeasurement: DashboardPerfMeasurement? = nil

    // MARK: - Direct Entry ("Cấp mới") State — Preserved Across Menu/Tab Switches!
    @Published public var newWorkerDraftRows: [NewWorkerEntryDraft] = [NewWorkerEntryDraft()]
    @Published public var directEntryOptions: DirectEntryAssigneeOptions = DirectEntryAssigneeOptions()
    @Published public var directEntryHistoryBatches: [DirectEntryBatchHistoryItem] = []
    @Published public var isSubmittingNewWorkers: Bool = false
    @Published public var pendingDuplicateConfirmCandidates: [DirectEntryDuplicateCandidate] = []
    @Published public var showDuplicateConfirmDialog: Bool = false
    @Published public var isWorkerIdentityLegacyFallback: Bool = false
    @Published public var directEntryRowErrors: [String: String] = [:]
    @Published public var intakeProfileEditRowId: String? = nil
    @Published public var intakeProfileEditSaving: Bool = false
    @Published public var intakeProfileEditError: String? = nil
    @Published public var intakeProfileEditConflictBanner: String? = nil
    private var directEntryLookupTasks: [String: Task<Void, Never>] = [:]
    private var directEntryLookupGenerationByRow: [String: Int64] = [:]
    private var directEntryLastLookedUpCccdByRow: [String: String] = [:]
    private var directEntryCreatePayloadFingerprintByRow: [String: String] = [:]
    private var directEntryPatchPayloadFingerprintByRow: [String: String] = [:]
    private var directEntryAttachPayloadFingerprintByRow: [String: String] = [:]

    // MARK: - Workers Management & Uploader Submissions State
    @Published public var selectedWorkerScope: String = ""
    @Published public var workerSearchQuery: String = ""
    @Published public var workerProjectFilter: String = ""
    @Published public var workerStatusFilter: String = ""
    @Published public var workerSourceFilter: WorkerDirectorySourceFilter = .all
    @Published public var workerBorrowedIdOnly: Bool = false
    @Published public var workers: [WorkerItem] = []
    @Published public var workersTotalCount: Int = 0
    @Published public var workersPage: Int = 1
    @Published public var workersTotalPages: Int = 1
    @Published public var workersHasMore: Bool = false
    @Published public var workersNextCursor: String? = nil
    @Published public var isLoadingWorkers: Bool = false
    @Published public var selectedWorkerDetail: WorkerItem?
    @Published public var selectedWorkerProfileDetail: WorkerProfileDetail? = nil
    @Published public var isLoadingWorkerProfileDetail: Bool = false
    @Published public var workerProfileDetailError: String? = nil
    @Published public var privilegedProfileEditSaving: Bool = false
    @Published public var privilegedProfileEditError: String? = nil
    @Published public var privilegedProfileEditConflictBanner: String? = nil
    @Published public var isUploadingWorkerContract: Bool = false
    @Published public var ownSubmissions: [DirectEntryBatchHistoryItem] = []
    @Published public var ownSubmissionsNextCursor: String?
    @Published public var ownSubmissionsHasMore: Bool = false
    @Published public var isLoadingOwnSubmissions: Bool = false
    @Published public var ownSubmissionsErrorMessage: String?
    private var activeWorkerSearchWorkerId: String? = nil
    private var workerProfileDetailGeneration: Int64 = 0
    private var privilegedProfileEditIdempotencyByWorker: [String: (fingerprint: String, key: String)] = [:]

    public private(set) var sessionGeneration: Int64 = 0
    private var inFlightTasks: [String: Task<Void, Never>] = [:]
    private var salaryAdvanceContextLoadedGeneration: Int64?
    private var dashboardLoadGeneration: Int64 = 0
    private var ownSubmissionsFetchGeneration: Int64 = 0
    private var openDirectEditGeneration: Int64 = 0
    private var openProposeChangeGeneration: Int64 = 0

    private struct SessionRequestToken: Equatable {
        let generation: Int64
        let userId: String
    }

    private func captureSessionToken() -> SessionRequestToken? {
        guard isAuthenticated,
              let uid = currentUser?.id.trimmingCharacters(in: .whitespacesAndNewlines),
              !uid.isEmpty else {
            return nil
        }
        return SessionRequestToken(generation: sessionGeneration, userId: uid)
    }

    private func isSessionValid(_ token: SessionRequestToken?) -> Bool {
        guard let token, isAuthenticated, sessionGeneration == token.generation else {
            return false
        }
        let currentUid = currentUser?.id.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !currentUid.isEmpty && currentUid.caseInsensitiveCompare(token.userId) == .orderedSame
    }

    private func cancelAllSessionTasks() {
        stopCrmInboxListPolling()
        stopCrmInboxThreadPolling()
        dashboardReloadTask?.cancel()
        dashboardReloadTask = nil
        salaryAdvanceWorkersFetchToken &+= 1
        salaryAdvanceSearchTask?.cancel()
        salaryAdvanceSearchTask = nil
        salaryAdvanceListSearchTask?.cancel()
        salaryAdvanceListSearchTask = nil
        cancelAllPartnerFinanceTasks()
        for (_, task) in directEntryLookupTasks {
            task.cancel()
        }
        directEntryLookupTasks.removeAll()
        for (_, task) in inFlightTasks {
            task.cancel()
        }
        inFlightTasks.removeAll()
    }

    private func cancelInFlightTasksWithPrefix(_ prefix: String) {
        for (key, task) in inFlightTasks where key.contains(":\(prefix)") {
            task.cancel()
            inFlightTasks.removeValue(forKey: key)
        }
    }

    private func runDeduplicatedSessionTask(
        key: String,
        force: Bool = false,
        operation: @escaping (SessionRequestToken) async -> Void
    ) async {
        guard let token = captureSessionToken() else { return }
        let compositeKey = "gen:\(token.generation):uid:\(token.userId.lowercased()):\(key)"
        if let existing = inFlightTasks[compositeKey] {
            if !force {
                await existing.value
                return
            }
            existing.cancel()
            inFlightTasks.removeValue(forKey: compositeKey)
        }
        let task = Task { @MainActor [weak self] in
            guard self != nil else { return }
            await operation(token)
        }
        inFlightTasks[compositeKey] = task
        await task.value
        if inFlightTasks[compositeKey] == task {
            inFlightTasks.removeValue(forKey: compositeKey)
        }
    }

    @MainActor
    public func performRefreshable(_ action: @escaping @MainActor () async -> Void) async {
        let task = Task { @MainActor in
            await action()
        }
        await task.value
    }

    public static func resolveVisibleWorkerTabs(for user: MiniBiUser?) -> [(key: String, label: String)] {
        guard let user else { return [] }
        return user.safeAllowedWorkerDirectoryScopes.compactMap { rawKey in
            switch rawKey {
            case "managed": return ("managed", "Dự án quản lý")
            case "recruited": return ("recruited", "Tôi tuyển")
            case "team": return ("team", "Nhóm quản lý")
            case "all": return ("all", "Toàn hệ thống")
            default: return nil
            }
        }
    }

    public var visibleWorkerTabs: [(key: String, label: String)] {
        Self.resolveVisibleWorkerTabs(for: currentUser)
    }

    public var visibleMainDestinations: [MiniBiNavDestination] {
        guard isAuthenticated, currentUser?.isPartner != true else { return [] }
        return MiniBiNavDestination.resolveMainNavigationDestinations(
            for: currentUser,
            hasCrmAccess: crmAccess.canAccess
        )
    }

    public var bottomBarNavigationLayout: (primarySlots: [BottomNavSlot], overflowDestinations: [MiniBiNavDestination]) {
        MiniBiNavDestination.resolveBottomBarSlots(
            allowed: visibleMainDestinations,
            hasCrmAccess: crmAccess.canAccess
        )
    }

    public var visiblePartnerTabs: [PartnerPortalTab] {
        guard isAuthenticated else { return [] }
        return PartnerPortalTab.resolveTabs(for: currentUser)
    }

    public var shouldShowTopBarBulletinAndReminder: Bool {
        isAuthenticated && currentUser?.isPartner != true
    }

    public var headerUserDisplayName: String {
        currentUser?.topBarDisplayName ?? ""
    }

    public var canAccessNewWorkerEntry: Bool {
        currentUser?.canAccessNewWorkerEntry == true
    }

    public var canAccessPartnerFinance: Bool {
        isAuthenticated && currentUser?.isVendorPartner == true
    }

    // MARK: - Recruitment Posts ("Tin tuyển dụng" — Read-Only) State
    @Published public var recruitmentPosts: [RecruitmentPostItem] = []
    @Published public var recruitmentTotalCount: Int? = nil
    @Published public var recruitmentCatalogTotalCount: Int? = nil
    @Published public var recruitmentServerIndustrialParks: [RecruitmentPostIndustrialParkSummary] = []
    @Published public var recruitmentServerLaborTypes: [RecruitmentPostLaborTypeSummary] = []
    @Published public var selectedRecruitmentIndustrialParkId: String? = nil
    @Published public var selectedRecruitmentLaborTypeKey: String? = nil
    @Published public var recruitmentPostsLoading: Bool = false
    @Published public var recruitmentPostsLoadingMore: Bool = false
    @Published public var recruitmentPostsError: String?
    @Published public var recruitmentPostsErrorCode: String?
    @Published public var recruitmentPostsHasMore: Bool = false
    @Published public var recruitmentPostsNextCursor: String?
    @Published public var recruitmentPostsSnapshotToken: String?
    @Published public var recruitmentPostsAccessDenied: Bool = false
    @Published public var recruitmentPostsFeatureUnavailable: Bool = false
    @Published public var selectedRecruitmentPostDetail: RecruitmentPostItem?
    @Published public var recruitmentPostDetailLoading: Bool = false
    @Published public var recruitmentPostDetailError: String?
    @Published public var recruitmentPostDetailBriefId: String?
    private var recruitmentPostsFetchGeneration: Int64 = 0
    private var recruitmentPostDetailFetchGeneration: Int64 = 0

    // My Recruitment Posts ("Tin của tôi" — Context / Mine / Create / Edit / Withdraw / Repost)
    @Published public var selectedRecruitmentPostsTab: RecruitmentPostsTab = .published
    @Published public var recruitmentPostContext: RecruitmentPostContext? = nil
    @Published public var recruitmentPostContextLoading: Bool = false
    @Published public var myRecruitmentPosts: [RecruitmentPostItem] = []
    @Published public var myRecruitmentPostsLoading: Bool = false
    @Published public var myRecruitmentPostsLoadingMore: Bool = false
    @Published public var myRecruitmentPostsError: String? = nil
    @Published public var myRecruitmentPostsHasMore: Bool = false
    @Published public var myRecruitmentPostsNextCursor: String? = nil
    @Published public var myRecruitmentPostsSnapshotToken: String? = nil
    @Published public var isRecruitmentPostEditorPresented: Bool = false
    @Published public var recruitmentPostEditorMode: RecruitmentPostEditorMode = .create
    @Published public var recruitmentPostEditorProjectId: String = ""
    @Published public var recruitmentPostEditorProvinceId: String = ""
    @Published public var recruitmentPostEditorIndustrialParkId: String = ""
    @Published public var recruitmentPostEditorDraft: RecruitmentPostContentDraft = RecruitmentPostContentDraft()
    @Published public var recruitmentPostEditorLoading: Bool = false
    @Published public var recruitmentPostEditorSubmitting: Bool = false
    @Published public var recruitmentPostEditorError: String? = nil
    @Published public var recruitmentPostWithdrawingBriefId: String? = nil
    private var myRecruitmentPostsFetchGeneration: Int64 = 0
    private var recruitmentPostMutationIdempotencyKeys: [String: (fingerprint: String, key: String)] = [:]

    // MARK: - Public Jobs Portal ("Sàn Việc Làm Miền Bắc" — Pre-login & Partner PR #63)
    @Published public var publicJobs: [PublicJobItem] = []
    @Published public var publicJobsPagination: PublicJobsPagination? = nil
    @Published public var publicJobsFacets: PublicJobsFacets? = nil
    @Published public var publicJobsQuery: PublicJobsQuery = PublicJobsQuery()
    @Published public var isLoadingPublicJobs: Bool = false
    @Published public var isLoadingMorePublicJobs: Bool = false
    @Published public var publicJobsError: String? = nil
    @Published public var selectedPublicJobSlug: String? = nil
    @Published public var selectedPublicJobDetail: PublicJobDetailResult? = nil
    @Published public var isLoadingPublicJobDetail: Bool = false
    @Published public var publicJobDetailError: String? = nil
    @Published public var quickApplyTargetJob: PublicJobItem? = nil
    @Published public var quickApplyApplicantName: String = ""
    @Published public var quickApplyApplicantPhone: String = ""
    @Published public var isSubmittingQuickApply: Bool = false
    @Published public var quickApplyErrorMessage: String? = nil
    @Published public var quickApplyFieldError: String? = nil
    @Published public var quickApplyResult: PublicQuickApplyResponse? = nil
    public private(set) var quickApplyIdempotencyTracker = PublicQuickApplyIdempotencyTracker()
    private var publicJobsFetchGeneration: Int64 = 0
    private var publicJobDetailFetchGeneration: Int64 = 0
    private var quickApplySubmitGeneration: Int64 = 0

    // MARK: - Partner Vendor Finance Ledger ("Sổ công nợ" — BI PR #65) State
    @Published public var selectedPartnerFinanceSubTab: PartnerFinanceSubTab = .overview
    @Published public var partnerFinanceProjectId: String? = nil
    @Published public var partnerFinanceContractType: PartnerFinanceContractTypeFilter = .all
    @Published public var partnerFinanceTransactionMonth: String? = nil
    @Published public var partnerFinanceTransactionCategory: PartnerFinanceTransactionCategoryFilter = .all
    @Published public var partnerFinanceTransactionPage: Int = 1
    @Published public var partnerFinanceTransactionPageSize: Int = PartnerFinanceContract.defaultPageSize
    @Published public var partnerFinanceMonthlyMonth: String = PartnerFinanceContract.currentHcmYearMonth()
    @Published public var partnerFinanceAvailableProjects: [PartnerFinanceAvailableProject] = []

    @Published public var partnerFinanceOverview: PartnerFinanceOverview? = nil
    @Published public var isLoadingPartnerFinanceOverview: Bool = false
    @Published public var partnerFinanceOverviewError: String? = nil
    @Published public var partnerFinanceOverviewErrorKind: PartnerFinanceErrorKind? = nil
    @Published public var hasLoadedPartnerFinanceOverview: Bool = false

    @Published public var partnerFinanceTransactionsPage: PartnerFinanceTransactionsPage? = nil
    @Published public var isLoadingPartnerFinanceTransactions: Bool = false
    @Published public var partnerFinanceTransactionsError: String? = nil
    @Published public var partnerFinanceTransactionsErrorKind: PartnerFinanceErrorKind? = nil
    @Published public var hasLoadedPartnerFinanceTransactions: Bool = false

    @Published public var partnerFinanceMonthlyReport: PartnerFinanceMonthlyReport? = nil
    @Published public var isLoadingPartnerFinanceMonthly: Bool = false
    @Published public var partnerFinanceMonthlyError: String? = nil
    @Published public var partnerFinanceMonthlyErrorKind: PartnerFinanceErrorKind? = nil
    @Published public var hasLoadedPartnerFinanceMonthly: Bool = false

    private var partnerFinanceOverviewTask: Task<Void, Never>?
    private var partnerFinanceTransactionsTask: Task<Void, Never>?
    private var partnerFinanceMonthlyTask: Task<Void, Never>?
    private var partnerFinanceOverviewGeneration: Int64 = 0
    private var partnerFinanceTransactionsGeneration: Int64 = 0
    private var partnerFinanceMonthlyGeneration: Int64 = 0

    // MARK: - Direct Edit ("Sửa trực tiếp") State
    @Published public var directEditWorkerTarget: WorkerItem?
    @Published public var directEditBaselineDetail: WorkerEntryDetail?
    @Published public var directEditLoadingDetail: Bool = false
    @Published public var directEditSavingProfile: Bool = false
    @Published public var directEditErrorMessage: String?
    @Published public var directEditFieldErrors: [String: String] = [:]
    @Published public var directEditProfileSavedMessage: String?
    @Published public var directEditFileStatuses: [String: DirectEditFileStatus] = [:]

    // MARK: - Propose Change ("Đề xuất thay đổi" 1-tap) State
    @Published public var proposeChangeWorkerTarget: WorkerItem?
    @Published public var proposeChangeEntryDetail: WorkerEntryDetail?
    @Published public var proposeChangeLoadingDetail: Bool = false
    @Published public var proposeChangeErrorMessage: String?

    // MARK: - Salary Advance ("Ứng lương" for QLDA) State
    @Published public var salaryAdvanceContext: SalaryAdvanceActorContext?
    @Published public var salaryAdvanceSheetOpen: Bool = false
    @Published public var salaryAdvanceWorkspaceTab: String = "CREATE"
    @Published public var salaryAdvanceSelectedProjectId: String?
    @Published public var salaryAdvanceWorkerSearch: String = ""
    @Published public var salaryAdvanceWorkerEligibilityFilter: String = "ALL"
    @Published public var salaryAdvanceWorkerPickerExpanded: Bool = true
    @Published public var salaryAdvanceWorkers: [SalaryAdvanceWorkerOption] = []
    @Published public var salaryAdvanceWorkersLoading: Bool = false
    @Published public var salaryAdvanceWorkersLoadingMore: Bool = false
    @Published public var salaryAdvanceWorkersError: String?
    @Published public var salaryAdvanceWorkersNextCursor: String?
    @Published public var salaryAdvanceWorkersHasMore: Bool = false
    @Published public var salaryAdvanceSelectedWorkerId: String?
    @Published public var salaryAdvancePaymentMethod: String = SalaryAdvanceContract.paymentMethodCash
    @Published public var salaryAdvanceAmountRaw: String = ""
    @Published public var salaryAdvanceInitialContent: String = ""
    @Published public var salaryAdvanceCreateSubmitting: Bool = false
    @Published public var salaryAdvanceCreateError: String?
    @Published public var salaryAdvancePendingIdempotencyKey: String?
    @Published public var salaryAdvancePendingSignature: String?

    // Salary Advance Quick STK / BANK_QR Update State (PR #154 & #399)
    @Published public var salaryAdvanceQuickBankCatalog: [DirectEntryCatalogBank] = []
    @Published public var salaryAdvanceQuickBankCatalogLoading: Bool = false
    @Published public var salaryAdvanceQuickBankSaving: Bool = false
    @Published public var salaryAdvanceQuickBankError: String? = nil
    @Published public var salaryAdvanceQuickQrUploading: Bool = false
    @Published public var salaryAdvanceQuickQrError: String? = nil
    @Published public var salaryAdvanceQuickPortraitUploading: Bool = false
    @Published public var salaryAdvanceQuickPortraitError: String? = nil
    @Published public var salaryAdvanceDetailPortraitUploading: Bool = false
    @Published public var salaryAdvanceDetailPortraitError: String? = nil

    // Salary Advance PM Queue Request List State
    @Published public var salaryAdvanceRequests: [SalaryAdvanceRequestSummary] = []
    @Published public var salaryAdvanceRequestsLoading: Bool = false
    @Published public var salaryAdvanceRequestsLoadingMore: Bool = false
    @Published public var salaryAdvanceRequestsError: String?
    @Published public var salaryAdvanceRequestsNextCursor: String?
    @Published public var salaryAdvanceRequestsHasMore: Bool = false
    @Published public var salaryAdvancePmBadgeCount: Int = 0
    @Published public var salaryAdvanceListQueue: String = "PM"
    @Published public var salaryAdvanceListCompletionFilter: SalaryAdvanceCompletionFilter = .pending
    @Published public var salaryAdvanceListProjectFilter: String = "ALL"
    @Published public var salaryAdvanceListStateFilter: String = "ALL"
    @Published public var salaryAdvanceListEvidenceFilter: String = "ALL"
    @Published public var salaryAdvanceListCreatorFilter: String = "ALL"
    @Published public var salaryAdvanceListSearch: String = ""

    // MARK: - My Assets & Handover Notifications ("Tài sản của tôi" — PR #142) State
    @Published public var isMyAssetsSheetPresented: Bool = false
    @Published public var myAssetsSelectedTab: String = "HOLDINGS"
    @Published public var myAssetsHoldingsData: AssetPersonHoldingsData? = nil
    @Published public var myAssetsLoading: Bool = false
    @Published public var myAssetsError: String? = nil
    @Published public var myAssetsAcknowledgingHoldingIds: Set<String> = []
    @Published public var myAssetsHighlightedHoldingId: String? = nil
    @Published public var myAssetsHighlightedAssetId: String? = nil
    @Published public var myAssetsNotifications: [AssetNotificationItem] = []
    @Published public var myAssetsNotificationsUnreadCount: Int = 0
    @Published public var myAssetsNotificationsLoading: Bool = false

    // Salary Advance Request Detail, Messages, Actions & Evidence Upload State
    @Published public var salaryAdvanceSelectedRequestId: String?
    @Published public var salaryAdvanceActiveDetail: SalaryAdvanceRequestDetail?
    @Published public var salaryAdvanceDetailLoading: Bool = false
    @Published public var salaryAdvanceDetailError: String?
    @Published public var salaryAdvanceConflictBanner: String?
    @Published public var salaryAdvanceSelectedEvidenceVersion: Int?
    @Published public var salaryAdvanceMessageDraft: String = ""
    @Published public var salaryAdvanceMessageSubmitting: Bool = false
    @Published public var salaryAdvanceActionNoteDraft: String = ""
    @Published public var salaryAdvanceActionSubmitting: Bool = false
    @Published public var salaryAdvanceEvidenceCaptionDraft: String = ""
    @Published public var salaryAdvanceEvidenceUploading: Bool = false
    @Published public var salaryAdvanceEvidenceUploadProgress: String? = nil
    @Published public var salaryAdvanceEvidenceReviewSubmitting: Bool = false
    @Published public var salaryAdvanceEvidenceError: String?
    private var salaryAdvanceMessageIdempotencyKey: String = UUID().uuidString.lowercased()
    private var salaryAdvanceActionIdempotencyKey: String = UUID().uuidString.lowercased()
    private var salaryAdvanceEvidenceReserveKey: String = UUID().uuidString.lowercased()
    private var salaryAdvanceEvidenceFinalizeKey: String = UUID().uuidString.lowercased()
    private var salaryAdvanceEvidenceReviewIdempotencyKey: String = UUID().uuidString.lowercased()

    @Published public var salaryAdvanceHistoryOpen: Bool = false
    @Published public var salaryAdvanceHistoryTargetRequestId: String?
    @Published public var salaryAdvanceHistoryPeriodMode: String = SalaryAdvanceContract.periodModeLast30Days
    @Published public var salaryAdvanceHistoryMonth: String = ""
    @Published public var salaryAdvanceHistoryFromDate: String = ""
    @Published public var salaryAdvanceHistoryToDate: String = ""
    @Published public var salaryAdvanceHistoryLoading: Bool = false
    @Published public var salaryAdvanceHistoryLoadingMore: Bool = false
    @Published public var salaryAdvanceHistoryError: String?
    @Published public var salaryAdvanceHistoryResponse: SalaryAdvanceWorkerHistoryResponse?
    @Published public var salaryAdvanceHistoryItems: [SalaryAdvanceWorkerHistoryItem] = []
    @Published public var salaryAdvanceHistoryNextCursor: String?
    @Published public var salaryAdvanceHistoryHasMore: Bool = false
    private var salaryAdvanceSearchTask: Task<Void, Never>?
    private var salaryAdvanceWorkersFetchToken: Int = 0
    private var salaryAdvanceListSearchTask: Task<Void, Never>?

    // MARK: - Attendance State
    @Published public var attendanceTimeEvaluation: AnchorEvaluationResult
    @Published public var attendanceOutboxItems: [AttendanceOutboxItem] = []
    @Published public var todayServerAttendanceCount: Int = 0
    @Published public var isSubmittingAttendance: Bool = false
    @Published public var isSyncingAttendance: Bool = false
    @Published public var selectedAttendanceHistoryDate: String = LeaveContract.todayVietnamIsoDate()
    @Published public var attendanceHistoryPage: Int = 1
    @Published public var attendanceHistoryHasMore: Bool = false
    @Published public var attendanceHistoryTotalCount: Int = 0
    @Published public var isLoadingMoreAttendanceHistory: Bool = false

    // MARK: - Leave Request ("Xin nghỉ") & Leave Approval ("Duyệt nghỉ") State
    @Published public var activeAttendanceTab: AttendanceAreaTab = .checkIn
    @Published public var leaveYear: Int = LeaveContract.currentVietnamLeaveYear()
    @Published public var myLeaveSummary: LeaveMeSummaryProjection?
    @Published public var isLoadingMyLeave: Bool = false
    @Published public var myLeaveError: String?
    @Published public var myLeaveErrorCode: String?
    @Published public var leaveDraftDays: [LeaveDraftDayInput] = []
    @Published public var leaveDraftReason: String = ""
    @Published public var isMutatingLeave: Bool = false
    @Published public var leaveMutationError: String?
    @Published public var leaveInboxStatusFilter: String = "PENDING"
    @Published public var leaveInboxSearch: String = ""
    @Published public var leaveInboxLeaveTypeFilter: String = "ALL"
    @Published public var leaveInboxUnitKindFilter: String = "ALL"
    @Published public var leaveInboxFromDate: String = ""
    @Published public var leaveInboxToDate: String = ""
    @Published public var leaveInboxPage: Int = 1
    @Published public var leaveApprovalInbox: LeaveApprovalInboxProjection?
    @Published public var isLoadingLeaveInbox: Bool = false
    @Published public var isLoadingMoreLeaveInbox: Bool = false
    @Published public var leaveInboxError: String?
    private var leaveInboxSearchTask: Task<Void, Never>?

    // Employee Leave History & Balance Sheet State (PR #154 / #403)
    @Published public var leaveEmployeeHistoryOpen: Bool = false
    @Published public var leaveEmployeeHistoryTargetUserId: String? = nil
    @Published public var leaveEmployeeHistoryTargetName: String = ""
    @Published public var leaveEmployeeHistoryYear: Int = LeaveContract.currentVietnamLeaveYear()
    @Published public var leaveEmployeeHistoryYearMonth: String = ""
    @Published public var leaveEmployeeHistoryStatusFilter: String = "ALL"
    @Published public var leaveEmployeeHistoryPage: Int = 1
    @Published public var leaveEmployeeHistoryLoading: Bool = false
    @Published public var leaveEmployeeHistoryError: String? = nil
    @Published public var leaveEmployeeHistoryData: LeaveEmployeeHistoryProjection? = nil
    private var leaveEmployeeHistorySeq: Int = 0

    // MARK: - Attendance Explanation ("Giải trình") & Approval ("Xét duyệt giải trình") State
    @Published public var explanationSelectedDate: String = AttendanceExplanationContract.todayVietnamIsoDate()
    @Published public var myExplanationsOverview: AttendanceMyExplanationsOverviewProjection?
    @Published public var isLoadingMyExplanations: Bool = false
    @Published public var isLoadingMoreMyExplanations: Bool = false
    @Published public var myExplanationsError: String?
    @Published public var myExplanationsErrorCode: String?
    @Published public var isMutatingExplanation: Bool = false
    @Published public var explanationMutationError: String?
    @Published public var explanationInboxStatusFilter: String = "PENDING"
    @Published public var explanationInboxPage: Int = 1
    @Published public var explanationApprovalInbox: AttendanceExplanationApprovalInboxProjection?
    @Published public var isLoadingExplanationInbox: Bool = false
    @Published public var isLoadingMoreExplanationInbox: Bool = false
    @Published public var explanationInboxError: String?
    @Published public var explanationInboxErrorCode: String?

    // MARK: - Work Reports State
    @Published public var selectedWorkReportsSubTab: WorkReportsSubTab = .actionable
    @Published public var workReportObligations: [WorkReportObligationItem] = []
    @Published public var workReportHistoryFilterByDate: Bool = false
    @Published public var workReportHistorySelectedDate: String = LeaveContract.todayVietnamIsoDate()
    @Published public var selectedObligationEditor: WorkReportObligationItem?
    @Published public var editorFieldValues: [String: String] = [:]
    @Published public var isLoadingWorkReports: Bool = false
    @Published public var isSavingWorkReport: Bool = false
    @Published public var workReportReviews: [WorkReportReviewItem] = []
    @Published public var workReportReviewsPage: Int = 1
    @Published public var workReportReviewsNextCursor: String? = nil
    @Published public var workReportReviewsHasMore: Bool = false
    @Published public var isLoadingMoreWorkReportReviews: Bool = false
    @Published public var selectedReviewDetail: WorkReportReviewItem?
    @Published public var workReportTemplates: [WorkReportTemplateOption] = []
    @Published public var workReportAnalytics: WorkReportsAnalyticsSnapshot = WorkReportsAnalyticsSnapshot()
    @Published public var workReportAnalyticsOptions: WorkReportAnalyticsOptions = WorkReportAnalyticsOptions()
    @Published public var selectedWorkReportAnalyticsTemplateId: String = ""
    @Published public var isLoadingWorkReportAnalytics: Bool = false

    // MARK: - Pagination Load-More State for Workers & CCCD
    @Published public var isLoadingMoreWorkers: Bool = false
    @Published public var cccdReviewPage: Int = 1
    @Published public var isLoadingMoreCccdReview: Bool = false
    @Published public var isLoadingMoreDuplicateCccd: Bool = false

    public init(
        repository: MiniBiRepository = .shared,
        directEntryService: DirectEntryService = .shared,
        workReportsService: WorkReportsAndReportingService = .shared,
        attendanceOutboxService: AttendanceOutboxService = .shared,
        timeAnchorManager: AttendanceTimeAnchorManager = .shared,
        notificationService: NotificationService = .shared,
        leaveService: LeaveService = .shared,
        attendanceExplanationService: AttendanceExplanationService = .shared,
        salaryAdvanceService: SalaryAdvanceService = .shared,
        recruitmentPostService: RecruitmentPostService = .shared,
        taskReminderManager: TaskReminderManager = .shared,
        draftStoreDefaults: UserDefaults = .standard,
        publicJobsService: PublicJobsPortalService = .shared,
        partnerFinanceService: PartnerFinanceService = .shared,
        homeService: HomeService? = nil,
        crmService: CrmService? = nil,
        crmInboxService: CrmInboxService? = nil,
        assetHoldingsService: AssetHoldingsService? = nil,
        pushNotificationManager: PushNotificationManager? = nil
    ) {
        self.repository = repository
        self.directEntryService = directEntryService
        self.workReportsService = workReportsService
        self.attendanceOutboxService = attendanceOutboxService
        self.timeAnchorManager = timeAnchorManager
        self.notificationService = notificationService
        self.leaveService = leaveService
        self.attendanceExplanationService = attendanceExplanationService
        self.salaryAdvanceService = salaryAdvanceService
        self.recruitmentPostService = recruitmentPostService
        self.publicJobsService = publicJobsService
        self.partnerFinanceService = partnerFinanceService
        self.taskReminderManager = taskReminderManager
        self.homeService = homeService ?? HomeService(httpClient: repository.httpClient)
        self.crmService = crmService ?? CrmService(httpClient: repository.httpClient)
        let resolvedCrmInboxService = crmInboxService ?? CrmInboxService(httpClient: repository.httpClient)
        self.crmInboxService = resolvedCrmInboxService
        self.assetHoldingsService = assetHoldingsService ?? AssetHoldingsService(httpClient: repository.httpClient)
        if let pushNotificationManager {
            self.pushNotificationManager = pushNotificationManager
        } else if repository === MiniBiRepository.shared {
            self.pushNotificationManager = .shared
        } else {
            self.pushNotificationManager = PushNotificationManager(
                httpClient: repository.httpClient,
                crmInboxService: resolvedCrmInboxService,
                keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.isolated.\(UUID().uuidString)"),
                userDefaults: draftStoreDefaults,
                systemBridge: NoopPushNotificationBridge()
            )
        }
        self.draftStoreDefaults = draftStoreDefaults
        self.crmInboxLocalReadStore = CrmInboxLocalReadStore(userDefaults: draftStoreDefaults)
        if let storedViewModeRaw = draftStoreDefaults.string(forKey: Self.crmViewModeDefaultsKey),
           let storedViewMode = CrmLeadsViewMode(rawValue: storedViewModeRaw) {
            self.crmViewMode = storedViewMode
        }
        self.attendanceTimeEvaluation = timeAnchorManager.evaluateAnchor()
        self.taskReminders = taskReminderManager.reconcileExpiredOnceReminders()

        let bundleEnv = AppEnvironmentConfig.current
        #if UAT_DIAGNOSTICS
        let resolvedEnv = bundleEnv
        #else
        let resolvedEnv = AppEnvironmentConfig.forVariant(
            .release,
            marketingVersion: bundleEnv.marketingVersion,
            buildNumber: bundleEnv.buildNumber
        )
        #endif
        self.environmentConfig = resolvedEnv
        self.repository.setSelectedEnvironmentVariant(resolvedEnv.variant)
        self.repository.httpClient.setBaseUrl(resolvedEnv.defaultBaseUrl)

        self.selectedTheme = MiniBiThemes.byId(repository.getSelectedThemeId())
        reloadSavedLoginAccounts()
        if let firstAccount = savedAccounts.first {
            self.loginIdentifierInput = firstAccount.identifier
        }
        applyDatePreset(.all, reload: false)

        self.attendanceOutboxService.onOutboxChanged = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self,
                      self.currentUser?.isPartner != true,
                      let username = self.currentUser?.username,
                      !username.isEmpty else { return }
                self.attendanceOutboxItems = self.attendanceOutboxService.listItemsForUser(userKey: username)
                self.todayServerAttendanceCount = max(
                    self.todayServerAttendanceCount,
                    self.attendanceOutboxService.todaySyncedCountForUser(userKey: username)
                )
            }
        }

        self.attendanceOutboxService.onResolvedEmployeeDisplayName = { [weak self] resolvedName in
            Task { @MainActor [weak self] in
                self?.applyResolvedCurrentUserFullNameIfNeeded(resolvedName)
            }
        }

        self.taskReminderManager.onRemindersChanged = { [weak self] updated in
            Task { @MainActor [weak self] in
                self?.taskReminders = updated
            }
        }

        TaskReminderNotificationDelegate.shared.onOpenBulletinNotification = { [weak self] bulletinId in
            Task { @MainActor [weak self] in
                self?.openBulletinFromNotification(bulletinId: bulletinId)
            }
        }

        self.pushNotificationManager.onOpenCrmConversation = { [weak self] target in
            Task { @MainActor [weak self] in
                self?.handleIncomingPushDeepLink(target)
            }
        }

        self.pushNotificationManager.onForegroundActiveConversationPush = { [weak self] payload in
            Task { @MainActor [weak self] in
                await self?.handleForegroundActiveConversationPush(payload)
            }
        }

        self.pushNotificationManager.onForegroundBackgroundConversationPush = { [weak self] payload in
            Task { @MainActor [weak self] in
                await self?.handleForegroundBackgroundConversationPush(payload)
            }
        }

        self.pushNotificationManager.onSilentSyncReceived = { [weak self] payload in
            Task { @MainActor [weak self] in
                await self?.handleSilentPushSync(payload)
            }
        }

        self.pushNotificationManager.onQuickReplySucceeded = { [weak self] convId, result, payload in
            guard let self else { return false }
            return await self.handleQuickReplySucceeded(conversationId: convId, result: result, payload: payload)
        }

        self.pushNotificationManager.onOpenAssetHandover = { [weak self] payload in
            Task { @MainActor [weak self] in
                self?.handleIncomingAssetPushDeepLink(payload)
            }
        }

        self.pushNotificationManager.onForegroundAssetPush = { [weak self] payload in
            Task { @MainActor [weak self] in
                await self?.handleForegroundAssetPush(payload)
            }
        }

        if !HrpBulletinContract.REMOTE_API_ENABLED {
            reloadBulletins()
        }
    }

    // MARK: - HRPartner Bulletin ("Thông báo") & Unified CRM App Icon Badge Sync

    public var crmInboxEffectiveUnreadTotalCount: Int {
        _ = crmInboxReadRevision
        guard canOperateCrmInbox else { return 0 }
        return crmInboxConversations.reduce(0) { $0 + effectiveCrmInboxUnreadCount(for: $1) }
    }

    /// Single source of truth for OS App Icon Badge matching APNs `aps.badge` (CRM unread only; never mixed with bulletins
    /// and never clobbered to `0` by an unloaded or filtered inbox snapshot).
    public var resolvedCrmAppIconBadgeCount: Int? {
        guard isAuthenticated, currentUser?.isPartner != true else {
            return 0
        }
        if let authoritative = serverCrmUnreadBadgeCount {
            return max(0, authoritative)
        }
        if isUnfilteredFullCrmInboxLoaded && canOperateCrmInbox {
            return max(0, crmInboxEffectiveUnreadTotalCount)
        }
        return nil
    }

    public func syncAppIconBadge() {
        guard let targetBadge = resolvedCrmAppIconBadgeCount else { return }
        pushNotificationManager.syncBadgeCount(targetBadge)
    }

    public func syncAppIconBadgeAsync() async {
        guard let targetBadge = resolvedCrmAppIconBadgeCount else { return }
        await pushNotificationManager.syncBadgeCountAsync(targetBadge)
    }

    /// Updates Bulletin unread tracking & cleans delivered/pending bulletin notifications when `0`,
    /// without touching the CRM-driven OS App Icon Badge.
    public func syncBulletinAppBadge() {
        let targetBulletinUnread = (isAuthenticated && currentUser?.isPartner != true) ? unreadBulletinCount : 0
        taskReminderManager.syncAppIconBadgeCount(targetBulletinUnread)
    }

    private func loadPersistedReadBulletinIds() -> Set<String> {
        let arr = UserDefaults.standard.stringArray(forKey: HrpBulletinContract.readBulletinIdsStorageKey) ?? []
        return Set(arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
    }

    private func savePersistedReadBulletinIds(_ ids: Set<String>) {
        UserDefaults.standard.set(Array(ids).sorted(), forKey: HrpBulletinContract.readBulletinIdsStorageKey)
    }

    private func loadPersistedNotifiedBulletinIds() -> Set<String> {
        let arr = UserDefaults.standard.stringArray(forKey: HrpBulletinContract.notifiedBulletinIdsStorageKey) ?? []
        return Set(arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
    }

    private func savePersistedNotifiedBulletinIds(_ ids: Set<String>) {
        UserDefaults.standard.set(Array(ids).sorted(), forKey: HrpBulletinContract.notifiedBulletinIdsStorageKey)
    }

    public func reloadBulletins(notifyNewItems: Bool = false) {
        guard isAuthenticated, let user = currentUser, !user.isPartner else {
            bulletinUnreadTotal = 0
            syncBulletinAppBadge()
            return
        }
        if !HrpBulletinContract.REMOTE_API_ENABLED {
            let readIds = loadPersistedReadBulletinIds()
            bulletinItems = HrpBulletinItem.defaultMockupItems.map { item in
                var copy = item
                if readIds.contains(copy.id) {
                    copy.isRead = true
                }
                return copy
            }
            bulletinUnreadTotal = bulletinItems.filter { !$0.isRead }.count
            syncBulletinAppBadge()
            if notifyNewItems {
                _ = notifyUnannouncedBulletinsIfNeeded(postSystemNotification: true)
            }
            return
        }
        Task { [weak self] in
            await self?.loadBulletins(reset: true, notifyNewItems: notifyNewItems)
        }
    }

    public func loadBulletins(
        category: HrpBulletinCategory? = nil,
        reset: Bool = true,
        notifyNewItems: Bool = false
    ) async {
        guard isAuthenticated, let user = currentUser, !user.isPartner else {
            bulletinItems = []
            bulletinUnreadTotal = 0
            bulletinNextCursor = nil
            bulletinHasMore = false
            syncBulletinAppBadge()
            return
        }
        guard HrpBulletinContract.REMOTE_API_ENABLED else {
            reloadBulletins(notifyNewItems: notifyNewItems)
            return
        }
        guard isAuthenticated, let token = captureSessionToken() else {
            bulletinItems = []
            bulletinUnreadTotal = 0
            bulletinNextCursor = nil
            bulletinHasMore = false
            syncBulletinAppBadge()
            return
        }

        let targetCategory = category ?? selectedBulletinCategory
        let cursorToSend: String? = reset ? nil : bulletinNextCursor
        if !reset && (cursorToSend == nil || !bulletinHasMore || isLoadingBulletins || isLoadingMoreBulletins) {
            return
        }

        if reset {
            isLoadingBulletins = true
        } else {
            isLoadingMoreBulletins = true
        }
        defer {
            if isSessionValid(token) {
                isLoadingBulletins = false
                isLoadingMoreBulletins = false
            }
        }

        let response = await repository.httpClient.request(
            method: "GET",
            path: "/api/bulletins",
            queryItems: HrpBulletinContract.buildListQueryItems(
                category: targetCategory,
                pageSize: 10,
                cursor: cursorToSend
            )
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }

        if response.statusCode == 404 {
            if reset {
                bulletinItems = []
            }
            bulletinUnreadTotal = 0
            bulletinNextCursor = nil
            bulletinHasMore = false
            syncBulletinAppBadge()
            return
        }

        guard response.isSuccess, let root = response.jsonObject else {
            return
        }

        let page = HrpBulletinContract.parseListResponse(root)
        if reset {
            bulletinItems = page.items
        } else {
            let existingIds = Set(bulletinItems.map(\.id))
            let newItems = page.items.filter { !existingIds.contains($0.id) }
            bulletinItems.append(contentsOf: newItems)
        }
        bulletinUnreadTotal = page.unreadCount
        bulletinNextCursor = page.nextCursor
        bulletinHasMore = page.hasMore
        syncBulletinAppBadge()

        if notifyNewItems {
            _ = notifyUnannouncedBulletinsIfNeeded(postSystemNotification: true)
        }
    }

    public func loadMoreBulletins() async {
        await loadBulletins(category: selectedBulletinCategory, reset: false, notifyNewItems: false)
    }

    public func selectBulletinCategory(_ category: HrpBulletinCategory) async {
        selectedBulletinCategory = category
        guard HrpBulletinContract.REMOTE_API_ENABLED else { return }
        await loadBulletins(category: category, reset: true, notifyNewItems: false)
    }

    public func loadBulletinDetail(bulletinId: String) async {
        guard isAuthenticated, let user = currentUser, !user.isPartner else { return }
        let cleanId = bulletinId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        if let localMatch = bulletinItems.first(where: { $0.id == cleanId }) {
            selectedBulletinDetail = localMatch
        }
        guard HrpBulletinContract.REMOTE_API_ENABLED, isAuthenticated, let token = captureSessionToken() else {
            return
        }

        isLoadingBulletinDetail = true
        defer {
            if isSessionValid(token) {
                isLoadingBulletinDetail = false
            }
        }

        let response = await repository.httpClient.request(
            method: "GET",
            path: HrpBulletinContract.buildDetailPath(bulletinId: cleanId),
            queryItems: []
        )
        guard !Task.isCancelled, isSessionValid(token), response.isSuccess, let root = response.jsonObject else {
            return
        }
        if var parsed = HrpBulletinContract.parseDetailResponse(root) {
            if let idx = bulletinItems.firstIndex(where: { $0.id == cleanId }) {
                if bulletinItems[idx].isRead {
                    parsed.isRead = true
                }
                bulletinItems[idx] = parsed
            }
            if selectedBulletinDetailId == cleanId {
                selectedBulletinDetail = parsed
            }
        }
    }

    /// Detects unread bulletins that have not yet been announced on this device, marks them as announced,
    /// and optionally posts a native iOS system notification + in-app banner.
    @discardableResult
    public func notifyUnannouncedBulletinsIfNeeded(postSystemNotification: Bool = false) -> [HrpBulletinItem] {
        var notifiedIds = loadPersistedNotifiedBulletinIds()
        let useRemote = HrpBulletinContract.REMOTE_API_ENABLED
        let readIds = useRemote ? Set<String>() : loadPersistedReadBulletinIds()
        var newlyDiscovered: [HrpBulletinItem] = []

        for item in bulletinItems where !item.isRead && !readIds.contains(item.id) && !notifiedIds.contains(item.id) {
            notifiedIds.insert(item.id)
            newlyDiscovered.append(item)
        }

        if !newlyDiscovered.isEmpty {
            savePersistedNotifiedBulletinIds(notifiedIds)
            if let latest = newlyDiscovered.first {
                if postSystemNotification {
                    taskReminderManager.postBulletinSystemNotification(
                        bulletin: latest,
                        unreadCount: max(1, unreadBulletinCount),
                        delaySeconds: 1.0
                    )
                }
                showBanner("Thông báo mới: \(latest.title)", isError: false)
            }
        }
        return newlyDiscovered
    }

    /// Opens the Bulletin sheet and navigates directly to the specified bulletin detail (if matched).
    public func openBulletinFromNotification(bulletinId: String) {
        guard isAuthenticated, let user = currentUser, !user.isPartner else { return }
        let cleanId = bulletinId.trimmingCharacters(in: .whitespacesAndNewlines)
        selectedBulletinCategory = .all
        if !cleanId.isEmpty {
            selectedBulletinDetailId = cleanId
            isBulletinSheetPresented = true
            if HrpBulletinContract.REMOTE_API_ENABLED {
                Task { [weak self] in
                    guard let self else { return }
                    await self.loadBulletins(category: .all, reset: true, notifyNewItems: false)
                    await self.loadBulletinDetail(bulletinId: cleanId)
                    await self.markBulletinReadAsync(cleanId)
                }
            } else {
                reloadBulletins(notifyNewItems: false)
                if bulletinItems.contains(where: { $0.id == cleanId }) {
                    markBulletinRead(cleanId)
                }
            }
        } else {
            selectedBulletinDetailId = nil
            isBulletinSheetPresented = true
            if HrpBulletinContract.REMOTE_API_ENABLED {
                Task { [weak self] in
                    await self?.loadBulletins(category: .all, reset: true, notifyNewItems: false)
                }
            }
        }
    }

    /// Fires a sample iOS system notification for testing banner + deep-link behavior.
    public func triggerSampleBulletinNotification(bulletin: HrpBulletinItem? = nil) {
        guard let target = bulletin ?? bulletinItems.first else { return }
        taskReminderManager.postBulletinSystemNotification(
            bulletin: target,
            unreadCount: max(1, unreadBulletinCount),
            delaySeconds: 1.5
        )
        showBanner("Đã gửi thông báo: \(target.title)", isError: false)
    }

    public func markBulletinRead(_ bulletinId: String) {
        let cleanId = bulletinId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        applyLocalMarkBulletinRead(cleanId)
        if HrpBulletinContract.REMOTE_API_ENABLED && isAuthenticated {
            Task { [weak self] in
                await self?.postMarkBulletinRead(cleanId)
            }
        }
    }

    public func markBulletinReadAsync(_ bulletinId: String) async {
        let cleanId = bulletinId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        applyLocalMarkBulletinRead(cleanId)
        if HrpBulletinContract.REMOTE_API_ENABLED && isAuthenticated {
            await postMarkBulletinRead(cleanId)
        }
    }

    private func applyLocalMarkBulletinRead(_ cleanId: String) {
        var wasUnread = false
        for idx in bulletinItems.indices where bulletinItems[idx].id == cleanId {
            if !bulletinItems[idx].isRead {
                wasUnread = true
            }
            bulletinItems[idx].isRead = true
        }
        if var detail = selectedBulletinDetail, detail.id == cleanId {
            if !detail.isRead {
                wasUnread = true
            }
            detail.isRead = true
            selectedBulletinDetail = detail
        }

        if !HrpBulletinContract.REMOTE_API_ENABLED {
            var readIds = loadPersistedReadBulletinIds()
            readIds.insert(cleanId)
            savePersistedReadBulletinIds(readIds)
        } else if wasUnread {
            bulletinUnreadTotal = max(0, bulletinUnreadTotal - 1)
        }

        var notifiedIds = loadPersistedNotifiedBulletinIds()
        if notifiedIds.insert(cleanId).inserted {
            savePersistedNotifiedBulletinIds(notifiedIds)
        }
        syncBulletinAppBadge()
    }

    private func postMarkBulletinRead(_ cleanId: String) async {
        guard let token = captureSessionToken() else { return }
        let response = await repository.httpClient.request(
            method: "POST",
            path: HrpBulletinContract.buildMarkReadPath(bulletinId: cleanId),
            queryItems: [],
            jsonBody: [String: Any]()
        )
        guard !Task.isCancelled, isSessionValid(token), response.isSuccess, let root = response.jsonObject else {
            return
        }
        let dataObj = (root["data"] as? [String: Any]) ?? root
        if let serverUnread = dataObj.optNullableInt("unread_count", "unreadCount")
            ?? root.optNullableInt("unread_count", "unreadCount") {
            bulletinUnreadTotal = max(0, serverUnread)
            syncBulletinAppBadge()
        }
    }

    public func markAllBulletinsRead() {
        applyLocalMarkAllBulletinsRead()
        if HrpBulletinContract.REMOTE_API_ENABLED && isAuthenticated {
            Task { [weak self] in
                await self?.postMarkAllBulletinsRead()
            }
        }
    }

    public func markAllBulletinsReadAsync() async {
        applyLocalMarkAllBulletinsRead()
        if HrpBulletinContract.REMOTE_API_ENABLED && isAuthenticated {
            await postMarkAllBulletinsRead()
        }
    }

    private func applyLocalMarkAllBulletinsRead() {
        var readIds = loadPersistedReadBulletinIds()
        var notifiedIds = loadPersistedNotifiedBulletinIds()
        for idx in bulletinItems.indices {
            readIds.insert(bulletinItems[idx].id)
            notifiedIds.insert(bulletinItems[idx].id)
            bulletinItems[idx].isRead = true
        }
        if var detail = selectedBulletinDetail {
            detail.isRead = true
            selectedBulletinDetail = detail
        }
        if !HrpBulletinContract.REMOTE_API_ENABLED {
            savePersistedReadBulletinIds(readIds)
        }
        savePersistedNotifiedBulletinIds(notifiedIds)
        bulletinUnreadTotal = 0
        syncBulletinAppBadge()
    }

    private func postMarkAllBulletinsRead() async {
        guard let token = captureSessionToken() else { return }
        let response = await repository.httpClient.request(
            method: "POST",
            path: HrpBulletinContract.markAllReadPath,
            queryItems: [],
            jsonBody: [String: Any]()
        )
        guard !Task.isCancelled, isSessionValid(token), response.isSuccess else {
            return
        }
        let dataObj = (response.jsonObject?["data"] as? [String: Any]) ?? response.jsonObject
        let serverUnread = dataObj?.optNullableInt("unread_count", "unreadCount") ?? 0
        bulletinUnreadTotal = max(0, serverUnread)
        syncBulletinAppBadge()
    }

    public func resetBulletinReadStateForTesting() {
        UserDefaults.standard.removeObject(forKey: HrpBulletinContract.readBulletinIdsStorageKey)
        UserDefaults.standard.removeObject(forKey: HrpBulletinContract.notifiedBulletinIdsStorageKey)
        selectedBulletinDetailId = nil
        selectedBulletinDetail = nil
        isBulletinSheetPresented = false
        bulletinNextCursor = nil
        bulletinHasMore = false
        isLoadingBulletins = false
        isLoadingMoreBulletins = false
        isLoadingBulletinDetail = false
        bulletinItems = HrpBulletinContract.REMOTE_API_ENABLED ? [] : HrpBulletinItem.defaultMockupItems
        bulletinUnreadTotal = HrpBulletinContract.REMOTE_API_ENABLED ? 0 : bulletinItems.filter { !$0.isRead }.count
        taskReminderManager.syncAppIconBadgeCount(0)
    }

    // MARK: - Local Task Reminders ("Nhắc việc")

    public func applyResolvedCurrentUserFullNameIfNeeded(_ candidateName: String) {
        guard var user = currentUser, !user.isPartner else { return }
        let cleanCandidate = candidateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanCandidate.isEmpty,
              !MiniBiUser.looksLikeLoginHandle(cleanCandidate, username: user.username) else {
            return
        }
        if MiniBiUser.looksLikeLoginHandle(user.fullName, username: user.username) {
            user.fullName = cleanCandidate
            currentUser = user
        }
        updateGreetingBannerIfVisible("Xin chào \(cleanCandidate)")
        repository.saveResolvedFullName(cleanCandidate, forUserId: user.id, username: user.username)
        reloadSavedLoginAccounts()
    }

    public func refreshTaskReminders() {
        taskReminders = taskReminderManager.reconcileExpiredOnceReminders()
    }

    @discardableResult
    public func saveTaskReminder(
        id: String? = nil,
        title: String,
        hour: Int,
        minute: Int,
        repeatMode: TaskReminderRepeatMode,
        soundId: String = TaskReminderSystemSound.defaultSound.id,
        isEnabled: Bool = true
    ) -> TaskReminderItem {
        let item = taskReminderManager.saveReminder(
            id: id,
            title: title,
            hour: hour,
            minute: minute,
            repeatMode: repeatMode,
            soundId: soundId,
            isEnabled: isEnabled
        )
        taskReminders = taskReminderManager.reminders
        return item
    }

    public func setTaskReminderEnabled(id: String, isEnabled: Bool) {
        _ = taskReminderManager.setReminderEnabled(id: id, isEnabled: isEnabled)
        taskReminders = taskReminderManager.reminders
    }

    public func deleteTaskReminder(id: String) {
        taskReminderManager.deleteReminder(id: id)
        taskReminders = taskReminderManager.reminders
    }

    public func playTaskReminderSoundPreview(soundId: String) {
        taskReminderManager.playSoundPreview(soundId: soundId)
    }

    // MARK: - Computed Properties for Work Reports (Overdue Contract)

    /// Actionable obligations (`Cần nộp`): excludes any obligation with `isOverdue == true`.
    public var actionableObligations: [WorkReportObligationItem] {
        workReportObligations.filter { WorkReportsContract.isActionableObligation($0) }
    }

    /// History obligations (`Lịch sử / Đã lưu / Đã nộp`): includes `SUBMITTED`, `APPROVED`, and any obligation with `isOverdue == true`.
    public var historyObligations: [WorkReportObligationItem] {
        workReportObligations.filter { WorkReportsContract.isHistoryObligation($0) }
    }

    /// Whether the currently open obligation editor is locked in read-only mode.
    public var isEditorReadOnly: Bool {
        guard let ob = selectedObligationEditor else { return true }
        return !WorkReportsContract.isEditableObligation(ob)
    }

    // MARK: - Banner & Theme Helpers

    public func showBanner(_ message: String, isError: Bool = false) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.lowercased().contains("(cancelled)"),
              trimmed.uppercased() != "REQUEST_CANCELLED" else {
            return
        }
        bannerTokenGen &+= 1
        let activeToken = bannerTokenGen
        bannerAutoDismissTask?.cancel()
        bannerMessage = trimmed
        bannerIsError = isError
        let durationNs = bannerAutoDismissDurationNanoseconds
        bannerAutoDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: durationNs)
            guard !Task.isCancelled else { return }
            guard let self, self.bannerTokenGen == activeToken else { return }
            self.bannerMessage = nil
            self.bannerAutoDismissTask = nil
        }
    }

    /// Updates an active non-error greeting banner (`"Xin chào ..."`) in-place without resetting its 3s auto-dismiss timer.
    public func updateGreetingBannerIfVisible(_ newGreeting: String) {
        let trimmed = newGreeting.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !bannerIsError,
              let current = bannerMessage,
              current.hasPrefix("Xin chào") else {
            return
        }
        bannerMessage = trimmed
    }

    public func dismissBanner() {
        bannerTokenGen &+= 1
        bannerAutoDismissTask?.cancel()
        bannerAutoDismissTask = nil
        bannerMessage = nil
    }

    public func selectTheme(_ palette: MiniBiThemePalette) {
        selectedTheme = palette
        repository.setSelectedThemeId(palette.id)
    }

    public func selectEnvironmentVariant(_ variant: AppEnvironmentVariant) {
        serverCrmUnreadBadgeCount = nil
        isUnfilteredFullCrmInboxLoaded = false
        lastPushUnregisterTask = pushNotificationManager.prepareAndFireUnregisterBeforeCredentialReset(clearBadge: true)
        taskReminderManager.syncAppIconBadgeCount(0)
        sessionGeneration &+= 1
        cancelAllSessionTasks()
        dashboardSecondaryTask?.cancel()
        dashboardSecondaryTask = nil
        loadedTeamReportSignature = nil
        lastDashboardPerfMeasurement = nil
        let workReportsSvc = self.workReportsService
        Task { await workReportsSvc.clearReportingCaches() }
        resetPartnerFinanceState()
        let currentEnv = AppEnvironmentConfig.current
        let nextEnv = AppEnvironmentConfig.forVariant(
            variant,
            marketingVersion: currentEnv.marketingVersion,
            buildNumber: currentEnv.buildNumber
        )
        environmentConfig = nextEnv
        repository.setSelectedEnvironmentVariant(variant)
        repository.httpClient.setBaseUrl(nextEnv.defaultBaseUrl)
        repository.httpClient.cookieStore.clearAll()
        isWorkerIdentityLegacyFallback = directEntryService.isWorkerIdentityUnavailable
        isHomeSummaryUnavailable = homeService.homeSummaryUnavailableForHost
        isCrmUnavailable = crmService.crmUnavailableForHost
        loginErrorMessage = nil
    }

    // MARK: - Navigation (Preserves `newWorkerDraftRows`)

    public func navigateTo(_ destination: MiniBiNavDestination) {
        if destination == .partnerPortal {
            return
        }
        if isAuthenticated && currentUser?.isPartner == true {
            _ = handlePartnerClosureForbiddenIfNeeded(httpStatus: 403, errorCode: "AUTH_LOGIN_MODE_MISMATCH")
            return
        }
        // Switching destinations NEVER resets `newWorkerDraftRows`
        if destination == .workers && currentDestination == .workers && salaryAdvanceSheetOpen {
            closeSalaryAdvanceSheet()
            return
        }
        if destination == .workers && (!isAuthenticated || (visibleWorkerTabs.isEmpty && !canAccessNewWorkerEntry)) {
            return
        }
        if destination == .newEntry && (!isAuthenticated || !canAccessNewWorkerEntry) {
            return
        }
        if destination == .crm && (!isAuthenticated || !crmAccess.canAccess) {
            return
        }
        if isAuthenticated && destination != .newEntry {
            let allowed = MiniBiNavDestination.resolveMainNavigationDestinations(
                for: currentUser,
                hasCrmAccess: crmAccess.canAccess
            )
            if !allowed.contains(destination) {
                return
            }
        }
        let previousDestination = currentDestination
        if previousDestination == .recruitment && destination != .recruitment {
            cancelInFlightRecruitmentPostRequests()
            closeRecruitmentPostDetail()
        }
        hasExplicitDestinationOverride = true
        currentDestination = destination
        if isAuthenticated && currentUser?.isPartner != true {
            Task { [weak self] in
                await self?.refreshTransferNotifications()
                await self?.refreshCrmNotifications()
            }
        }
        if destination == .attendance {
            activeAttendanceTab = .checkIn
            if isAuthenticated {
                Task {
                    await loadInitialAttendanceScreenDataIfNeeded()
                }
            }
        } else if destination == .dashboard {
            normalizeSelectedDashboardSubTab()
            if isAuthenticated {
                if homeSummary == nil && !homeLoading && !isHomeSummaryUnavailable {
                    Task { await loadHomeSummary() }
                }
                if (isHomeSummaryUnavailable || overviewDisplayMode == .deepReporting)
                    && !isLoadingDashboard
                    && !hasLoadedDashboardInSession {
                    isLoadingDashboard = true
                    Task { await loadDashboardData(includeCccdTabs: false) }
                }
            }
        } else if destination == .crm {
            if isAuthenticated && !isCrmUnavailable {
                Task { [weak self] in
                    guard let self else { return }
                    if !self.crmAccessLoaded {
                        await self.loadCrmAccess()
                    }
                    guard self.crmAccess.canAccess, !self.crmAccess.isPureBodViewer else { return }
                    if self.crmCatalogs == nil {
                        await self.loadCrmCatalogs()
                    }
                    if self.crmAccess.canOperateLeads {
                        if self.crmLeads.isEmpty && !self.crmLeadsLoading {
                            await self.loadCrmLeads(reset: true)
                        }
                        if self.crmPresets.isEmpty {
                            await self.loadCrmPolicyAndPresets()
                        }
                    }
                    if self.crmSelectedSubTab == .manage
                        && (self.crmAccess.canOperateLeads || self.crmAccess.hasDisputeResolverAccess)
                        && self.crmDisputes.isEmpty {
                        await self.loadCrmDisputes(page: 1)
                    }
                }
            }
        } else if destination == .workers {
            if salaryAdvanceSheetOpen {
                closeSalaryAdvanceSheet()
            }
            if isAuthenticated && (currentUser?.canAttemptPmSalaryAdvanceContext == true || canShowSalaryAdvanceEntryButton) {
                Task { await loadSalaryAdvanceContext() }
            }
        } else if destination == .recruitment {
            if isAuthenticated
                && recruitmentPosts.isEmpty
                && !recruitmentPostsLoading
                && !recruitmentPostsAccessDenied
                && !recruitmentPostsFeatureUnavailable {
                Task { await loadRecruitmentPosts(reset: true) }
            }
        } else if destination == .newEntry {
            if isAuthenticated && currentUser?.canLoadDirectEntryCatalog == true && directEntryOptions.catalogProjects.isEmpty {
                Task { await loadDirectEntryAssigneeOptions() }
            }
        } else if destination == .workReports {
            if isAuthenticated && workReportObligations.isEmpty {
                Task { await loadWorkReportsData() }
            }
        }
    }

    public func selectPartnerTab(_ tab: PartnerPortalTab) {
        guard isAuthenticated, currentUser?.isPartner == true else { return }
        guard visiblePartnerTabs.contains(tab) else { return }
        if tab == .account && selectedPartnerTab == .account && selectedPartnerAccountSubSection != nil {
            selectedPartnerAccountSubSection = nil
            return
        }
        if tab != .account {
            selectedPartnerAccountSubSection = nil
        }
        if tab != .recruitment {
            selectedPartnerPublicJobId = nil
            closePublicJobDetail()
            closeQuickApply()
        }
        selectedPartnerTab = tab
    }

    public func openPartnerAccountSubSection(_ subSection: PartnerAccountSubSection) {
        guard isAuthenticated, currentUser?.isPartner == true else { return }
        selectedPartnerTab = .account
        selectedPartnerAccountSubSection = subSection
    }

    public func closePartnerAccountSubSection() {
        selectedPartnerAccountSubSection = nil
    }

    // MARK: - Session Bootstrap, Login & Logout (BREAKING #1: Partner Portal Closed)

    /// Wipes local session and returns to Login when any post-login API returns `403` with `ACCOUNT_NOT_AVAILABLE` or `AUTH_LOGIN_MODE_MISMATCH`.
    @discardableResult
    public func handlePartnerClosureForbiddenIfNeeded(httpStatus: Int?, errorCode: String?) -> Bool {
        let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard httpStatus == 403,
              codeUpper == "ACCOUNT_NOT_AVAILABLE" || codeUpper == "AUTH_LOGIN_MODE_MISMATCH" else {
            return false
        }
        let message = BackendHttpClient.codeMessagesVi[codeUpper]
            ?? BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"]
            ?? "Ứng dụng HRP BI chỉ hỗ trợ tài khoản nhân sự nội bộ HRP."
        clearLocalSessionForPartnerClosure(errorMessage: message)
        Task { [weak self] in
            await self?.repository.logout()
        }
        return true
    }

    private func clearLocalSessionForPartnerClosure(errorMessage: String?) {
        serverCrmUnreadBadgeCount = nil
        isUnfilteredFullCrmInboxLoaded = false
        pushNotificationManager.clearLocalPushState(clearBadge: true)
        sessionGeneration &+= 1
        cancelAllSessionTasks()
        resetPartnerFinanceState()
        repository.httpClient.cookieStore.clearAll()
        partnerFinanceService.httpClient.cookieStore.clearAll()
        notificationService.stopSseStream()
        attendanceOutboxService.stopNetworkAutoFlush()
        isAuthenticated = false
        currentUser = nil
        hasExplicitDestinationOverride = false
        currentDestination = .attendance
        selectedPartnerTab = .recruitment
        selectedPartnerAccountSubSection = nil
        selectedPartnerPublicJobId = nil
        pendingLoginMode = nil
        isHrpChangePasswordSheetPresented = false
        loginPasswordInput = ""
        resetSessionScopedState(clearDraftRows: false)
        reloadSavedLoginAccounts()
        syncBulletinAppBadge()
        loginErrorMessage = errorMessage
            ?? BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"]
            ?? "Ứng dụng HRP BI chỉ hỗ trợ tài khoản nhân sự nội bộ HRP."
    }

    private func rejectPartnerAccountAndClearSession(errorMessage: String? = nil) async {
        clearLocalSessionForPartnerClosure(errorMessage: errorMessage)
        // Best-effort server logout to invalidate partner cookie immediately.
        await repository.logout()
        repository.httpClient.cookieStore.clearAll()
        partnerFinanceService.httpClient.cookieStore.clearAll()
        reloadSavedLoginAccounts()
    }

    public func bootstrapSession() async {
        reloadSavedLoginAccounts()
        guard repository.httpClient.cookieStore.hasSessionCookie() else {
            return
        }
        let expectedGen = sessionGeneration
        isBootstrapping = true
        let meResult = await repository.fetchCurrentUser()
        guard sessionGeneration == expectedGen else {
            return
        }
        isBootstrapping = false

        switch meResult {
        case .success(let user, _):
            if user.isPartner {
                await rejectPartnerAccountAndClearSession()
                return
            }
            onAuthenticatedSessionEstablished(user: user)
        case .failure(_, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            if httpStatus == 401 {
                repository.httpClient.cookieStore.clearAll()
                serverCrmUnreadBadgeCount = nil
                isUnfilteredFullCrmInboxLoaded = false
                await pushNotificationManager.clearLocalPushStateAsync(clearBadge: true)
                taskReminderManager.syncAppIconBadgeCount(0)
            }
        }
    }

    public func performLogin() async {
        let trimmedId = loginIdentifierInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = loginPasswordInput
        guard !trimmedId.isEmpty && !password.isEmpty else {
            loginErrorMessage = "Vui lòng nhập đầy đủ tên đăng nhập và mật khẩu."
            return
        }

        let expectedGen = sessionGeneration
        pendingLoginMode = nil
        isLoggingIn = true
        loginErrorMessage = nil

        let result = await repository.login(identifier: trimmedId, password: password, loginMode: "hrp")
        guard sessionGeneration == expectedGen else {
            isLoggingIn = false
            return
        }
        isLoggingIn = false

        switch result {
        case .success(let user, _):
            // BREAKING #1: Reject any Partner/CTV account immediately with 0 calls to /api/home, /api/hrp-profiles, /api/crm.
            if user.isPartner {
                await rejectPartnerAccountAndClearSession()
                return
            }
            if rememberLoginChecked {
                repository.saveLoginAccount(
                    identifier: trimmedId,
                    password: password,
                    displayName: user.fullName,
                    role: user.roleLabel,
                    accountKind: .hrp
                )
                reloadSavedLoginAccounts()
            }
            loginPasswordInput = ""
            onAuthenticatedSessionEstablished(user: user)
            if isAuthenticated, let displayName = currentUser?.topBarDisplayName, !displayName.isEmpty {
                showBanner("Xin chào \(displayName)")
            }
        case .failure(let message, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 403 && (codeUpper == "ACCOUNT_NOT_AVAILABLE" || codeUpper == "AUTH_LOGIN_MODE_MISMATCH") {
                let mapped = BackendHttpClient.codeMessagesVi[codeUpper]
                    ?? BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"]
                    ?? message
                await rejectPartnerAccountAndClearSession(errorMessage: mapped)
            } else {
                loginErrorMessage = message
            }
        }
    }

    public func quickLoginWithSavedAccount(_ account: SavedLoginAccount) async {
        if account.accountKind == .partner
            || SavedLoginAccount.inferLegacyAccountKind(role: account.role) == .partner {
            removeSavedAccount(account)
            loginErrorMessage = BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"]
                ?? "Ứng dụng HRP BI chỉ hỗ trợ tài khoản nhân sự nội bộ HRP."
            return
        }
        pendingLoginMode = nil
        loginIdentifierInput = account.identifier
        loginPasswordInput = account.password
        rememberLoginChecked = true
        await performLogin()
    }

    public func removeSavedAccount(_ account: SavedLoginAccount) {
        repository.removeSavedLoginAccount(identifier: account.identifier, accountKind: account.accountKind)
        reloadSavedLoginAccounts()
    }

    private func resetSessionScopedState(clearDraftRows: Bool) {
        cancelAllSessionTasks()
        dashboardSecondaryTask?.cancel()
        dashboardSecondaryTask = nil
        loadedTeamReportSignature = nil
        lastDashboardPerfMeasurement = nil
        let workReportsSvc = self.workReportsService
        Task { await workReportsSvc.clearReportingCaches() }
        salaryAdvanceContextLoadedGeneration = nil
        dashboardLoadGeneration &+= 1
        initialAttendanceLoadedGeneration = nil
        hasLoadedAttendanceHistoryInSession = false
        hasLoadedDashboardInSession = false
        isSyncingTimeAnchor = false
        isSyncingAttendance = false
        isSubmittingAttendance = false
        timeAnchorBackoffAttempt = 0
        nextAllowedTimeAnchorSyncElapsedMs = 0
        outboxBackoffAttempt = 0
        nextAllowedOutboxFlushElapsedMs = 0
        ownSubmissionsFetchGeneration &+= 1
        openDirectEditGeneration &+= 1
        openProposeChangeGeneration &+= 1
        selectedWorkerScope = ""
        workerSearchQuery = ""
        workerProjectFilter = ""
        workerStatusFilter = ""
        workerSourceFilter = .all
        workerBorrowedIdOnly = false
        workers = []
        workersTotalCount = 0
        workersPage = 1
        workersTotalPages = 1
        workersHasMore = false
        workersNextCursor = nil
        isLoadingWorkers = false
        isLoadingMoreWorkers = false
        selectedWorkerDetail = nil
        selectedWorkerProfileDetail = nil
        isLoadingWorkerProfileDetail = false
        workerProfileDetailError = nil
        privilegedProfileEditSaving = false
        privilegedProfileEditError = nil
        privilegedProfileEditConflictBanner = nil
        activeWorkerSearchWorkerId = nil
        workerProfileDetailGeneration &+= 1
        privilegedProfileEditIdempotencyByWorker.removeAll()
        isUploadingWorkerContract = false
        ownSubmissions = []
        ownSubmissionsNextCursor = nil
        ownSubmissionsHasMore = false
        isLoadingOwnSubmissions = false
        ownSubmissionsErrorMessage = nil
        directEntryOptions = DirectEntryAssigneeOptions()
        directEntryHistoryBatches = []
        isSubmittingNewWorkers = false
        pendingDuplicateConfirmCandidates = []
        showDuplicateConfirmDialog = false
        directEntryRowErrors.removeAll()
        intakeProfileEditRowId = nil
        intakeProfileEditSaving = false
        intakeProfileEditError = nil
        intakeProfileEditConflictBanner = nil
        directEntryLookupGenerationByRow.removeAll()
        directEntryLastLookedUpCccdByRow.removeAll()
        directEntryCreatePayloadFingerprintByRow.removeAll()
        directEntryPatchPayloadFingerprintByRow.removeAll()
        directEntryAttachPayloadFingerprintByRow.removeAll()
        transferNotifications = []
        unreadTransferNotificationCount = 0
        isLoadingTransferNotifications = false
        activeTransferDeepLinkEntryId = nil
        activeTransferDeepLinkProjectId = nil
        activeTransferNotificationContext = nil
        transferDeepLinkErrorBanner = nil
        isWorkerIdentityLegacyFallback = directEntryService.isWorkerIdentityUnavailable
        directEntryService.clearCatalogCache()
        closeDirectEdit()
        closeProposeChange()
        salaryAdvanceContext = nil
        salaryAdvanceSelectedProjectId = nil
        closeSalaryAdvanceSheet()
        salaryAdvanceRequests = []
        salaryAdvancePmBadgeCount = 0
        salaryAdvanceListQueue = "PM"
        generalOverview = GeneralOverviewData()
        generalOverviewSnapshot = nil
        workforceDeepMetrics = WorkforceDeepMetricsData()
        teamReport = TeamReportData()
        teamScopeOptions = []
        selectedTeamBucketKey = nil
        lastSelectedTeamBucketKey = nil
        selectedTeamReport = nil
        isLoadingTeamReport = false
        isLoadingMoreTeamDrillDown = false
        teamReportErrorMessage = nil
        canViewTeamReport = true
        scopedTeamReportsByKey = [:]
        duplicateCccdReport = DuplicateCccdReportData()
        isLoadingMoreDuplicateCccd = false
        cccdReviewItems = []
        cccdReviewTotal = 0
        cccdReviewPage = 1
        isLoadingMoreCccdReview = false
        selectedCccdReviewItem = nil
        workReportObligations = []
        workReportHistoryFilterByDate = false
        workReportHistorySelectedDate = LeaveContract.todayVietnamIsoDate()
        selectedObligationEditor = nil
        editorFieldValues = [:]
        isSavingWorkReport = false
        workReportReviews = []
        workReportReviewsPage = 1
        workReportReviewsNextCursor = nil
        workReportReviewsHasMore = false
        isLoadingMoreWorkReportReviews = false
        selectedReviewDetail = nil
        workReportTemplates = []
        workReportAnalytics = WorkReportsAnalyticsSnapshot()
        workReportAnalyticsOptions = WorkReportAnalyticsOptions()
        selectedWorkReportAnalyticsTemplateId = ""
        isLoadingWorkReportAnalytics = false
        selectedWorkReportsSubTab = .actionable
        isLoadingDashboard = false
        isLoadingWorkReports = false
        isLoadingCccdReview = false
        selectedAttendanceHistoryDate = LeaveContract.todayVietnamIsoDate()
        attendanceHistoryPage = 1
        attendanceHistoryHasMore = false
        attendanceHistoryTotalCount = 0
        isLoadingMoreAttendanceHistory = false
        isLoadingMoreLeaveInbox = false
        isLoadingMoreMyExplanations = false
        isLoadingMoreExplanationInbox = false
        resetRecruitmentPostsState()
        resetPartnerFinanceState()
        isBulletinSheetPresented = false
        selectedBulletinCategory = .all
        selectedBulletinDetailId = nil
        selectedBulletinDetail = nil
        bulletinItems = HrpBulletinContract.REMOTE_API_ENABLED ? [] : HrpBulletinItem.defaultMockupItems
        bulletinUnreadTotal = 0
        bulletinNextCursor = nil
        bulletinHasMore = false
        isLoadingBulletins = false
        isLoadingMoreBulletins = false
        isLoadingBulletinDetail = false
        selectedPartnerTab = .recruitment
        selectedPartnerAccountSubSection = nil
        selectedPartnerPublicJobId = nil
        isHrpChangePasswordSheetPresented = false
        resetHomeAndCrmSessionState()
        if clearDraftRows {
            if let prevUserId = currentUser?.id, !prevUserId.isEmpty {
                DirectEntryDraftStore.clear(forUserId: prevUserId, defaults: draftStoreDefaults)
            }
            newWorkerDraftRows = [NewWorkerEntryDraft()]
        }
    }

    private func resetHomeAndCrmSessionState() {
        homeSummary = nil
        homeLoading = false
        homeError = nil
        isHomeSummaryUnavailable = homeService.homeSummaryUnavailableForHost
        overviewDisplayMode = .mySpace
        hrpProfile = nil
        hrpProfileLoading = false
        hrpProfileError = nil
        isHrpProfileSheetPresented = false
        hrpProfileStartInEditMode = false
        hrpProfileSaving = false
        hrpProfileSaveError = nil
        hrpProfileSelfEditIdempotencyKey = nil
        hrpProfileSelfEditFingerprint = nil
        homeQuickLaunchSlots = []
        homePinnedQuickLaunchIds = []
        activeSafariWebUrl = nil
        isMoreMenuSheetPresented = false
        isAccountMenuSheetPresented = false

        crmAccess = .denied
        crmAccessLoaded = false
        isCrmUnavailable = crmService.crmUnavailableForHost
        crmCatalogs = nil
        crmSelectedSubTab = .profiles
        crmQuery = CrmLeadsQuery()
        crmLeads = []
        crmLeadsTotal = 0
        crmLeadsHasMore = false
        crmLeadsLoading = false
        crmLeadsError = nil
        crmSelectedLeadDetail = nil
        crmLeadDetailLoading = false
        crmLeadDetailError = nil
        crmPendingDialSession = nil
        crmQuickLogTarget = nil
        crmConvertTarget = nil
        crmHandoffs = nil
        crmHandoffsLoading = false
        crmDisputes = []
        crmDisputesTotal = 0
        crmDisputesLoading = false
        crmDisputesError = nil
        crmPresets = []
        crmPolicy = nil
        crmMutationBusy = false
        crmMutationError = nil
        crmNotifications = []
        unreadCrmNotificationCount = 0
        isCrmHandoffsSheetPresented = false

        stopCrmInboxListPolling()
        stopCrmInboxThreadPolling()
        crmInboxQuery = CrmInboxConversationsQuery(bucket: .myAssigned)
        crmInboxConversations = []
        crmInboxTotal = 0
        crmInboxHasMore = false
        crmInboxBucketCounts = .zero
        crmInboxLoading = false
        crmInboxError = nil
        crmInboxSelectedConversationId = nil
        crmInboxActiveThread = nil
        crmInboxThreadLoading = false
        crmInboxThreadError = nil
        crmInboxSendingMessage = false
        crmInboxThreadMutating = false
        crmInboxThreadMutationError = nil
        crmInboxLastSendErrorCode = nil
        crmInboxProtectedOwnerBanner = nil
        crmInboxQuickReplies = []
        crmInboxQuickRepliesLoaded = false
        crmInboxQuickRepliesLoading = false
        crmLeadEmbeddedThread = nil
        crmLeadEmbeddedThreadCycleId = nil
        crmLeadEmbeddedThreadLoading = false
        crmLeadEmbeddedThreadError = nil
        crmInboxThreadFetchGeneration &+= 1
        crmInboxIdempotencyByIntent.removeAll()
        crmInboxLastSyncedReadThroughByScopeConv.removeAll()
        crmInboxInFlightReadSyncKeys.removeAll()
        serverCrmUnreadBadgeCount = nil
        isUnfilteredFullCrmInboxLoaded = false
        crmInboxLocalReadStore.clearMemoryState()
        crmInboxReadRevision &+= 1

        activeTemporaryLoanDecisionContext = nil
        temporaryLoanDecisionSubmitting = false
        temporaryLoanDecisionError = nil

        crmIdempotencyKeysByIntent.removeAll()
        temporaryLoanDecisionIdempotencyByIntent.removeAll()
        workerChangeRequestIdempotencyByIntent.removeAll()

        isMyAssetsSheetPresented = false
        myAssetsSelectedTab = "HOLDINGS"
        myAssetsHoldingsData = nil
        myAssetsLoading = false
        myAssetsError = nil
        myAssetsAcknowledgingHoldingIds.removeAll()
        myAssetsHighlightedHoldingId = nil
        myAssetsHighlightedAssetId = nil
        myAssetsNotifications = []
        myAssetsNotificationsUnreadCount = 0
        myAssetsNotificationsLoading = false
    }

    public func onAuthenticatedSessionEstablished(user: MiniBiUser) {
        // BREAKING #1: Fail-closed Partner/CTV rejection — 0 calls to /api/home/**, /api/hrp-profiles/**, /api/crm/**.
        if user.isPartner {
            clearLocalSessionForPartnerClosure(
                errorMessage: BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"]
            )
            Task { [weak self] in
                await self?.repository.logout()
            }
            return
        }

        let previousUserId = currentUser?.id
        sessionGeneration &+= 1
        if previousUserId != user.id {
            resetSessionScopedState(clearDraftRows: previousUserId != nil)
        } else {
            cancelAllSessionTasks()
            dashboardSecondaryTask?.cancel()
            dashboardSecondaryTask = nil
            loadedTeamReportSignature = nil
            lastDashboardPerfMeasurement = nil
            let workReportsSvc = self.workReportsService
            Task { await workReportsSvc.clearReportingCaches() }
            salaryAdvanceContextLoadedGeneration = nil
            initialAttendanceLoadedGeneration = nil
            hasLoadedAttendanceHistoryInSession = false
            isSyncingTimeAnchor = false
            isSyncingAttendance = false
            isSubmittingAttendance = false
            timeAnchorBackoffAttempt = 0
            nextAllowedTimeAnchorSyncElapsedMs = 0
            outboxBackoffAttempt = 0
            nextAllowedOutboxFlushElapsedMs = 0
            ownSubmissionsFetchGeneration &+= 1
            openDirectEditGeneration &+= 1
            openProposeChangeGeneration &+= 1
            workers = []
            workersTotalCount = 0
            workersHasMore = false
            workersNextCursor = nil
            ownSubmissions = []
            ownSubmissionsNextCursor = nil
            ownSubmissionsHasMore = false
            directEntryOptions = DirectEntryAssigneeOptions()
            directEntryService.clearCatalogCache()
            salaryAdvanceContext = nil
            salaryAdvanceSelectedProjectId = nil
            resetRecruitmentPostsState()
            resetPartnerFinanceState()
            resetHomeAndCrmSessionState()
        }
        var resolvedUser = user
        if MiniBiUser.looksLikeLoginHandle(resolvedUser.fullName, username: resolvedUser.username),
           let cachedName = repository.getCachedResolvedFullName(forUserId: resolvedUser.id, username: resolvedUser.username) {
            resolvedUser.fullName = cachedName
        } else if !MiniBiUser.looksLikeLoginHandle(resolvedUser.fullName, username: resolvedUser.username) {
            repository.saveResolvedFullName(resolvedUser.fullName, forUserId: resolvedUser.id, username: resolvedUser.username)
        }
        currentUser = resolvedUser
        reloadSavedLoginAccounts()
        selectedWorkerScope = Self.resolveVisibleWorkerTabs(for: user).first?.key ?? ""
        isAuthenticated = true
        closePublicJobDetail()
        closeQuickApply()

        let allowedDestinations = MiniBiNavDestination.resolveMainNavigationDestinations(
            for: user,
            hasCrmAccess: crmAccess.canAccess
        )
        if hasExplicitDestinationOverride
            && (allowedDestinations.contains(currentDestination)
                || (currentDestination == .newEntry && user.canAccessNewWorkerEntry)) {
            // Preserve deep-link / notification destination selected prior to session establishment
        } else {
            hasExplicitDestinationOverride = false
            currentDestination = MiniBiNavDestination.resolveDefaultLandingDestination(allowed: allowedDestinations)
        }
        pendingLoginMode = nil

        // Ensure at least 1 draft row is ready for "Cấp mới" and restore local draft rows if current row is pristine
        if newWorkerDraftRows.isEmpty {
            newWorkerDraftRows = [NewWorkerEntryDraft()]
        }
        if newWorkerDraftRows.count == 1 && !hasMeaningfulDraftContent(newWorkerDraftRows[0]) {
            var restored = DirectEntryDraftStore.load(forUserId: user.id, defaults: draftStoreDefaults)
            if !DirectEntryService.temporaryLoanIntakeEnabled {
                for idx in restored.indices {
                    Self.sanitizeDraftAssignmentIfDisabled(&restored[idx])
                }
            }
            if !restored.isEmpty {
                newWorkerDraftRows = restored
            }
        }

        attendanceOutboxItems = attendanceOutboxService.listItemsForUser(userKey: user.username)
        attendanceOutboxService.startNetworkAutoFlush(
            userKeyProvider: { [weak self] in
                self?.currentUser?.username
            },
            customFlushHandler: { [weak self] in
                guard let self else { return }
                _ = await self.flushAttendanceOutboxOnly(isManual: false)
            }
        )

        isWorkerIdentityLegacyFallback = directEntryService.isWorkerIdentityUnavailable
        isHomeSummaryUnavailable = homeService.homeSummaryUnavailableForHost
        isCrmUnavailable = crmService.crmUnavailableForHost
        syncPushNotificationRegistration(requestPermission: false)
        syncPushActiveConversationContext()
        consumePendingAssetPushDeepLinkIfNeeded()

        // Load CRM access, Home summary, and unified notifications alongside initial destination bootstrap.
        let token = captureSessionToken()
        let initialDest = currentDestination
        Task { [weak self] in
            guard let self, self.isSessionValid(token) else { return }
            await self.loadCrmAccess()
            guard self.isSessionValid(token) else { return }
            await self.loadHomeSummary()
            guard self.isSessionValid(token) else { return }
            await self.refreshNotifications()
            guard self.isSessionValid(token) else { return }
            await self.refreshTransferNotifications()
            guard self.isSessionValid(token) else { return }
            await self.refreshCrmNotifications()
            guard self.isSessionValid(token) else { return }
            await self.refreshAssetNotifications()
            guard self.isSessionValid(token) else { return }
            if HrpBulletinContract.REMOTE_API_ENABLED {
                await self.loadBulletins(category: .all, reset: true, notifyNewItems: true)
                guard self.isSessionValid(token) else { return }
            }
            switch initialDest {
            case .attendance:
                await self.loadInitialAttendanceScreenDataIfNeeded()
            case .dashboard:
                if self.isHomeSummaryUnavailable || self.overviewDisplayMode == .deepReporting {
                    await self.loadDashboardData(includeCccdTabs: false)
                }
            case .crm:
                if self.crmAccess.canAccess && !self.crmAccess.isPureBodViewer {
                    await self.loadCrmCatalogs()
                    if self.crmAccess.canOperateLeads {
                        await self.loadCrmLeads(reset: true)
                        await self.loadCrmPolicyAndPresets()
                    }
                }
            case .workReports:
                if self.workReportObligations.isEmpty {
                    await self.loadWorkReportsData()
                }
            case .workers:
                if self.currentUser?.canAttemptPmSalaryAdvanceContext == true {
                    await self.loadSalaryAdvanceContext()
                }
            case .recruitment:
                if self.recruitmentPosts.isEmpty && !self.recruitmentPostsLoading {
                    await self.loadRecruitmentPosts(reset: true)
                }
            case .newEntry:
                if self.currentUser?.canLoadDirectEntryCatalog == true && self.directEntryOptions.catalogProjects.isEmpty {
                    await self.loadDirectEntryAssigneeOptions()
                }
            case .partnerPortal:
                break
            }
        }
    }

    public func performLogout() async {
        let outgoingUserId = currentUser?.id
        sessionGeneration &+= 1
        cancelAllSessionTasks()
        serverCrmUnreadBadgeCount = nil
        isUnfilteredFullCrmInboxLoaded = false
        // Best-effort DELETE /api/push/devices BEFORE logout invalidates & clears Keychain cookies.
        await pushNotificationManager.unregisterCurrentDevice(clearBadge: true)
        resetPartnerFinanceState()
        notificationService.stopSseStream()
        attendanceOutboxService.stopNetworkAutoFlush()
        if let outgoingUserId, !outgoingUserId.isEmpty {
            DirectEntryDraftStore.clear(forUserId: outgoingUserId, defaults: draftStoreDefaults)
        }
        isAuthenticated = false
        currentUser = nil
        hasExplicitDestinationOverride = false
        currentDestination = .attendance
        selectedPartnerTab = .recruitment
        selectedPartnerAccountSubSection = nil
        selectedPartnerPublicJobId = nil
        isHrpChangePasswordSheetPresented = false
        closePublicJobDetail()
        closeQuickApply()
        quickApplyApplicantName = ""
        quickApplyApplicantPhone = ""
        publicJobsError = nil
        resetSessionScopedState(clearDraftRows: true)
        await workReportsService.clearReportingCaches()
        syncBulletinAppBadge()
        await repository.logout()
        timeAnchorManager.clearAnchor()
        attendanceTimeEvaluation = timeAnchorManager.evaluateAnchor()

        selectedObligationEditor = nil
        editorFieldValues = [:]
        notifications = []
        unreadNotificationCount = 0
        transferNotifications = []
        unreadTransferNotificationCount = 0
        isLoadingTransferNotifications = false
        activeTransferDeepLinkEntryId = nil
        activeTransferDeepLinkProjectId = nil
        activeTransferNotificationContext = nil
        transferDeepLinkErrorBanner = nil
        announcedNotificationIds = []
        activeAttendanceTab = .checkIn
        leaveYear = LeaveContract.currentVietnamLeaveYear()
        myLeaveSummary = nil
        isLoadingMyLeave = false
        myLeaveError = nil
        myLeaveErrorCode = nil
        leaveDraftDays = []
        leaveDraftReason = ""
        isMutatingLeave = false
        leaveMutationError = nil
        leaveInboxStatusFilter = "PENDING"
        leaveInboxPage = 1
        leaveApprovalInbox = nil
        isLoadingLeaveInbox = false
        leaveInboxError = nil
        explanationSelectedDate = AttendanceExplanationContract.todayVietnamIsoDate()
        myExplanationsOverview = nil
        isLoadingMyExplanations = false
        myExplanationsError = nil
        myExplanationsErrorCode = nil
        isMutatingExplanation = false
        explanationMutationError = nil
        explanationInboxStatusFilter = "PENDING"
        explanationInboxPage = 1
        explanationApprovalInbox = nil
        isLoadingExplanationInbox = false
        explanationInboxError = nil
        explanationInboxErrorCode = nil
        reloadSavedLoginAccounts()
        pendingLoginMode = nil
        loginIdentifierInput = savedAccounts.first?.identifier ?? ""
    }

    // MARK: - Notifications & Deep-Linking

    public func handleAppForegrounded() async {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        if let pendingDial = crmPendingDialSession {
            crmPendingDialSession = nil
            let matchedLead: CrmCareCycleItem = {
                if let existing = crmLeads.first(where: { $0.careCycleId == pendingDial.careCycleId }) {
                    return existing
                }
                if let detail = crmSelectedLeadDetail, detail.cycle.careCycleId == pendingDial.careCycleId {
                    return CrmCareCycleItem(
                        careCycleId: detail.cycle.careCycleId,
                        contactId: detail.cycle.contactId,
                        fullName: detail.contact.fullName.isEmpty ? pendingDial.leadName : detail.contact.fullName,
                        primaryPhone: detail.primaryPhone ?? pendingDial.phoneNumber,
                        phoneMasked: detail.cycle.phoneMasked,
                        doNotContact: detail.contact.doNotContact,
                        workerId: detail.linkedWorkerProfile?.workerId ?? detail.contact.workerId,
                        workerCode: detail.linkedWorkerProfile?.workerCode ?? detail.contact.workerCode,
                        queueState: detail.cycle.queueState,
                        stage: detail.cycle.stage,
                        targetProjectId: detail.cycle.targetProjectId,
                        targetProjectName: detail.cycle.targetProjectName,
                        linkedWorkerProfile: detail.linkedWorkerProfile,
                        intakeStatus: detail.intakeStatus,
                        isAdsLocked: detail.cycle.isAdsLocked,
                        tags: detail.cycle.tags,
                        version: detail.cycle.version,
                        createdAt: detail.cycle.createdAt,
                        sourceChannelAccountId: detail.cycle.sourceChannelAccountId,
                        sourceChannelName: detail.cycle.sourceChannelName,
                        sourceExternalAccountId: detail.cycle.sourceExternalAccountId,
                        sourceBranchId: detail.cycle.sourceBranchId,
                        sourceBranchCode: detail.cycle.sourceBranchCode,
                        sourceBranchName: detail.cycle.sourceBranchName,
                        unconfiguredFacebookPage: detail.cycle.unconfiguredFacebookPage,
                        latestEntryType: detail.cycle.latestEntryType,
                        latestAdId: detail.cycle.latestAdId,
                        latestAdName: detail.cycle.latestAdName,
                        latestFbCampaignName: detail.cycle.latestFbCampaignName
                    )
                }
                return CrmCareCycleItem(
                    careCycleId: pendingDial.careCycleId,
                    contactId: "",
                    fullName: pendingDial.leadName,
                    primaryPhone: pendingDial.phoneNumber
                )
            }()
            crmQuickLogTarget = matchedLead
        }
        await refreshTransferNotifications()
        await refreshCrmNotifications()
        await refreshAssetNotifications()
        if crmAccessLoaded {
            syncPushNotificationRegistration(requestPermission: false)
        }
    }

    public func refreshTransferNotifications(includeResolved: Bool = false, limit: Int = 30) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else {
            transferNotifications = []
            unreadTransferNotificationCount = 0
            isLoadingTransferNotifications = false
            return
        }
        if directEntryService.isWorkerIdentityUnavailable {
            isWorkerIdentityLegacyFallback = true
            transferNotifications = []
            unreadTransferNotificationCount = 0
            isLoadingTransferNotifications = false
            return
        }

        await runDeduplicatedSessionTask(key: "transfer_notifications:\(includeResolved):\(limit)") { [weak self] innerToken in
            guard let self, self.isSessionValid(innerToken) else { return }
            self.isLoadingTransferNotifications = true
            defer {
                if self.isSessionValid(innerToken) {
                    self.isLoadingTransferNotifications = false
                }
            }
            let res = await self.directEntryService.fetchTransferNotifications(
                includeResolved: includeResolved,
                limit: limit
            )
            guard !Task.isCancelled, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            switch res {
            case .success(let payload, _):
                self.isWorkerIdentityLegacyFallback = false
                self.transferNotifications = payload.items
                self.unreadTransferNotificationCount = max(0, payload.unreadCount)
            case .failure(_, let httpStatus, let errorCode, _):
                if self.directEntryService.isWorkerIdentityUnavailable
                    || (httpStatus == 404 && (errorCode == nil || errorCode == "NOT_FOUND")) {
                    self.isWorkerIdentityLegacyFallback = true
                    self.transferNotifications = []
                    self.unreadTransferNotificationCount = 0
                }
            }
        }
    }

    public func markTransferNotificationRead(notificationId: String) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else { return }
        let cleanId = notificationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        let res = await directEntryService.markTransferNotificationRead(notificationId: cleanId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success = res {
            let nowIso = ISO8601DateFormatter().string(from: Date())
            transferNotifications = transferNotifications.map { item in
                guard item.notificationId == cleanId, !item.isRead else { return item }
                return WorkerTransferNotificationItem(
                    notificationId: item.notificationId,
                    eventKey: item.eventKey,
                    workerId: item.workerId,
                    workerDisplayName: item.workerDisplayName,
                    sourceEntryId: item.sourceEntryId,
                    sourceProjectId: item.sourceProjectId,
                    sourceProjectName: item.sourceProjectName,
                    targetEntryId: item.targetEntryId,
                    targetProjectId: item.targetProjectId,
                    actionSummary: item.actionSummary,
                    deepLinkPath: item.deepLinkPath,
                    channelState: item.channelState,
                    readAt: nowIso,
                    resolvedAt: item.resolvedAt,
                    resolutionReason: item.resolutionReason,
                    createdAt: item.createdAt,
                    notificationKind: item.notificationKind,
                    targetProjectName: item.targetProjectName,
                    targetFirstWorkDate: item.targetFirstWorkDate
                )
            }
            unreadTransferNotificationCount = transferNotifications.filter { !$0.isRead }.count
        }
    }

    public func markAllTransferNotificationsRead() async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else { return }
        if !directEntryService.isWorkerIdentityUnavailable {
            let res = await directEntryService.markAllTransferNotificationsRead()
            guard !Task.isCancelled, isSessionValid(token) else { return }
            if case .success = res {
                let nowIso = ISO8601DateFormatter().string(from: Date())
                transferNotifications = transferNotifications.map { item in
                    guard !item.isRead else { return item }
                    return WorkerTransferNotificationItem(
                        notificationId: item.notificationId,
                        eventKey: item.eventKey,
                        workerId: item.workerId,
                        workerDisplayName: item.workerDisplayName,
                        sourceEntryId: item.sourceEntryId,
                        sourceProjectId: item.sourceProjectId,
                        sourceProjectName: item.sourceProjectName,
                        targetEntryId: item.targetEntryId,
                        targetProjectId: item.targetProjectId,
                        actionSummary: item.actionSummary,
                        deepLinkPath: item.deepLinkPath,
                        channelState: item.channelState,
                        readAt: nowIso,
                        resolvedAt: item.resolvedAt,
                        resolutionReason: item.resolutionReason,
                        createdAt: item.createdAt,
                        notificationKind: item.notificationKind,
                        targetProjectName: item.targetProjectName,
                        targetFirstWorkDate: item.targetFirstWorkDate
                    )
                }
                unreadTransferNotificationCount = 0
            }
        }
    }

    public func handleTransferNotificationTap(_ item: WorkerTransferNotificationItem) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else { return }
        if !item.isRead {
            await markTransferNotificationRead(notificationId: item.notificationId)
            guard !Task.isCancelled, isSessionValid(token) else { return }
        }
        isNotificationSheetPresented = false
        transferDeepLinkErrorBanner = nil

        // CRITICAL TEMPORARY LOAN GUARD: NEVER route TEMPORARY_LOAN notifications into WorkerDetail/Offboarding!
        if item.isTemporaryLoanNotification {
            let cleanTargetId = item.targetEntryId.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTargetId = cleanTargetId.isEmpty
                ? item.sourceEntryId.trimmingCharacters(in: .whitespacesAndNewlines)
                : cleanTargetId
            guard !resolvedTargetId.isEmpty else {
                showBanner("Không tìm thấy mã hồ sơ mượn tạm cần xác nhận.", isError: true)
                return
            }
            temporaryLoanDecisionError = nil
            activeTemporaryLoanDecisionContext = TemporaryLoanDecisionContext(
                targetEntryId: resolvedTargetId,
                workerName: item.workerDisplayName.isEmpty ? "Người lao động" : item.workerDisplayName,
                homeProjectName: item.sourceProjectName.isEmpty ? nil : item.sourceProjectName,
                targetProjectName: nil,
                notificationId: item.notificationId.isEmpty ? nil : item.notificationId
            )
            return
        }

        let allowedKeys = visibleWorkerTabs.map(\.key)
        guard !allowedKeys.isEmpty else {
            let deniedMsg = "Bạn không có quyền truy cập danh mục nhân sự cho dự án nguồn này."
            transferDeepLinkErrorBanner = deniedMsg
            showBanner(deniedMsg, isError: true)
            return
        }

        let targetScope = allowedKeys.contains("managed") ? "managed" : allowedKeys[0]
        hasExplicitDestinationOverride = true
        currentDestination = .workers
        selectedWorkerScope = targetScope
        workerSearchQuery = ""
        workerProjectFilter = ""
        workerStatusFilter = ""
        workerSourceFilter = .all
        workerBorrowedIdOnly = false
        activeWorkerSearchWorkerId = nil
        activeTransferDeepLinkEntryId = item.sourceEntryId
        activeTransferDeepLinkProjectId = item.sourceProjectId
        activeTransferNotificationContext = transferNotifications.first(where: {
            !$0.notificationId.isEmpty && $0.notificationId == item.notificationId
        }) ?? item

        isLoadingWorkers = true
        let workersRes = await repository.fetchWorkers(
            scope: targetScope,
            search: "",
            project: "",
            status: "",
            providerType: "",
            cursor: nil,
            pageSize: Self.leaveInboxPageSize,
            projectId: item.sourceProjectId.isEmpty ? nil : item.sourceProjectId,
            entryId: item.sourceEntryId.isEmpty ? nil : item.sourceEntryId
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        isLoadingWorkers = false

        if case .failure(let message, let httpStatus, _, _) = workersRes {
            if httpStatus == 403 {
                selectedWorkerDetail = nil
                activeTransferDeepLinkEntryId = nil
                activeTransferDeepLinkProjectId = nil
                let deniedMsg = message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Bạn không có quyền xem hoặc thao tác trên hồ sơ thuộc dự án nguồn này."
                    : message
                transferDeepLinkErrorBanner = deniedMsg
                showBanner(deniedMsg, isError: true)
                return
            }
            if !workersRes.isCancelledRequest {
                showBanner(message, isError: true)
            }
        } else if case .success(let data, _) = workersRes {
            workers = data.items
            workersTotalCount = data.total
            workersNextCursor = nil
            workersHasMore = false
            workersPage = 1
            workersTotalPages = 1
        }

        let sourceEntryId = item.sourceEntryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sourceEntryId.isEmpty else { return }

        let detailRes = await repository.fetchWorkerDetail(maNld: sourceEntryId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        switch detailRes {
        case .success(let detail, _):
            selectedWorkerDetail = detail
        case .failure(let message, let httpStatus, _, _):
            if httpStatus == 403 {
                selectedWorkerDetail = nil
                activeTransferDeepLinkEntryId = nil
                activeTransferDeepLinkProjectId = nil
                let deniedMsg = message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Bạn không có quyền xem hoặc thao tác trên hồ sơ thuộc dự án nguồn này."
                    : message
                transferDeepLinkErrorBanner = deniedMsg
                showBanner(deniedMsg, isError: true)
            } else if let matched = workers.first(where: {
                $0.entryId == sourceEntryId || $0.maNld == sourceEntryId
            }) {
                selectedWorkerDetail = matched
            } else if !detailRes.isCancelledRequest {
                showBanner(message, isError: true)
            }
        }
    }

    public func clearTransferDeepLinkFilter() async {
        activeTransferDeepLinkEntryId = nil
        activeTransferDeepLinkProjectId = nil
        activeTransferNotificationContext = nil
        transferDeepLinkErrorBanner = nil
        await loadWorkers(resetPage: true, force: true)
    }

    /// Resolves smart off-date guidance by combining episode fields (`suggested_off_date`, `subsequent_episode_*`) with any matched transfer notification (`target_first_work_date`, `target_project_name` / catalog lookup).
    public func resolveSmartOffDateGuidance(
        for detail: WorkerEntryDetail?,
        fallbackWorker: WorkerItem? = nil,
        todayVN: String = LeaveContract.todayVietnamIsoDate()
    ) -> WorkerSmartOffDateGuidance {
        func nonEmpty(_ val: String?) -> String? {
            let t = (val ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        let candidateEntryIds: [String] = ([
            nonEmpty(detail?.entryId),
            nonEmpty(fallbackWorker?.entryId),
            nonEmpty(fallbackWorker?.maNld)
        ] as [String?]).compactMap { $0 }

        let matchedTransferNotification: WorkerTransferNotificationItem? = {
            if let active = activeTransferNotificationContext,
               !active.isTemporaryLoanNotification,
               let srcId = nonEmpty(active.sourceEntryId),
               candidateEntryIds.contains(where: { $0.caseInsensitiveCompare(srcId) == .orderedSame }) {
                return active
            }
            return transferNotifications.first { item in
                guard !item.isTemporaryLoanNotification,
                      let srcId = nonEmpty(item.sourceEntryId) else {
                    return false
                }
                return candidateEntryIds.contains { $0.caseInsensitiveCompare(srcId) == .orderedSame }
            }
        }()

        let resolvedTargetProjectName: String? = {
            if let explicit = nonEmpty(matchedTransferNotification?.targetProjectName) {
                return explicit
            }
            if let targetPid = nonEmpty(matchedTransferNotification?.targetProjectId) {
                return directEntryOptions.catalogProjects.first {
                    $0.projectId.caseInsensitiveCompare(targetPid) == .orderedSame
                }?.displayName
            }
            return nil
        }()

        return DirectEntryContract.resolveSmartOffDateGuidance(
            firstWorkDate: nonEmpty(detail?.firstWorkDate) ?? nonEmpty(fallbackWorker?.ngayVaoLam),
            suggestedOffDate: nonEmpty(detail?.suggestedOffDate) ?? nonEmpty(fallbackWorker?.suggestedOffDate),
            subsequentEpisodeFirstWorkDate: nonEmpty(detail?.subsequentEpisodeFirstWorkDate) ?? nonEmpty(fallbackWorker?.subsequentEpisodeFirstWorkDate),
            subsequentEpisodeProjectName: nonEmpty(detail?.subsequentEpisodeProjectName) ?? nonEmpty(fallbackWorker?.subsequentEpisodeProjectName),
            targetFirstWorkDate: nonEmpty(matchedTransferNotification?.targetFirstWorkDate),
            targetProjectName: resolvedTargetProjectName,
            todayVN: todayVN
        )
    }

    public func refreshNotifications() async {
        guard isAuthenticated, let user = currentUser, !user.isPartner else {
            notifications = []
            unreadNotificationCount = 0
            return
        }
        let res = await notificationService.fetchNotifications()
        if case .success(let data, _) = res {
            notifications = data.items
            unreadNotificationCount = data.unreadCount
            for item in data.items {
                announcedNotificationIds.insert(item.id)
            }
        }
    }

    public func markAllNotificationsRead() async {
        guard isAuthenticated, let user = currentUser, !user.isPartner else { return }
        _ = await notificationService.markAllAsRead()
        for i in notifications.indices {
            notifications[i].isRead = true
        }
        unreadNotificationCount = 0
    }

    public func handleNotificationTap(_ item: AppNotificationItem) async {
        guard isAuthenticated, let user = currentUser, !user.isPartner else { return }
        if !item.isRead {
            _ = await notificationService.markAsRead(notificationId: item.id)
            if let idx = notifications.firstIndex(where: { $0.id == item.id }) {
                notifications[idx].isRead = true
            }
            unreadNotificationCount = notifications.filter { !$0.isRead }.count
        }
        isNotificationSheetPresented = false

        let typeUpper = item.type.uppercased()
        let routeLower = (item.targetRoute ?? "").lowercased()

        if typeUpper.contains("WORK_REPORT") || routeLower.contains("work-report") {
            hasExplicitDestinationOverride = true
            currentDestination = .workReports
            await loadWorkReportsData()
            if let entityIdStr = item.targetEntityId, let obId = Int64(entityIdStr) {
                if let matched = workReportObligations.first(where: { $0.id == obId || $0.submissionId == obId }) {
                    await openObligationEditor(matched)
                }
            }
        } else if typeUpper.contains("CCCD") || routeLower.contains("cccd") {
            hasExplicitDestinationOverride = true
            currentDestination = .dashboard
            selectedDashboardSubTab = .overview
            await loadDashboardData(includeCccdTabs: false)
        } else if typeUpper.contains("LEAVE") || routeLower.contains("leave") {
            hasExplicitDestinationOverride = true
            currentDestination = .attendance
            await refreshMyLeaveSummary(year: leaveYear)
            if (typeUpper.contains("APPROV") || routeLower.contains("approv")),
               let auth = myLeaveSummary?.authority,
               auth.canApproveRequests && !auth.isSharedNonEmployee {
                selectAttendanceTab(.leaveApproval)
            } else if resolveVisibleAttendanceTabs().contains(.leaveRequest) {
                selectAttendanceTab(.leaveRequest)
            }
        } else if typeUpper.contains("ATTENDANCE") || routeLower.contains("attendance") {
            hasExplicitDestinationOverride = true
            currentDestination = .attendance
            activeAttendanceTab = .checkIn
        } else if typeUpper.contains("WORKER") || routeLower.contains("worker") {
            guard !visibleWorkerTabs.isEmpty else { return }
            hasExplicitDestinationOverride = true
            currentDestination = .workers
            await loadWorkers(resetPage: true)
            if let maNld = item.targetEntityId, !maNld.isEmpty {
                let detailRes = await repository.fetchWorkerDetail(maNld: maNld)
                if case .success(let detail, _) = detailRes {
                    selectedWorkerDetail = detail
                }
            }
        } else if typeUpper.contains("DIRECT_ENTRY") || routeLower.contains("direct-entry") {
            guard canAccessNewWorkerEntry else { return }
            hasExplicitDestinationOverride = true
            currentDestination = .newEntry
            await loadDirectEntryBatchHistory()
        } else if typeUpper.contains("BULLETIN") || routeLower.contains("bulletin") {
            openBulletinFromNotification(bulletinId: item.targetEntityId ?? "")
        }
    }

    // MARK: - Dashboard & CCCD Review Actions

    private var dashboardReloadTask: Task<Void, Never>?
    private var dashboardSecondaryTask: Task<Void, Never>?
    private var loadedTeamReportSignature: String? = nil

    public func awaitDashboardSecondaryTasksForTesting() async {
        await dashboardSecondaryTask?.value
    }

    public func selectDashboardSubTab(_ tab: DashboardSubTab) {
        selectedDashboardSubTab = tab
        if tab == .teamReport {
            Task { @MainActor [weak self] in
                await self?.ensureSelectedTeamReportLoaded()
            }
        }
    }

    public func ensureSelectedTeamReportLoaded() async {
        guard isAuthenticated,
              canViewTeamReport,
              currentUser?.hasScopeKind("all") == true,
              let bucketKey = selectedTeamBucketKey?.trimmingCharacters(in: .whitespacesAndNewlines),
              !bucketKey.isEmpty,
              !isLoadingTeamReport,
              let token = captureSessionToken() else {
            return
        }
        let sig = "\(bucketKey.lowercased())|\(filterStartDate)|\(filterEndDate)"
        if loadedTeamReportSignature == sig && selectedTeamReport != nil {
            return
        }
        await performLoadTeamReport(
            bucketKey: bucketKey,
            startDate: filterStartDate,
            endDate: filterEndDate,
            token: token,
            loadGen: dashboardLoadGeneration
        )
    }

    public func normalizeSelectedDashboardSubTab() {
        if !DashboardSubTab.primaryTabs.contains(selectedDashboardSubTab) {
            selectedDashboardSubTab = .overview
        }
    }

    public func resetDashboardDisplayForFilterChange() {
        dashboardLoadGeneration &+= 1
        dashboardSecondaryTask?.cancel()
        dashboardSecondaryTask = nil
        loadedTeamReportSignature = nil
        hasLoadedDashboardInSession = false
        if let currentSelected = selectedTeamBucketKey, !currentSelected.isEmpty {
            lastSelectedTeamBucketKey = currentSelected
        }
        generalOverviewSnapshot = nil
        selectedTeamReport = nil
        teamScopeOptions = []
        teamReportErrorMessage = nil
        isLoadingTeamReport = false
        isLoadingMoreTeamDrillDown = false
        scopedTeamReportsByKey = [:]
        generalOverview = GeneralOverviewData()
        teamReport = TeamReportData()
        dashboardErrorMessage = ""
        isLoadingDashboard = captureSessionToken() != nil
    }

    private static func selectDefaultTeamBucketKey(
        from options: [BiBucketItem],
        preferredKey: String?
    ) -> String? {
        guard !options.isEmpty else { return nil }
        if let pref = preferredKey?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pref.isEmpty,
           let matched = options.first(where: { $0.key.caseInsensitiveCompare(pref) == .orderedSame }) {
            return matched.key
        }
        if let firstValid = options.first(where: {
            let k = $0.key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !k.isEmpty && k != "unknown" && k != "__system_vendor__" && k != "team:__system_vendor__"
        }) {
            return firstValid.key
        }
        return options.first?.key
    }

    private var canCurrentUserManageTeamCatalog: Bool {
        let perms = Set((currentUser?.permissions ?? []).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        return perms.contains("entry_admin")
            || perms.contains("team_master_manage")
            || perms.contains("catalog_master_manage")
    }

    public func setDashboardScope(_ scope: String, reload: Bool = true) {
        let trimmed = scope.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalized = trimmed.isEmpty ? "all" : trimmed
        dashboardScope = normalized
        if reload {
            resetDashboardDisplayForFilterChange()
            dashboardReloadTask?.cancel()
            cancelInFlightTasksWithPrefix("dashboard:")
            dashboardReloadTask = Task { [weak self] in
                await self?.loadDashboardData(includeCccdTabs: false, force: true)
            }
        }
    }

    public func applyDatePreset(_ preset: DateFilterPreset, reload: Bool = true) {
        selectedDatePreset = preset
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        cal.firstWeekday = 2 // Monday (ISO-8601 / Vietnam standard)
        cal.minimumDaysInFirstWeek = 4
        let now = Date()
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = cal.timeZone
        df.dateFormat = "yyyy-MM-dd"

        switch preset {
        case .all:
            filterStartDate = ""
            filterEndDate = ""
        case .thisWeek:
            let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
            let startOfWeek = cal.date(from: comps) ?? now
            filterStartDate = df.string(from: startOfWeek)
            filterEndDate = df.string(from: now)
        case .thisMonth:
            let comps = cal.dateComponents([.year, .month], from: now)
            let startOfMonth = cal.date(from: comps) ?? now
            filterStartDate = df.string(from: startOfMonth)
            filterEndDate = df.string(from: now)
        case .lastMonth:
            let comps = cal.dateComponents([.year, .month], from: now)
            let startOfThisMonth = cal.date(from: comps) ?? now
            let startOfLastMonth = cal.date(byAdding: .month, value: -1, to: startOfThisMonth) ?? now
            let endOfLastMonth = cal.date(byAdding: .day, value: -1, to: startOfThisMonth) ?? now
            filterStartDate = df.string(from: startOfLastMonth)
            filterEndDate = df.string(from: endOfLastMonth)
        }

        if reload {
            resetDashboardDisplayForFilterChange()
            dashboardReloadTask?.cancel()
            cancelInFlightTasksWithPrefix("dashboard:")
            dashboardReloadTask = Task { [weak self] in
                await self?.loadDashboardData(includeCccdTabs: false, force: true, invalidateScopedCache: false)
            }
        }
    }

    private func recordDashboardPerfMeasurement(_ measurement: DashboardPerfMeasurement) {
        lastDashboardPerfMeasurement = measurement
        #if DEBUG || UAT_DIAGNOSTICS
        dashboardPerfLogger.debug(
            "dashboard_perf scenario=\(measurement.scenario, privacy: .public) scope=\(measurement.audienceKind, privacy: .public) source=\(measurement.source, privacy: .public) preset=\(measurement.datePreset, privacy: .public) req=\(measurement.httpRequestCount) pages=\(measurement.pagesLoaded) cap=\(measurement.hitPageCap) primary_ms=\(measurement.primaryReadyMs) secondary_ms=\(measurement.secondaryWaitMs)"
        )
        #endif
    }

    private func appendSecondaryDashboardPerf(additionalRequests: Int, additionalWaitMs: Int) {
        guard let current = lastDashboardPerfMeasurement else { return }
        let updated = DashboardPerfMeasurement(
            scenario: current.scenario,
            audienceKind: current.audienceKind,
            source: current.source,
            datePreset: current.datePreset,
            httpRequestCount: current.httpRequestCount + max(0, additionalRequests),
            pagesLoaded: current.pagesLoaded,
            hitPageCap: current.hitPageCap,
            primaryReadyMs: current.primaryReadyMs,
            secondaryWaitMs: current.secondaryWaitMs + max(0, additionalWaitMs),
            recordedAtIso: current.recordedAtIso
        )
        recordDashboardPerfMeasurement(updated)
    }

    public func loadDashboardData(
        includeCccdTabs: Bool = false,
        force: Bool = false,
        invalidateScopedCache: Bool = false
    ) async {
        guard captureSessionToken() != nil else { return }
        normalizeSelectedDashboardSubTab()
        let targetScope = dashboardScope
        let targetStart = filterStartDate
        let targetEnd = filterEndDate
        let targetPreset = selectedDatePreset.rawValue
        let dedupeKey = "dashboard:\(targetScope):\(targetStart):\(targetEnd)"

        await runDeduplicatedSessionTask(key: dedupeKey, force: force) { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            self.dashboardSecondaryTask?.cancel()
            self.dashboardSecondaryTask = nil
            self.loadedTeamReportSignature = nil
            self.dashboardLoadGeneration &+= 1
            let loadGen = self.dashboardLoadGeneration
            self.isLoadingDashboard = true
            self.dashboardErrorMessage = ""
            self.teamReportErrorMessage = nil
            defer {
                if self.isSessionValid(token), self.dashboardLoadGeneration == loadGen {
                    self.isLoadingDashboard = false
                }
            }

            if invalidateScopedCache {
                await self.workReportsService.clearReportingCaches()
            }

            let perfStart = Date()
            let nowIso = ISO8601DateFormatter().string(from: perfStart)
            let scenarioLabel = (!targetStart.isEmpty || !targetEnd.isEmpty) ? "period_filter" : "open"
            var totalHttpRequests = 0

            // 1. Unified Scoped Overview API seam (automatically falls back on 404 / not-deployed)
            let overviewProbe = await self.workReportsService.fetchOverviewAggregation(
                startDate: targetStart,
                endDate: targetEnd
            )
            if overviewProbe.didSendRequest {
                totalHttpRequests += 1
            }

            guard !Task.isCancelled,
                  self.isSessionValid(token),
                  self.dashboardLoadGeneration == loadGen,
                  self.dashboardScope == targetScope,
                  self.filterStartDate == targetStart,
                  self.filterEndDate == targetEnd else {
                return
            }

            let user = self.currentUser
            switch overviewProbe.outcome {
            case .loaded(let snapshot, let teamOptions, let canViewTeam, let legacyOverview, let legacyTeamReport, _):
                self.canViewTeamReport = canViewTeam
                self.scopedTeamReportsByKey = [:]
                self.generalOverviewSnapshot = snapshot
                self.teamScopeOptions = teamOptions
                self.generalOverview = legacyOverview
                self.teamReport = legacyTeamReport

                let defaultTeamKey = canViewTeam
                    ? Self.selectDefaultTeamBucketKey(
                        from: teamOptions,
                        preferredKey: self.lastSelectedTeamBucketKey ?? self.selectedTeamBucketKey
                    )
                    : nil
                self.selectedTeamBucketKey = defaultTeamKey
                if let defaultTeamKey {
                    self.lastSelectedTeamBucketKey = defaultTeamKey
                } else {
                    self.selectedTeamReport = nil
                }

                self.hasLoadedDashboardInSession = true
                self.isLoadingDashboard = false
                let primaryMs = max(0, Int(Date().timeIntervalSince(perfStart) * 1000))
                self.recordDashboardPerfMeasurement(
                    DashboardPerfMeasurement(
                        scenario: scenarioLabel,
                        audienceKind: snapshot.audienceKind,
                        source: "overview_api",
                        datePreset: targetPreset,
                        httpRequestCount: totalHttpRequests,
                        pagesLoaded: 0,
                        hitPageCap: false,
                        primaryReadyMs: primaryMs,
                        secondaryWaitMs: 0,
                        recordedAtIso: nowIso
                    )
                )

                if self.selectedDashboardSubTab == .teamReport,
                   canViewTeam,
                   user?.hasScopeKind("all") == true,
                   let defaultTeamKey, !defaultTeamKey.isEmpty {
                    await self.performLoadTeamReport(
                        bucketKey: defaultTeamKey,
                        startDate: targetStart,
                        endDate: targetEnd,
                        token: token,
                        loadGen: loadGen
                    )
                }
                return

            case .forbidden(let message, _):
                // Fail-closed: 403 must never silently fall back to legacy worker scraping
                self.canViewTeamReport = false
                self.generalOverviewSnapshot = nil
                self.teamScopeOptions = []
                self.selectedTeamBucketKey = nil
                self.selectedTeamReport = nil
                self.scopedTeamReportsByKey = [:]
                self.generalOverview = GeneralOverviewData()
                self.teamReport = TeamReportData()
                self.dashboardErrorMessage = message
                self.hasLoadedDashboardInSession = false
                self.isLoadingDashboard = false
                return

            case .failure(let message, _, _):
                self.dashboardErrorMessage = message
                self.isLoadingDashboard = false
                return

            case .notAvailable:
                break
            }

            // 2. Fallback to existing BI APIs (non-blocking Phase 1 -> lazy Phase 2 & lazy team-report)
            let canLoadWorkforceDeep = user?.hasScopeKind("all") == true
                && (user?.hasCapability("entry_admin") == true || user?.hasCapability("report_analytics_view") == true)
            var shouldLoadScopedFallback = !canLoadWorkforceDeep

            if canLoadWorkforceDeep {
                self.canViewTeamReport = true
                self.scopedTeamReportsByKey = [:]
                totalHttpRequests += 1
                let deepRes = await self.workReportsService.fetchWorkforceDeepDashboard(
                    startDate: targetStart,
                    endDate: targetEnd,
                    canManageTeamCatalog: self.canCurrentUserManageTeamCatalog,
                    includePeriodAggregation: false
                )

                guard !Task.isCancelled,
                      self.isSessionValid(token),
                      self.dashboardLoadGeneration == loadGen,
                      self.dashboardScope == targetScope,
                      self.filterStartDate == targetStart,
                      self.filterEndDate == targetEnd else {
                    return
                }

                if deepRes.isCancelledRequest {
                    return
                }

                switch deepRes {
                case .success(let data, _):
                    self.generalOverviewSnapshot = data.snapshot
                    self.teamScopeOptions = data.teamOptions
                    self.generalOverview = data.legacyOverview
                    self.teamReport = data.legacyTeamReport

                    let defaultTeamKey = Self.selectDefaultTeamBucketKey(
                        from: data.teamOptions,
                        preferredKey: self.lastSelectedTeamBucketKey ?? self.selectedTeamBucketKey
                    )
                    self.selectedTeamBucketKey = defaultTeamKey
                    if let defaultTeamKey {
                        self.lastSelectedTeamBucketKey = defaultTeamKey
                    } else {
                        self.selectedTeamReport = nil
                    }

                    self.hasLoadedDashboardInSession = true
                    self.isLoadingDashboard = false

                    let primaryMs = max(0, Int(Date().timeIntervalSince(perfStart) * 1000))
                    self.recordDashboardPerfMeasurement(
                        DashboardPerfMeasurement(
                            scenario: scenarioLabel,
                            audienceKind: "all",
                            source: "workforce_deep",
                            datePreset: targetPreset,
                            httpRequestCount: totalHttpRequests,
                            pagesLoaded: 0,
                            hitPageCap: false,
                            primaryReadyMs: primaryMs,
                            secondaryWaitMs: 0,
                            recordedAtIso: nowIso
                        )
                    )

                    let needsPeriodEnrich = !targetStart.isEmpty || !targetEnd.isEmpty
                    if needsPeriodEnrich {
                        let baseSnapshot = data.snapshot
                        let baseTeamOptions = data.teamOptions
                        let rawTeamBuckets = data.rawTeamBuckets
                        let canManageCatalog = self.canCurrentUserManageTeamCatalog
                        self.dashboardSecondaryTask = Task { @MainActor [weak self] in
                            guard let self else { return }
                            let enrichStart = Date()
                            if let enriched = await self.workReportsService.fetchWorkforcePeriodEnrichment(
                                baseSnapshot: baseSnapshot,
                                baseTeamOptions: baseTeamOptions,
                                teamBucketsRaw: rawTeamBuckets,
                                startDate: targetStart,
                                endDate: targetEnd,
                                canManageTeamCatalog: canManageCatalog
                            ) {
                                guard !Task.isCancelled,
                                      self.isSessionValid(token),
                                      self.dashboardLoadGeneration == loadGen else {
                                    return
                                }
                                self.generalOverviewSnapshot = enriched.snapshot
                                self.teamScopeOptions = enriched.teamOptions
                                self.generalOverview = enriched.legacyOverview
                                self.teamReport = enriched.legacyTeamReport
                                let enrichMs = max(0, Int(Date().timeIntervalSince(enrichStart) * 1000))
                                self.appendSecondaryDashboardPerf(
                                    additionalRequests: enriched.httpRequestCount,
                                    additionalWaitMs: enrichMs
                                )
                            }
                        }
                    }

                    // Lazy-load team-report ONLY when the user is actively viewing `.teamReport` (after `isLoadingDashboard = false`)
                    if self.selectedDashboardSubTab == .teamReport,
                       let defaultTeamKey, !defaultTeamKey.isEmpty,
                       !Task.isCancelled,
                       self.isSessionValid(token),
                       self.dashboardLoadGeneration == loadGen {
                        await self.performLoadTeamReport(
                            bucketKey: defaultTeamKey,
                            startDate: targetStart,
                            endDate: targetEnd,
                            token: token,
                            loadGen: loadGen
                        )
                    }
                case .failure(let message, let httpStatus, _, _):
                    if httpStatus == 403 && user != nil {
                        shouldLoadScopedFallback = true
                    } else {
                        self.dashboardErrorMessage = message
                    }
                }
            }

            if shouldLoadScopedFallback, let user {
                let scopedRes = await self.workReportsService.fetchScopedDashboardSnapshots(
                    user: user,
                    startDate: targetStart,
                    endDate: targetEnd,
                    useInMemoryCache: !invalidateScopedCache
                )

                guard !Task.isCancelled,
                      self.isSessionValid(token),
                      self.dashboardLoadGeneration == loadGen,
                      self.dashboardScope == targetScope,
                      self.filterStartDate == targetStart,
                      self.filterEndDate == targetEnd else {
                    return
                }

                if scopedRes.isCancelledRequest {
                    return
                }

                switch scopedRes {
                case .success(let data, _):
                    totalHttpRequests += data.httpRequestCount
                    self.canViewTeamReport = data.canViewTeamReport
                    self.generalOverviewSnapshot = data.snapshot
                    self.teamScopeOptions = data.teamOptions
                    self.scopedTeamReportsByKey = data.teamReportsByKey
                    self.generalOverview = data.legacyOverview
                    self.teamReport = data.legacyTeamReport

                    if data.canViewTeamReport {
                        let defaultTeamKey = Self.selectDefaultTeamBucketKey(
                            from: data.teamOptions,
                            preferredKey: self.lastSelectedTeamBucketKey ?? self.selectedTeamBucketKey
                        )
                        self.selectedTeamBucketKey = defaultTeamKey
                        if let defaultTeamKey {
                            self.lastSelectedTeamBucketKey = defaultTeamKey
                            self.selectedTeamReport = data.teamReportsByKey[defaultTeamKey]
                        } else {
                            self.selectedTeamReport = nil
                        }
                    } else {
                        self.selectedTeamBucketKey = nil
                        self.selectedTeamReport = nil
                    }
                    self.hasLoadedDashboardInSession = true
                    self.isLoadingDashboard = false

                    let primaryMs = max(0, Int(Date().timeIntervalSince(perfStart) * 1000))
                    self.recordDashboardPerfMeasurement(
                        DashboardPerfMeasurement(
                            scenario: scenarioLabel,
                            audienceKind: data.snapshot.audienceKind,
                            source: data.fromCache ? "scoped_cache" : "scoped_workers",
                            datePreset: targetPreset,
                            httpRequestCount: totalHttpRequests,
                            pagesLoaded: data.pagesLoaded,
                            hitPageCap: data.hitPageCap,
                            primaryReadyMs: primaryMs,
                            secondaryWaitMs: 0,
                            recordedAtIso: nowIso
                        )
                    )
                case .failure(let message, _, _, _):
                    self.dashboardErrorMessage = message
                }
            }
        }
    }

    public func loadTeamReport(_ bucketKey: String) async {
        guard let token = captureSessionToken() else { return }
        let cleanKey = bucketKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else { return }
        selectedTeamBucketKey = cleanKey
        lastSelectedTeamBucketKey = cleanKey
        teamReportErrorMessage = nil

        guard canViewTeamReport else {
            selectedTeamReport = nil
            return
        }

        if currentUser?.hasScopeKind("all") != true {
            if let localSnap = scopedTeamReportsByKey[cleanKey] {
                selectedTeamReport = localSnap
                return
            }
        }

        let loadGen = dashboardLoadGeneration
        await performLoadTeamReport(
            bucketKey: cleanKey,
            startDate: filterStartDate,
            endDate: filterEndDate,
            token: token,
            loadGen: loadGen
        )
    }

    private func performLoadTeamReport(
        bucketKey: String,
        startDate: String,
        endDate: String,
        token: SessionRequestToken,
        loadGen: Int64
    ) async {
        let knownHint = teamScopeOptions.first {
            $0.key.caseInsensitiveCompare(bucketKey) == .orderedSame
        }
        let secStart = Date()
        isLoadingTeamReport = true
        teamReportErrorMessage = nil
        defer {
            if isSessionValid(token), dashboardLoadGeneration == loadGen {
                isLoadingTeamReport = false
            }
        }

        let res = await workReportsService.fetchTeamReportSnapshot(
            bucketKeyOrTeamCode: bucketKey,
            knownBucketHint: knownHint,
            fromDate: startDate,
            toDate: endDate,
            limit: 25,
            canManageTeamCatalog: canCurrentUserManageTeamCatalog
        )

        guard !Task.isCancelled,
              isSessionValid(token),
              dashboardLoadGeneration == loadGen,
              selectedTeamBucketKey?.caseInsensitiveCompare(bucketKey) == .orderedSame else {
            return
        }

        let secMs = max(0, Int(Date().timeIntervalSince(secStart) * 1000))
        appendSecondaryDashboardPerf(additionalRequests: 1, additionalWaitMs: secMs)

        switch res {
        case .success(let snapshot, _):
            selectedTeamReport = snapshot
            loadedTeamReportSignature = "\(bucketKey.lowercased())|\(startDate)|\(endDate)"
            teamReportErrorMessage = nil
        case .failure(let message, _, _, _):
            if !res.isCancelledRequest {
                teamReportErrorMessage = message
            }
        }
    }

    public func loadMoreTeamDrillDown() async {
        guard let token = captureSessionToken(),
              let currentReport = selectedTeamReport,
              !isLoadingTeamReport,
              !isLoadingMoreTeamDrillDown,
              let cursor = currentReport.nextCursor,
              !cursor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        let targetBucketKey = currentReport.bucketKey
        let targetStart = filterStartDate
        let targetEnd = filterEndDate
        let loadGen = dashboardLoadGeneration

        isLoadingMoreTeamDrillDown = true
        defer {
            if isSessionValid(token), dashboardLoadGeneration == loadGen {
                isLoadingMoreTeamDrillDown = false
            }
        }

        let res = await workReportsService.fetchTeamDrillDownPage(
            bucketKeyOrTeamCode: targetBucketKey,
            cursor: cursor,
            fromDate: targetStart,
            toDate: targetEnd,
            limit: 25,
            canManageTeamCatalog: canCurrentUserManageTeamCatalog
        )

        guard !Task.isCancelled,
              isSessionValid(token),
              dashboardLoadGeneration == loadGen,
              let activeReport = selectedTeamReport,
              activeReport.bucketKey == targetBucketKey else {
            return
        }

        switch res {
        case .success(let pageData, _):
            var seenIds = Set(activeReport.rows.map(\.id))
            var appended: [TeamDrillDownItem] = []
            for row in pageData.rows {
                if seenIds.insert(row.id).inserted {
                    appended.append(row)
                }
            }
            var updated = activeReport
            updated.rows = activeReport.rows + appended
            updated.nextCursor = pageData.nextCursor
            selectedTeamReport = updated
        case .failure(let message, _, _, _):
            if !res.isCancelledRequest {
                showBanner(message, isError: true)
            }
        }
    }

    public func loadCccdReviewItems() async {
        guard captureSessionToken() != nil else { return }
        let targetStatus = cccdReviewFilterStatus
        let targetSearch = cccdReviewSearchQuery
        await runDeduplicatedSessionTask(key: "cccd_review:\(targetStatus):\(targetSearch)") { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            self.isLoadingCccdReview = true
            let res = await self.directEntryService.fetchCccdReviewList(
                status: targetStatus,
                search: targetSearch,
                page: 1,
                pageSize: Self.leaveInboxPageSize
            )
            guard !Task.isCancelled, self.isSessionValid(token) else { return }
            self.isLoadingCccdReview = false
            if case .success(let data, _) = res {
                self.cccdReviewItems = data.items
                self.cccdReviewTotal = data.total
                self.cccdReviewPage = 1
            }
        }
    }

    public func loadMoreCccdReviewItems() async {
        guard let token = captureSessionToken(),
              !isLoadingCccdReview,
              !isLoadingMoreCccdReview,
              cccdReviewItems.count < cccdReviewTotal else { return }
        let targetStatus = cccdReviewFilterStatus
        let targetSearch = cccdReviewSearchQuery
        let nextPage = cccdReviewPage + 1
        isLoadingMoreCccdReview = true
        let res = await directEntryService.fetchCccdReviewList(
            status: targetStatus,
            search: targetSearch,
            page: nextPage,
            pageSize: Self.leaveInboxPageSize
        )
        guard !Task.isCancelled, isSessionValid(token) else {
            isLoadingMoreCccdReview = false
            return
        }
        isLoadingMoreCccdReview = false
        if case .success(let data, _) = res {
            let existingIds = Set(cccdReviewItems.map { $0.id })
            let appended = data.items.filter { !existingIds.contains($0.id) }
            cccdReviewItems.append(contentsOf: appended)
            cccdReviewTotal = max(data.total, cccdReviewItems.count)
            cccdReviewPage = nextPage
        }
    }

    public func loadMoreDuplicateCccdReport() async {
        guard let token = captureSessionToken(),
              !isLoadingMoreDuplicateCccd,
              (duplicateCccdReport.page < duplicateCccdReport.totalPages || duplicateCccdReport.groups.count < duplicateCccdReport.totalGroups) else {
            return
        }
        let nextPage = max(1, duplicateCccdReport.page) + 1
        let targetSearch = duplicateSearchQuery
        isLoadingMoreDuplicateCccd = true
        let res = await workReportsService.fetchDuplicateCccdReport(
            search: targetSearch,
            page: nextPage,
            pageSize: Self.leaveInboxPageSize
        )
        guard !Task.isCancelled, isSessionValid(token) else {
            isLoadingMoreDuplicateCccd = false
            return
        }
        isLoadingMoreDuplicateCccd = false
        if case .success(let data, _) = res {
            let existingCccds = Set(duplicateCccdReport.groups.map { $0.cccd })
            let appended = data.groups.filter { !existingCccds.contains($0.cccd) }
            let combined = duplicateCccdReport.groups + appended
            duplicateCccdReport = DuplicateCccdReportData(
                totalGroups: max(data.totalGroups, combined.count),
                groups: combined,
                page: data.page,
                totalPages: data.totalPages
            )
        }
    }

    @discardableResult
    public func resolveCccdReview(
        entryId: Int64,
        action: String,
        correctedCccd: String? = nil,
        note: String = ""
    ) async -> Bool {
        let targetUuid = selectedCccdReviewItem?.entryId == entryId
            ? selectedCccdReviewItem?.entryIdUuid ?? String(entryId)
            : (cccdReviewItems.first(where: { $0.entryId == entryId })?.entryIdUuid ?? String(entryId))
        let targetVer = selectedCccdReviewItem?.entryId == entryId
            ? selectedCccdReviewItem?.entryVersion ?? 1
            : (cccdReviewItems.first(where: { $0.entryId == entryId })?.entryVersion ?? 1)
        let res = await directEntryService.resolveCccdReview(
            entryIdUuid: targetUuid,
            expectedEntryVersion: targetVer,
            action: action,
            correctedCccd: correctedCccd,
            note: note
        )
        switch res {
        case .success(let updated, _):
            selectedCccdReviewItem = updated
            showBanner("Đã cập nhật duyệt CCCD thành công.")
            await loadCccdReviewItems()
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 || codeUpper.contains("CONFLICT") {
                await loadCccdReviewItems()
                if let refreshed = cccdReviewItems.first(where: { $0.entryId == entryId || $0.entryIdUuid == targetUuid }) {
                    selectedCccdReviewItem = refreshed
                }
                showBanner(
                    "Dữ liệu hồ sơ đã thay đổi trên máy chủ (phiên bản mới). Nội dung bạn đang nhập được giữ nguyên — vui lòng kiểm tra và xác nhận gửi lại.",
                    isError: true
                )
            } else {
                showBanner(message, isError: true)
            }
            return false
        }
    }

    public func retryCccdQrExtraction(entryId: Int64) async {
        let targetUuid = selectedCccdReviewItem?.entryId == entryId
            ? selectedCccdReviewItem?.entryIdUuid ?? String(entryId)
            : (cccdReviewItems.first(where: { $0.entryId == entryId })?.entryIdUuid ?? String(entryId))
        let res = await directEntryService.retryCccdQrExtraction(entryIdUuid: targetUuid)
        switch res {
        case .success(let updated, _):
            selectedCccdReviewItem = updated
            showBanner("Đã trích xuất lại mã QR CCCD.")
            await loadCccdReviewItems()
        case .failure(let message, _, _, _):
            showBanner(message, isError: true)
        }
    }

    public func withdrawDuplicateCccdEpisode(_ episode: DuplicateCccdEpisode, cccd: String) async {
        let res = await workReportsService.selfWithdrawDuplicateEpisode(
            episodeId: episode.episodeId,
            cccd: cccd,
            maNld: episode.entryIdUuid.isEmpty ? episode.maNld : episode.entryIdUuid,
            entryVersion: episode.entryVersion
        )
        switch res {
        case .success:
            showBanner("Đã rút hồ sơ CCCD trùng cho \(episode.hoTen).")
            let dupRes = await workReportsService.fetchDuplicateCccdReport(search: duplicateSearchQuery)
            if case .success(let dup, _) = dupRes {
                duplicateCccdReport = dup
            }
        case .failure(let message, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 || codeUpper.contains("CONFLICT") {
                let dupRes = await workReportsService.fetchDuplicateCccdReport(search: duplicateSearchQuery)
                if case .success(let dup, _) = dupRes {
                    duplicateCccdReport = dup
                }
                showBanner(
                    "Hồ sơ đã thay đổi phiên bản trên máy chủ. Dữ liệu mới nhất đã được tải lại — vui lòng kiểm tra và xác nhận rút lại nếu cần.",
                    isError: true
                )
            } else {
                showBanner(message, isError: true)
            }
        }
    }

    // MARK: - Direct Entry ("Cấp mới") Draft Management & Submission

    private func hasMeaningfulDraftContent(_ draft: NewWorkerEntryDraft) -> Bool {
        !draft.projectId.isEmpty
            || !draft.duAn.isEmpty
            || !draft.recruiterId.isEmpty
            || !draft.nguoiTuyen.isEmpty
            || !draft.collaboratorId.isEmpty
            || !draft.hoTen.isEmpty
            || !draft.soCccd.isEmpty
            || !draft.sdt.isEmpty
            || draft.effectiveSourceMode != .hrpDirect
            || draft.portraitFile != nil
            || draft.cccdFrontFile != nil
            || draft.cccdBackFile != nil
            || !draft.contractFiles.isEmpty
    }

    private func persistDraftRowsIfAuthenticated() {
        guard let userId = currentUser?.id, !userId.isEmpty else { return }
        if newWorkerDraftRows.count == 1 && !hasMeaningfulDraftContent(newWorkerDraftRows[0]) {
            DirectEntryDraftStore.clear(forUserId: userId, defaults: draftStoreDefaults)
        } else {
            DirectEntryDraftStore.save(newWorkerDraftRows, forUserId: userId, defaults: draftStoreDefaults)
        }
    }

    public func addNewWorkerDraftRow() {
        var newDraft = NewWorkerEntryDraft()
        if let prev = newWorkerDraftRows.last ?? newWorkerDraftRows.first {
            newDraft.projectId = prev.projectId
            newDraft.duAn = prev.duAn
            newDraft.sourceMode = prev.effectiveSourceMode
            newDraft.providerType = prev.effectiveSourceMode.apiProviderType
            newDraft.collaboratorId = prev.effectiveSourceMode == .ctv ? prev.collaboratorId : ""
            newDraft.collaboratorDisplayName = prev.effectiveSourceMode == .ctv ? prev.collaboratorDisplayName : ""
            newDraft.recruiterId = prev.recruiterId
            newDraft.nguoiTuyen = prev.nguoiTuyen
            newDraft.laborTypeKey = prev.laborTypeKey
            newDraft.nganhNghe = prev.nganhNghe
            newDraft.ngayVaoLam = prev.ngayVaoLam
            newDraft.trangThai = prev.trangThai
            newDraft.quanLy = prev.quanLy
        }
        newWorkerDraftRows.append(newDraft)
        persistDraftRowsIfAuthenticated()
    }

    public func removeNewWorkerDraftRow(rowId: String) {
        directEntryLookupTasks.removeValue(forKey: rowId)?.cancel()
        directEntryLookupGenerationByRow.removeValue(forKey: rowId)
        directEntryLastLookedUpCccdByRow.removeValue(forKey: rowId)
        directEntryRowErrors.removeValue(forKey: rowId)
        directEntryCreatePayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryPatchPayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryAttachPayloadFingerprintByRow.removeValue(forKey: rowId)
        if intakeProfileEditRowId == rowId {
            closeIntakeProfileEdit()
        }
        newWorkerDraftRows.removeAll(where: { $0.rowId == rowId })
        if newWorkerDraftRows.isEmpty {
            newWorkerDraftRows = [NewWorkerEntryDraft()]
        }
        persistDraftRowsIfAuthenticated()
    }

    private static func sanitizeDraftAssignmentIfDisabled(_ draft: inout NewWorkerEntryDraft) {
        guard !DirectEntryService.temporaryLoanIntakeEnabled else { return }
        draft.assignmentKind = "STANDARD"
        draft.loanHomeEntryId = nil
    }

    public func updateNewWorkerDraftRow(rowId: String, mutate: (inout NewWorkerEntryDraft) -> Void) {
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else { return }
        var copy = newWorkerDraftRows[idx]
        let prevCccd = copy.soCccd
        mutate(&copy)
        Self.sanitizeDraftAssignmentIfDisabled(&copy)
        newWorkerDraftRows[idx] = copy
        directEntryRowErrors.removeValue(forKey: rowId)
        persistDraftRowsIfAuthenticated()
        if copy.soCccd != prevCccd {
            handleDraftCccdChanged(rowId: rowId, previousRaw: prevCccd, currentRaw: copy.soCccd)
        }
    }

    public static func workerIdentityGenderToUi(_ raw: String?) -> String {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return ""
        }
        switch trimmed.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN")).uppercased() {
        case "MALE", "NAM", "M":
            return "Nam"
        case "FEMALE", "NU", "F":
            return "Nữ"
        case "OTHER", "KHAC":
            return "Khác"
        default:
            return trimmed
        }
    }

    public func workerReviewHoldGuidanceMessage(detail: String? = nil) -> String {
        let actionHint = (currentUser?.canManageWorkerReviewHolds == true)
            ? "Bạn có quyền xử lý hồ sơ chờ đối chiếu trên Web BI."
            : "Liên hệ Admin/Quản lý đối chiếu hồ sơ này."
        let cleanDetail = (detail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanDetail.isEmpty {
            return "Hồ sơ CCCD này đang chờ đối chiếu định danh. \(actionHint)"
        }
        return "Hồ sơ CCCD này đang chờ đối chiếu định danh (\(cleanDetail)). \(actionHint)"
    }

    public func updateNewWorkerDraftAllowWithoutNationalId(rowId: String, enabled: Bool) {
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else { return }
        if !isWorkerIdentityLegacyFallback && newWorkerDraftRows[idx].lookupStatus == .existing {
            return
        }
        var copy = newWorkerDraftRows[idx]
        copy.allowWithoutNationalId = enabled
        if enabled {
            // Carry borrowed-ID hint into Step 2 automatically.
            copy.isBorrowedId = true
            let digits = copy.soCccd.filter { $0.isASCII && $0.isNumber }
            if digits.isEmpty {
                directEntryLookupTasks.removeValue(forKey: rowId)?.cancel()
                directEntryLookupGenerationByRow[rowId] = (directEntryLookupGenerationByRow[rowId] ?? 0) &+ 1
                directEntryLastLookedUpCccdByRow.removeValue(forKey: rowId)
                copy.lookupStatus = .idle
                copy.lookupErrorMessage = nil
                copy.reconciliationMessage = nil
            }
        }
        newWorkerDraftRows[idx] = copy
        directEntryRowErrors.removeValue(forKey: rowId)
        persistDraftRowsIfAuthenticated()
    }

    public func updateNewWorkerDraftCccd(rowId: String, rawCccd: String) {
        let digitsOnly = String(rawCccd.filter { $0.isASCII && $0.isNumber }.prefix(12))
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else { return }
        if !isWorkerIdentityLegacyFallback && newWorkerDraftRows[idx].lookupStatus == .existing {
            return
        }
        let prevCccd = newWorkerDraftRows[idx].soCccd
        if prevCccd == digitsOnly { return }
        var copy = newWorkerDraftRows[idx]
        copy.soCccd = digitsOnly
        newWorkerDraftRows[idx] = copy
        directEntryRowErrors.removeValue(forKey: rowId)
        handleDraftCccdChanged(rowId: rowId, previousRaw: prevCccd, currentRaw: digitsOnly)
    }

    public func unlockNewWorkerDraftCccd(rowId: String) {
        directEntryLookupTasks.removeValue(forKey: rowId)?.cancel()
        directEntryLookupGenerationByRow[rowId] = (directEntryLookupGenerationByRow[rowId] ?? 0) &+ 1
        directEntryLastLookedUpCccdByRow.removeValue(forKey: rowId)
        directEntryCreatePayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryPatchPayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryAttachPayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryRowErrors.removeValue(forKey: rowId)
        if intakeProfileEditRowId == rowId {
            closeIntakeProfileEdit()
        }
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else { return }
        var copy = newWorkerDraftRows[idx]
        copy.lookupStatus = .idle
        copy.workerId = nil
        copy.workerCode = nil
        copy.profileVersion = nil
        copy.lookupProfile = nil
        copy.lookupErrorMessage = nil
        copy.reconciliationMessage = nil
        copy.assignmentKind = "STANDARD"
        copy.loanHomeEntryId = nil
        copy.phoneMasked = false
        copy.maskedPhoneDisplay = nil
        copy.createIdempotencyKey = nil
        copy.patchIdempotencyKey = nil
        copy.attachIdempotencyKey = nil
        newWorkerDraftRows[idx] = copy
        persistDraftRowsIfAuthenticated()
    }

    private func handleDraftCccdChanged(rowId: String, previousRaw: String, currentRaw: String) {
        let prevDigits = previousRaw.filter { $0.isASCII && $0.isNumber }
        let currDigits = currentRaw.filter { $0.isASCII && $0.isNumber }
        guard prevDigits != currDigits else { return }

        directEntryLookupTasks.removeValue(forKey: rowId)?.cancel()
        directEntryLookupGenerationByRow[rowId] = (directEntryLookupGenerationByRow[rowId] ?? 0) &+ 1
        directEntryLastLookedUpCccdByRow.removeValue(forKey: rowId)
        directEntryCreatePayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryPatchPayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryAttachPayloadFingerprintByRow.removeValue(forKey: rowId)
        directEntryRowErrors.removeValue(forKey: rowId)

        if let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
            var copy = newWorkerDraftRows[idx]
            copy.workerId = nil
            copy.workerCode = nil
            copy.profileVersion = nil
            copy.lookupProfile = nil
            copy.reconciliationMessage = nil
            copy.assignmentKind = "STANDARD"
            copy.loanHomeEntryId = nil
            copy.phoneMasked = false
            copy.maskedPhoneDisplay = nil
            copy.createIdempotencyKey = nil
            copy.patchIdempotencyKey = nil
            copy.attachIdempotencyKey = nil
            copy.lookupStatus = .idle
            if currDigits.count == 12 && !DirectEntryContract.isValidCccd12(currDigits) {
                copy.lookupErrorMessage = BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                    ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ)."
            } else {
                copy.lookupErrorMessage = nil
            }
            newWorkerDraftRows[idx] = copy
            persistDraftRowsIfAuthenticated()
        }

        if DirectEntryContract.isValidCccd12(currDigits) {
            scheduleDirectEntryCccdLookup(rowId: rowId, force: false)
        }
    }

    public func scheduleDirectEntryCccdLookup(rowId: String, force: Bool = false) {
        directEntryLookupTasks.removeValue(forKey: rowId)?.cancel()
        let task = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled else { return }
            await self.performDirectEntryCccdLookup(rowId: rowId, force: force)
        }
        directEntryLookupTasks[rowId] = task
    }

    public func lookupDirectEntryDraftCccd(rowId: String, force: Bool = false) async {
        directEntryLookupTasks.removeValue(forKey: rowId)?.cancel()
        await performDirectEntryCccdLookup(rowId: rowId, force: force)
    }

    private func performDirectEntryCccdLookup(rowId: String, force: Bool) async {
        guard !Task.isCancelled else { return }
        guard let initialIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else { return }

        directEntryLookupGenerationByRow[rowId] = (directEntryLookupGenerationByRow[rowId] ?? 0) &+ 1
        let expectedGen = directEntryLookupGenerationByRow[rowId] ?? 1
        let expectedSessionGen = sessionGeneration

        let rawCccd = newWorkerDraftRows[initialIdx].soCccd
        guard let cccd = DirectEntryContract.normalizeCccd12(rawCccd) else {
            var copy = newWorkerDraftRows[initialIdx]
            copy.lookupStatus = .idle
            copy.workerId = nil
            copy.workerCode = nil
            copy.profileVersion = nil
            copy.lookupProfile = nil
            copy.reconciliationMessage = nil
            Self.sanitizeDraftAssignmentIfDisabled(&copy)
            let digitsCount = rawCccd.filter { $0.isASCII && $0.isNumber }.count
            copy.lookupErrorMessage = digitsCount == 12
                ? (BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                    ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ).")
                : nil
            newWorkerDraftRows[initialIdx] = copy
            persistDraftRowsIfAuthenticated()
            return
        }

        if directEntryService.isWorkerIdentityUnavailable {
            isWorkerIdentityLegacyFallback = true
            var copy = newWorkerDraftRows[initialIdx]
            copy.lookupStatus = .idle
            copy.lookupErrorMessage = nil
            copy.reconciliationMessage = nil
            newWorkerDraftRows[initialIdx] = copy
            persistDraftRowsIfAuthenticated()
            return
        }

        if !force,
           directEntryLastLookedUpCccdByRow[rowId] == cccd,
           (newWorkerDraftRows[initialIdx].lookupStatus == .existing
                || newWorkerDraftRows[initialIdx].lookupStatus == .notFound
                || newWorkerDraftRows[initialIdx].lookupStatus == .needsReconciliation) {
            return
        }

        var loadingCopy = newWorkerDraftRows[initialIdx]
        loadingCopy.lookupStatus = .loading
        loadingCopy.lookupErrorMessage = nil
        loadingCopy.reconciliationMessage = nil
        newWorkerDraftRows[initialIdx] = loadingCopy

        let res = await directEntryService.lookupWorkerProfile(nationalId: cccd)

        guard !Task.isCancelled,
              sessionGeneration == expectedSessionGen,
              directEntryLookupGenerationByRow[rowId] == expectedGen,
              let currentIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }),
              DirectEntryContract.normalizeCccd12(newWorkerDraftRows[currentIdx].soCccd) == cccd else {
            return
        }

        var updated = newWorkerDraftRows[currentIdx]
        switch res {
        case .success(let lookupResult, _):
            isWorkerIdentityLegacyFallback = false
            directEntryLastLookedUpCccdByRow[rowId] = cccd
            switch lookupResult.status {
            case .existing:
                updated.lookupStatus = .existing
                updated.lookupProfile = lookupResult.profile
                updated.workerId = lookupResult.profile?.workerId
                updated.workerCode = lookupResult.profile?.workerCode
                updated.profileVersion = lookupResult.profile?.version
                updated.lookupErrorMessage = nil
                updated.reconciliationMessage = nil
                if let profile = lookupResult.profile {
                    if !profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        updated.hoTen = profile.displayName
                    }
                    let dobDisplay = HrpDateFormatting.isoToDisplay(profile.dateOfBirth)
                    if !dobDisplay.isEmpty { updated.ngaySinh = dobDisplay }
                    let genderUi = Self.workerIdentityGenderToUi(profile.gender)
                    if !genderUi.isEmpty { updated.gioiTinh = genderUi }
                    let isMaskedPhone = HrpMaskedPhone.isMasked(profile.phone, phoneMaskedFlag: profile.phoneMasked)
                    updated.phoneMasked = isMaskedPhone
                    if isMaskedPhone {
                        updated.maskedPhoneDisplay = profile.phone
                        updated.sdt = ""
                    } else {
                        updated.maskedPhoneDisplay = nil
                        if let phone = profile.phone, !phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            updated.sdt = phone
                        }
                    }
                    if let addr = profile.address, !addr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        updated.queQuan = addr
                    }
                    let issuedDisplay = HrpDateFormatting.isoToDisplay(profile.nationalIdIssuedAt)
                    if !issuedDisplay.isEmpty { updated.ngayCap = issuedDisplay }
                    if let place = profile.nationalIdIssuedPlace, !place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        updated.noiCapCccd = place
                    }
                }
                if updated.attachIdempotencyKey == nil {
                    updated.attachIdempotencyKey = UUID().uuidString.lowercased()
                }
                if intakeProfileEditRowId == rowId,
                   (lookupResult.profile?.allowedActions.canIntakeEdit == false || lookupResult.profile?.piiRedacted == true) {
                    closeIntakeProfileEdit()
                }
            case .notFound:
                updated.lookupStatus = .notFound
                updated.lookupProfile = nil
                updated.workerId = nil
                updated.workerCode = nil
                updated.profileVersion = nil
                updated.lookupErrorMessage = nil
                updated.reconciliationMessage = nil
                updated.assignmentKind = "STANDARD"
                updated.loanHomeEntryId = nil
                if updated.createIdempotencyKey == nil {
                    updated.createIdempotencyKey = UUID().uuidString.lowercased()
                }
                if updated.attachIdempotencyKey == nil {
                    updated.attachIdempotencyKey = UUID().uuidString.lowercased()
                }
            case .needsReconciliation:
                updated.lookupStatus = .needsReconciliation
                updated.lookupProfile = lookupResult.profile
                updated.workerId = lookupResult.profile?.workerId
                updated.workerCode = lookupResult.profile?.workerCode
                updated.profileVersion = lookupResult.profile?.version
                updated.lookupErrorMessage = nil
                let detailReason = lookupResult.reconciliation?.holdReason ?? lookupResult.reconciliation?.reason
                updated.reconciliationMessage = workerReviewHoldGuidanceMessage(detail: detailReason)
            case .idle, .loading, .networkError:
                updated.lookupStatus = .networkError
                updated.lookupErrorMessage = "Trạng thái tra cứu CCCD không xác định. Vui lòng thử lại."
            }
        case .failure(let message, let httpStatus, let errorCode, _):
            if res.isCancelledRequest {
                return
            }
            if directEntryService.isWorkerIdentityUnavailable
                || (httpStatus == 404 && (errorCode == nil || errorCode == "NOT_FOUND")) {
                isWorkerIdentityLegacyFallback = true
                updated.lookupStatus = .idle
                updated.lookupErrorMessage = nil
                updated.reconciliationMessage = nil
            } else {
                // NEVER coerce network / 5xx / 401 / 403 errors into .notFound!
                updated.lookupStatus = .networkError
                updated.lookupErrorMessage = message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Không thể kết nối máy chủ tra cứu CCCD. Vui lòng thử lại."
                    : message
                updated.reconciliationMessage = nil
            }
        }
        Self.sanitizeDraftAssignmentIfDisabled(&updated)
        newWorkerDraftRows[currentIdx] = updated
        persistDraftRowsIfAuthenticated()
    }

    public func openIntakeProfileEdit(rowId: String) {
        guard let row = newWorkerDraftRows.first(where: { $0.rowId == rowId }),
              row.lookupProfile?.allowedActions.canIntakeEdit != false,
              row.lookupProfile?.piiRedacted != true else {
            return
        }
        intakeProfileEditRowId = rowId
        intakeProfileEditError = nil
        intakeProfileEditConflictBanner = nil
        intakeProfileEditSaving = false
    }

    public func closeIntakeProfileEdit() {
        intakeProfileEditRowId = nil
        intakeProfileEditError = nil
        intakeProfileEditConflictBanner = nil
        intakeProfileEditSaving = false
    }

    private func ensureStickyCreateIdempotencyKey(forRowId rowId: String, fingerprint: String) -> String {
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else {
            return UUID().uuidString.lowercased()
        }
        var copy = newWorkerDraftRows[idx]
        let prevFingerprint = directEntryCreatePayloadFingerprintByRow[rowId]
        if let existing = copy.createIdempotencyKey, !existing.isEmpty,
           (prevFingerprint == nil || prevFingerprint == fingerprint) {
            directEntryCreatePayloadFingerprintByRow[rowId] = fingerprint
            return existing
        }
        let fresh = UUID().uuidString.lowercased()
        copy.createIdempotencyKey = fresh
        directEntryCreatePayloadFingerprintByRow[rowId] = fingerprint
        newWorkerDraftRows[idx] = copy
        persistDraftRowsIfAuthenticated()
        return fresh
    }

    private func ensureStickyPatchIdempotencyKey(forRowId rowId: String, fingerprint: String) -> String {
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else {
            return UUID().uuidString.lowercased()
        }
        var copy = newWorkerDraftRows[idx]
        let prevFingerprint = directEntryPatchPayloadFingerprintByRow[rowId]
        if let existing = copy.patchIdempotencyKey, !existing.isEmpty,
           (prevFingerprint == nil || prevFingerprint == fingerprint) {
            directEntryPatchPayloadFingerprintByRow[rowId] = fingerprint
            return existing
        }
        let fresh = UUID().uuidString.lowercased()
        copy.patchIdempotencyKey = fresh
        directEntryPatchPayloadFingerprintByRow[rowId] = fingerprint
        newWorkerDraftRows[idx] = copy
        persistDraftRowsIfAuthenticated()
        return fresh
    }

    private func ensureStickyAttachIdempotencyKey(forRowId rowId: String, fingerprint: String) -> String {
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else {
            return UUID().uuidString.lowercased()
        }
        var copy = newWorkerDraftRows[idx]
        let prevFingerprint = directEntryAttachPayloadFingerprintByRow[rowId]
        if let existing = copy.attachIdempotencyKey, !existing.isEmpty,
           (prevFingerprint == nil || prevFingerprint == fingerprint) {
            directEntryAttachPayloadFingerprintByRow[rowId] = fingerprint
            return existing
        }
        let fresh = UUID().uuidString.lowercased()
        copy.attachIdempotencyKey = fresh
        directEntryAttachPayloadFingerprintByRow[rowId] = fingerprint
        newWorkerDraftRows[idx] = copy
        persistDraftRowsIfAuthenticated()
        return fresh
    }

    public func patchIntakeWorkerProfile(
        rowId: String,
        input: WorkerProfilePersonalEditInput
    ) async -> Bool {
        guard !intakeProfileEditSaving else { return false }
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else { return false }
        let row = newWorkerDraftRows[idx]
        guard row.lookupProfile?.allowedActions.canIntakeEdit != false,
              row.lookupProfile?.piiRedacted != true else {
            intakeProfileEditError = BackendHttpClient.codeMessagesVi["WORKER_PROFILE_ACCESS_DENIED"]
                ?? "Hồ sơ gốc này thuộc dự án khác nên bạn chưa thể xem chi tiết hoặc chỉnh sửa thông tin cá nhân tại bước này. Hãy gắn người lao động vào dự án trước rồi cập nhật sau nếu cần."
            return false
        }
        guard let workerId = row.workerId?.trimmingCharacters(in: .whitespacesAndNewlines), !workerId.isEmpty else {
            intakeProfileEditError = "Không tìm thấy mã hồ sơ gốc để cập nhật."
            return false
        }
        let baseline = row.lookupProfile
        let expectedVersion = max(1, row.profileVersion ?? baseline?.version ?? 1)
        let cleanName = input.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            intakeProfileEditError = "Họ và tên không được để trống."
            return false
        }

        // Build diff patch strictly omitting `national_id`
        var patch: [String: Any] = [:]
        var fingerprintParts: [String] = ["v:\(expectedVersion)"]
        if cleanName != (baseline?.displayName ?? row.hoTen).trimmingCharacters(in: .whitespacesAndNewlines) {
            patch["display_name"] = cleanName
            fingerprintParts.append("name:\(cleanName)")
        }
        let dobIso = DirectEntryContract.normalizeIsoDate(input.dateOfBirth) ?? ""
        let baseDobIso = DirectEntryContract.normalizeIsoDate(baseline?.dateOfBirth ?? row.ngaySinh) ?? ""
        if dobIso != baseDobIso {
            patch["date_of_birth"] = dobIso.isEmpty ? NSNull() : dobIso
            fingerprintParts.append("dob:\(dobIso)")
        }
        let genderEnum = DirectEntryContract.normalizeWorkerIdentityGender(input.gender) ?? ""
        let baseGenderEnum = DirectEntryContract.normalizeWorkerIdentityGender(baseline?.gender ?? row.gioiTinh) ?? ""
        if genderEnum != baseGenderEnum {
            patch["gender"] = genderEnum.isEmpty ? NSNull() : genderEnum
            fingerprintParts.append("gender:\(genderEnum)")
        }
        let originalPhone = baseline?.phone ?? (row.phoneMasked ? row.maskedPhoneDisplay : row.sdt)
        let originalPhoneMasked = HrpMaskedPhone.isMasked(
            originalPhone,
            phoneMaskedFlag: baseline?.phoneMasked == true || row.phoneMasked
        )
        let cleanPhone = input.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        if !originalPhoneMasked && cleanPhone.contains("*") {
            intakeProfileEditError = BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên."
            return false
        }
        let sanitizedPhone = DirectEntryService.sanitizePhoneForRootPatch(
            input: cleanPhone,
            originalPhone: originalPhone,
            originalPhoneMasked: originalPhoneMasked
        )
        let basePhone = (originalPhone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if sanitizedPhone.shouldInclude, let phoneVal = sanitizedPhone.value {
            let newPhoneStr = (phoneVal as? String) ?? ""
            if originalPhoneMasked || newPhoneStr != basePhone {
                patch["phone"] = phoneVal
                fingerprintParts.append("phone:\(newPhoneStr)")
            }
        }
        let cleanAddr = input.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseAddr = (baseline?.address ?? row.queQuan).trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanAddr != baseAddr {
            patch["address"] = cleanAddr.isEmpty ? NSNull() : cleanAddr
            fingerprintParts.append("addr:\(cleanAddr)")
        }
        let issuedIso = DirectEntryContract.normalizeIsoDate(input.nationalIdIssuedAt) ?? ""
        let baseIssuedIso = DirectEntryContract.normalizeIsoDate(baseline?.nationalIdIssuedAt ?? row.ngayCap) ?? ""
        if issuedIso != baseIssuedIso {
            patch["national_id_issued_at"] = issuedIso.isEmpty ? NSNull() : issuedIso
            fingerprintParts.append("issued_at:\(issuedIso)")
        }
        let cleanPlace = input.nationalIdIssuedPlace.trimmingCharacters(in: .whitespacesAndNewlines)
        let basePlace = (baseline?.nationalIdIssuedPlace ?? row.noiCapCccd).trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanPlace != basePlace {
            patch["national_id_issued_place"] = cleanPlace.isEmpty ? NSNull() : cleanPlace
            fingerprintParts.append("issued_place:\(cleanPlace)")
        }

        guard !patch.isEmpty else {
            intakeProfileEditError = "Chưa có thay đổi thông tin cá nhân nào để lưu."
            return false
        }

        let fingerprint = fingerprintParts.joined(separator: "|")
        let idemKey = ensureStickyPatchIdempotencyKey(forRowId: rowId, fingerprint: fingerprint)
        let expectedSessionGen = sessionGeneration

        intakeProfileEditSaving = true
        intakeProfileEditError = nil
        intakeProfileEditConflictBanner = nil
        defer {
            if sessionGeneration == expectedSessionGen {
                intakeProfileEditSaving = false
            }
        }

        let res = await directEntryService.patchWorkerProfile(
            workerId: workerId,
            expectedVersion: expectedVersion,
            patch: patch,
            idempotencyKey: idemKey,
            originalPhone: originalPhone,
            originalPhoneMasked: originalPhoneMasked
        )
        guard !Task.isCancelled, sessionGeneration == expectedSessionGen else { return false }

        switch res {
        case .success(let patchRes, _):
            if let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                var updated = newWorkerDraftRows[curIdx]
                updated.lookupProfile = patchRes.profile
                updated.profileVersion = patchRes.version
                updated.workerCode = patchRes.profile.workerCode
                updated.hoTen = patchRes.profile.displayName
                updated.ngaySinh = HrpDateFormatting.isoToDisplay(patchRes.profile.dateOfBirth)
                updated.gioiTinh = Self.workerIdentityGenderToUi(patchRes.profile.gender)
                let resPhoneMasked = HrpMaskedPhone.isMasked(patchRes.profile.phone, phoneMaskedFlag: patchRes.profile.phoneMasked)
                updated.phoneMasked = resPhoneMasked
                updated.maskedPhoneDisplay = resPhoneMasked ? patchRes.profile.phone : nil
                updated.sdt = resPhoneMasked ? "" : (patchRes.profile.phone ?? "")
                updated.queQuan = patchRes.profile.address ?? ""
                updated.ngayCap = HrpDateFormatting.isoToDisplay(patchRes.profile.nationalIdIssuedAt)
                updated.noiCapCccd = patchRes.profile.nationalIdIssuedPlace ?? ""
                updated.patchIdempotencyKey = nil
                newWorkerDraftRows[curIdx] = updated
                directEntryPatchPayloadFingerprintByRow.removeValue(forKey: rowId)
                persistDraftRowsIfAuthenticated()
            }
            showBanner("Đã cập nhật thông tin cá nhân hồ sơ gốc (\(patchRes.profile.workerCode)).")
            return true

        case .failure(let message, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 && (codeUpper == "VERSION_CONFLICT" || codeUpper.contains("CONFLICT")) {
                // Refresh latest version without overwriting the user's unsaved edits in the sheet
                let refreshRes = await directEntryService.fetchWorkerProfileDetail(workerId: workerId, includeRevisions: false)
                guard !Task.isCancelled, sessionGeneration == expectedSessionGen else { return false }
                var latestVer = expectedVersion + 1
                if case .success(let refreshed, _) = refreshRes,
                   let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                    latestVer = refreshed.version
                    var updated = newWorkerDraftRows[curIdx]
                    updated.profileVersion = refreshed.version
                    updated.lookupProfile = WorkerProfileSummary(
                        workerId: refreshed.workerId,
                        workerCode: refreshed.workerCode,
                        identityStatus: refreshed.identityStatus,
                        displayName: refreshed.displayName,
                        dateOfBirth: refreshed.dateOfBirth,
                        gender: refreshed.gender,
                        phone: refreshed.phone,
                        phoneMasked: refreshed.phoneMasked,
                        address: refreshed.address,
                        nationalIdKind: refreshed.nationalIdKind,
                        nationalId: refreshed.nationalId,
                        nationalIdMasked: refreshed.nationalIdMasked,
                        cccdRef: refreshed.cccdRef,
                        nationalIdIssuedAt: refreshed.nationalIdIssuedAt,
                        nationalIdIssuedPlace: refreshed.nationalIdIssuedPlace,
                        version: refreshed.version,
                        cccdLocked: refreshed.cccdLocked,
                        createdAt: refreshed.createdAt,
                        updatedAt: refreshed.updatedAt,
                        allowedActions: refreshed.allowedActions,
                        episodeCount: refreshed.episodeCount,
                        activeEpisodes: refreshed.episodes,
                        loanHomeCandidates: refreshed.loanHomeCandidates,
                        piiRedacted: refreshed.piiRedacted,
                        createdByDisplayName: refreshed.createdByDisplayName
                    )
                    updated.patchIdempotencyKey = nil
                    newWorkerDraftRows[curIdx] = updated
                    directEntryPatchPayloadFingerprintByRow.removeValue(forKey: rowId)
                    persistDraftRowsIfAuthenticated()
                }
                intakeProfileEditConflictBanner = "Hồ sơ gốc đã cập nhật lên phiên bản v\(latestVer) trên máy chủ. Nội dung bạn vừa sửa vẫn được giữ nguyên — vui lòng kiểm tra và bấm Lưu lại."
            } else if codeUpper == "IDEMPOTENCY_CONFLICT" {
                if let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                    newWorkerDraftRows[curIdx].patchIdempotencyKey = nil
                    directEntryPatchPayloadFingerprintByRow.removeValue(forKey: rowId)
                    persistDraftRowsIfAuthenticated()
                }
                intakeProfileEditError = message
            } else {
                intakeProfileEditError = message
            }
            return false
        }
    }

    @discardableResult
    public func applyScannedCccdQr(rowId: String, rawQr: String, onlyEmptyFields: Bool = false) -> Bool {
        guard let parsed = CccdQrDecoder.parse(rawQr) else {
            return false
        }
        return applyDecodedCccdData(rowId: rowId, data: parsed, onlyEmptyFields: onlyEmptyFields)
    }

    @discardableResult
    public func applyDecodedCccdData(rowId: String, data: CccdQrData, onlyEmptyFields: Bool = false) -> Bool {
        guard let idx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else {
            return false
        }
        let before = newWorkerDraftRows[idx]
        if !isWorkerIdentityLegacyFallback && before.lookupStatus == .existing {
            return false
        }
        let updated = CccdQrDecoder.applyToDraft(before, qrData: data, onlyEmptyFields: onlyEmptyFields)
        guard updated != before else {
            return false
        }
        newWorkerDraftRows[idx] = updated
        persistDraftRowsIfAuthenticated()
        if updated.soCccd != before.soCccd {
            handleDraftCccdChanged(rowId: rowId, previousRaw: before.soCccd, currentRaw: updated.soCccd)
        }
        let summaryName = updated.hoTen.isEmpty ? data.soCccd : "\(data.soCccd) - \(updated.hoTen)"
        showBanner("Đã điền tự động CCCD: \(summaryName)")
        return true
    }

    public func addAttachmentToDraftRow(
        rowId: String,
        docType: String,
        attachment: LocalAttachmentItem
    ) {
        updateNewWorkerDraftRow(rowId: rowId) { draft in
            switch docType {
            case DirectEntryContract.docTypeWorkerPortrait:
                draft.portraitFile = attachment
            case DirectEntryContract.docTypeCccdFront:
                draft.cccdFrontFile = attachment
            case DirectEntryContract.docTypeCccdBack:
                draft.cccdBackFile = attachment
            default:
                draft.contractFiles.append(attachment)
            }
        }
    }

    public func removeSingleAttachmentFromDraftRow(rowId: String, docType: String) {
        updateNewWorkerDraftRow(rowId: rowId) { draft in
            switch docType {
            case DirectEntryContract.docTypeWorkerPortrait:
                draft.portraitFile = nil
            case DirectEntryContract.docTypeCccdFront:
                draft.cccdFrontFile = nil
            case DirectEntryContract.docTypeCccdBack:
                draft.cccdBackFile = nil
            default:
                break
            }
        }
    }

    public func removeContractAttachmentFromDraftRow(rowId: String, attachmentId: String) {
        updateNewWorkerDraftRow(rowId: rowId) { draft in
            draft.contractFiles.removeAll(where: { $0.id == attachmentId })
        }
    }

    public func loadDirectEntryAssigneeOptions(force: Bool = false, allowForDirectEdit: Bool = false) async {
        guard isAuthenticated,
              let user = currentUser,
              (user.canLoadDirectEntryCatalog || allowForDirectEdit),
              captureSessionToken() != nil else {
            directEntryOptions = DirectEntryAssigneeOptions()
            directEntryService.clearCatalogCache()
            return
        }
        if !force && !directEntryOptions.catalogProjects.isEmpty {
            return
        }
        await runDeduplicatedSessionTask(key: "catalog", force: force) { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            let res = await self.directEntryService.fetchAssigneeOptions()
            guard !Task.isCancelled, self.isSessionValid(token) else { return }
            if case .success(let opts, _) = res {
                self.directEntryOptions = opts
                if let user = self.currentUser {
                    let candidateKeys = [
                        user.selfRecruiterSuggestion ?? "",
                        self.myLeaveSummary?.account?.recruiterId ?? ""
                    ].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    if !candidateKeys.isEmpty,
                       let matchedRec = opts.catalogRecruiters.first(where: { rec in
                           candidateKeys.contains(where: { $0.caseInsensitiveCompare(rec.recruiterId) == .orderedSame })
                       }) {
                        self.applyResolvedCurrentUserFullNameIfNeeded(matchedRec.displayName)
                    }
                }
                if let defaultLabor = opts.catalogLaborTypes.first(where: {
                    $0.displayName.lowercased().contains("thời vụ") ||
                    $0.laborTypeKey.uppercased() == "TEMPORARY" ||
                    $0.laborTypeKey.uppercased().contains("SEASONAL")
                }) ?? opts.catalogLaborTypes.first {
                    for idx in self.newWorkerDraftRows.indices {
                        if self.newWorkerDraftRows[idx].laborTypeKey.isEmpty || self.newWorkerDraftRows[idx].laborTypeKey == "SEASONAL" {
                            self.newWorkerDraftRows[idx].laborTypeKey = defaultLabor.laborTypeKey
                            if self.newWorkerDraftRows[idx].nganhNghe.isEmpty || self.newWorkerDraftRows[idx].nganhNghe == "Thời vụ" {
                                self.newWorkerDraftRows[idx].nganhNghe = defaultLabor.displayName
                            }
                        }
                    }
                }
            }
        }
    }

    public func refreshOwnSubmissions(reset: Bool = true) async {
        guard isAuthenticated,
              let user = currentUser,
              (user.canAccessNewWorkerEntry || user.safeAllowedWorkerTabs.contains("uploader") || user.hasCapability("submission_read")),
              let token = captureSessionToken() else {
            ownSubmissionsFetchGeneration &+= 1
            cancelInFlightTasksWithPrefix("own_submissions:")
            ownSubmissions = []
            ownSubmissionsNextCursor = nil
            ownSubmissionsHasMore = false
            directEntryHistoryBatches = []
            ownSubmissionsErrorMessage = nil
            isLoadingOwnSubmissions = false
            return
        }
        let targetCursor: String? = reset ? nil : ownSubmissionsNextCursor
        if !reset && (targetCursor == nil || !ownSubmissionsHasMore || isLoadingOwnSubmissions) {
            return
        }
        if reset {
            cancelInFlightTasksWithPrefix("own_submissions:cursor:")
        }
        let dedupeKey = reset ? "own_submissions:first" : "own_submissions:cursor:\(targetCursor ?? "")"
        let compositeKey = "gen:\(token.generation):uid:\(token.userId.lowercased()):\(dedupeKey)"
        if inFlightTasks[compositeKey] == nil {
            ownSubmissionsFetchGeneration &+= 1
        }
        let expectedFetchGen = ownSubmissionsFetchGeneration
        await runDeduplicatedSessionTask(key: dedupeKey) { [weak self] token in
            guard let self,
                  self.isSessionValid(token),
                  self.ownSubmissionsFetchGeneration == expectedFetchGen else {
                return
            }
            self.isLoadingOwnSubmissions = true
            if reset {
                self.ownSubmissionsErrorMessage = nil
            }
            let res = await self.directEntryService.listOwnSubmissions(pageSize: 20, cursor: targetCursor)
            guard !Task.isCancelled,
                  self.isSessionValid(token),
                  self.ownSubmissionsFetchGeneration == expectedFetchGen,
                  (reset || self.ownSubmissionsNextCursor == targetCursor) else {
                return
            }
            self.isLoadingOwnSubmissions = false
            switch res {
            case .success(let page, _):
                if reset {
                    self.ownSubmissions = page.items
                } else {
                    let existingIds = Set(self.ownSubmissions.map { $0.submissionIdUuid.isEmpty ? String($0.batchId) : $0.submissionIdUuid })
                    let appended = page.items.filter {
                        let key = $0.submissionIdUuid.isEmpty ? String($0.batchId) : $0.submissionIdUuid
                        return !existingIds.contains(key)
                    }
                    self.ownSubmissions.append(contentsOf: appended)
                }
                self.ownSubmissionsNextCursor = page.nextCursor
                self.ownSubmissionsHasMore = page.hasMore
                self.directEntryHistoryBatches = self.ownSubmissions
                self.ownSubmissionsErrorMessage = nil
            case .failure(let message, _, _, _):
                guard !res.isCancelledRequest else { return }
                if reset {
                    self.ownSubmissions = []
                    self.ownSubmissionsNextCursor = nil
                    self.ownSubmissionsHasMore = false
                    self.directEntryHistoryBatches = []
                }
                self.ownSubmissionsErrorMessage = message
            }
        }
    }

    public func loadMoreOwnSubmissions() async {
        await refreshOwnSubmissions(reset: false)
    }

    public func loadDirectEntryBatchHistory() async {
        await refreshOwnSubmissions(reset: true)
    }

    /// Submits valid rows in `newWorkerDraftRows`.
    /// - Phase 4 (default when server supports `/worker-profiles/*`): runs sequential per-row Step 1 (if needed) -> Step 2 attach -> upload docs, NEVER calling `batch-commit`. Succeeded rows are removed; failed rows stay in draft with sticky idempotency keys & inline errors.
    /// - Prod 404 legacy fallback (`directEntryService.isWorkerIdentityUnavailable == true`): falls back cleanly to `submitBatch` (`batches/full-profile` `worker-profile/1.2`).
    public func submitNewWorkerDraftBatch(confirmedDuplicates: Bool = false) async {
        guard !isSubmittingNewWorkers else { return }
        guard let token = captureSessionToken(),
              let user = currentUser,
              user.canAccessNewWorkerEntry else {
            return
        }
        let effectiveLegacyMode = directEntryService.isWorkerIdentityUnavailable || isWorkerIdentityLegacyFallback
        if directEntryService.isWorkerIdentityUnavailable {
            isWorkerIdentityLegacyFallback = true
        }
        if !DirectEntryService.temporaryLoanIntakeEnabled {
            var didSanitize = false
            for idx in newWorkerDraftRows.indices where newWorkerDraftRows[idx].assignmentKind != "STANDARD" || newWorkerDraftRows[idx].loanHomeEntryId != nil {
                Self.sanitizeDraftAssignmentIfDisabled(&newWorkerDraftRows[idx])
                didSanitize = true
            }
            if didSanitize {
                persistDraftRowsIfAuthenticated()
            }
        }
        let validRows = newWorkerDraftRows.filter { $0.isReadyForIntake(isLegacyMode: effectiveLegacyMode) }
        if validRows.isEmpty {
            let firstErr = newWorkerDraftRows.lazy
                .compactMap { $0.validateIntakeError(isLegacyMode: effectiveLegacyMode) }
                .first
            showBanner(
                firstErr ?? "Vui lòng tra cứu CCCD (12 chữ số) và hoàn tất thông tin bắt buộc trước khi lưu.",
                isError: true
            )
            return
        }
        if validRows.contains(where: { $0.effectiveSourceMode == .ctv && !DirectEntryCatalogCollaborator.isValidId($0.collaboratorId) }) {
            showBanner("Vui lòng chọn Cộng tác viên (CTV) đang hoạt động.", isError: true)
            return
        }

        isSubmittingNewWorkers = true
        defer {
            if isSessionValid(token) {
                isSubmittingNewWorkers = false
            }
        }

        if effectiveLegacyMode {
            await submitLegacyFullProfileBatch(validRows: validRows, confirmedDuplicates: confirmedDuplicates, token: token)
            return
        }

        // Phase 4 canonical sequential submission (NEVER calls `batch-commit`)
        showDuplicateConfirmDialog = false
        pendingDuplicateConfirmCandidates = []

        var succeededRowIds: Set<String> = []
        var failedMessages: [String] = []
        let canUploadDocs = currentUser?.hasCapability("document_upload") == true

        for snapshotRow in validRows {
            guard !Task.isCancelled, isSessionValid(token) else { return }
            let rowId = snapshotRow.rowId
            guard let rowIndex = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) else { continue }
            var row = newWorkerDraftRows[rowIndex]
            directEntryRowErrors.removeValue(forKey: rowId)

            if let intakeErr = row.validateIntakeError(isLegacyMode: false) {
                directEntryRowErrors[rowId] = intakeErr
                failedMessages.append(intakeErr)
                continue
            }

            let ownCccdDigits = row.soCccd.filter { $0.isASCII && $0.isNumber }
            let skipOwnCccd = row.allowWithoutNationalId && ownCccdDigits.isEmpty
            let normalizedOwnCccd: String?
            if skipOwnCccd {
                normalizedOwnCccd = nil
            } else {
                guard let cccd = DirectEntryContract.normalizeCccd12(row.soCccd) else {
                    let err = BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                        ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ)."
                    directEntryRowErrors[rowId] = err
                    failedMessages.append(err)
                    continue
                }
                normalizedOwnCccd = cccd
            }

            // Step 1: Create canonical worker profile if not yet resolved
            var resolvedWorkerId = (row.workerId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if resolvedWorkerId.isEmpty {
                let cleanName = row.hoTen.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanName.isEmpty else {
                    let err = "Vui lòng nhập họ và tên người lao động để tạo hồ sơ gốc."
                    directEntryRowErrors[rowId] = err
                    failedMessages.append(err)
                    continue
                }
                let createFingerprint = [
                    normalizedOwnCccd ?? "",
                    row.allowWithoutNationalId ? "ALLOW_NO_CCCD" : "REQUIRE_CCCD",
                    cleanName,
                    DirectEntryContract.normalizeIsoDate(row.ngaySinh) ?? "",
                    DirectEntryContract.normalizeWorkerIdentityGender(row.gioiTinh) ?? "",
                    row.sdt.trimmingCharacters(in: .whitespacesAndNewlines),
                    row.queQuan.trimmingCharacters(in: .whitespacesAndNewlines),
                    DirectEntryContract.normalizeIsoDate(row.ngayCap) ?? "",
                    row.noiCapCccd.trimmingCharacters(in: .whitespacesAndNewlines)
                ].joined(separator: "|")
                let createKey = ensureStickyCreateIdempotencyKey(forRowId: rowId, fingerprint: createFingerprint)

                let createRes = await directEntryService.createWorkerProfile(
                    nationalId: normalizedOwnCccd,
                    displayName: cleanName,
                    dateOfBirth: row.ngaySinh,
                    gender: row.gioiTinh,
                    phone: row.sdt,
                    address: row.queQuan,
                    nationalIdIssuedAt: row.ngayCap,
                    nationalIdIssuedPlace: row.noiCapCccd,
                    allowWithoutNationalId: row.allowWithoutNationalId,
                    idempotencyKey: createKey
                )
                guard !Task.isCancelled, isSessionValid(token) else { return }

                if directEntryService.isWorkerIdentityUnavailable {
                    isWorkerIdentityLegacyFallback = true
                    let remainingValid = validRows.filter { !succeededRowIds.contains($0.rowId) }
                    await submitLegacyFullProfileBatch(validRows: remainingValid, confirmedDuplicates: confirmedDuplicates, token: token)
                    return
                }

                switch createRes {
                case .success(let created, _):
                    resolvedWorkerId = created.profile.workerId
                    if let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                        var updated = newWorkerDraftRows[curIdx]
                        updated.workerId = created.profile.workerId
                        updated.workerCode = created.profile.workerCode
                        updated.profileVersion = created.profile.version
                        updated.lookupProfile = created.profile
                        updated.lookupStatus = .existing
                        updated.lookupErrorMessage = nil
                        updated.reconciliationMessage = nil
                        newWorkerDraftRows[curIdx] = updated
                        row = updated
                        persistDraftRowsIfAuthenticated()
                    }
                case .failure(let message, _, let errorCode, _):
                    let codeUpper = (errorCode ?? "").uppercased()
                    if codeUpper == "WORKER_IDENTITY_REVIEW_REQUIRED" {
                        let guidance = workerReviewHoldGuidanceMessage(detail: message)
                        if let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                            newWorkerDraftRows[curIdx].lookupStatus = .needsReconciliation
                            newWorkerDraftRows[curIdx].reconciliationMessage = guidance
                            persistDraftRowsIfAuthenticated()
                        }
                        directEntryRowErrors[rowId] = guidance
                        failedMessages.append(guidance)
                    } else {
                        if codeUpper == "IDEMPOTENCY_CONFLICT",
                           let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                            newWorkerDraftRows[curIdx].createIdempotencyKey = nil
                            directEntryCreatePayloadFingerprintByRow.removeValue(forKey: rowId)
                            persistDraftRowsIfAuthenticated()
                        }
                        directEntryRowErrors[rowId] = message
                        failedMessages.append(message)
                    }
                    continue
                }
            }

            // Step 2: Attach worker profile to project
            let resolvedProjectId = resolveAttachProjectId(for: row)
            let resolvedRecruiterId = resolveAttachRecruiterId(for: row)
            let resolvedLaborType = resolveAttachLaborType(for: row)
            let resolvedFirstWorkIso = DirectEntryContract.normalizeIsoDate(row.ngayVaoLam) ?? ""
            let resolvedProviderType: String = {
                switch row.effectiveSourceMode {
                case .hrpDirect: return "hrp"
                case .vendor: return "vendor"
                case .ctv: return "ctv"
                }
            }()
            let resolvedCollaboratorId: String? = row.effectiveSourceMode == .ctv
                ? row.collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines)
                : nil
            let resolvedEmploymentStatus: String = {
                let st = row.trangThai.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if st == "unconfirmed" || st.contains("chờ việc") || st.contains("chưa xác nhận") {
                    return "UNCONFIRMED"
                }
                if st == "off" || st.contains("nghỉ") {
                    return "OFF"
                }
                return "ON"
            }()
            let resolvedPayment = buildAttachPaymentInput(for: row)

            let resolvedAssignmentKind = DirectEntryService.temporaryLoanIntakeEnabled
                ? row.assignmentKind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                : "STANDARD"
            let resolvedLoanHomeEntryId: String? = (DirectEntryService.temporaryLoanIntakeEnabled && row.isTemporaryLoan)
                ? row.loanHomeEntryId?.trimmingCharacters(in: .whitespacesAndNewlines)
                : nil
            let attachFingerprint = [
                resolvedWorkerId,
                resolvedProjectId,
                resolvedFirstWorkIso,
                resolvedRecruiterId,
                resolvedLaborType,
                resolvedProviderType,
                resolvedCollaboratorId ?? "",
                resolvedEmploymentStatus,
                resolvedAssignmentKind,
                resolvedLoanHomeEntryId ?? "",
                row.isBorrowedId ? "BORROWED_1" : "BORROWED_0",
                row.isBorrowedId ? row.borrowedHolderFullName.trimmingCharacters(in: .whitespacesAndNewlines) : "",
                row.isBorrowedId ? row.borrowedHolderCccd.trimmingCharacters(in: .whitespacesAndNewlines) : "",
                row.ghiChu.trimmingCharacters(in: .whitespacesAndNewlines),
                resolvedPayment.state,
                resolvedPayment.accountNumber ?? "",
                resolvedPayment.bankId ?? "",
                resolvedPayment.bankName ?? "",
                resolvedPayment.accountHolderName ?? ""
            ].joined(separator: "|")
            let attachKey = ensureStickyAttachIdempotencyKey(forRowId: rowId, fingerprint: attachFingerprint)

            let attachRes = await directEntryService.attachWorkerProfileToProject(
                workerId: resolvedWorkerId,
                projectId: resolvedProjectId,
                firstWorkDate: resolvedFirstWorkIso,
                recruiterId: resolvedRecruiterId,
                laborType: resolvedLaborType,
                teamId: nil,
                providerType: resolvedProviderType,
                collaboratorId: resolvedCollaboratorId,
                employmentStatus: resolvedEmploymentStatus,
                leaveDate: nil,
                leaveReasonText: nil,
                generalNote: row.ghiChu,
                payment: resolvedPayment,
                submissionState: "SUBMITTED",
                assignmentKind: resolvedAssignmentKind.isEmpty ? nil : resolvedAssignmentKind,
                loanHomeEntryId: resolvedLoanHomeEntryId,
                isBorrowedId: row.isBorrowedId,
                borrowedHolderFullName: row.isBorrowedId ? row.borrowedHolderFullName : nil,
                borrowedHolderCccd: row.isBorrowedId ? row.borrowedHolderCccd : nil,
                idempotencyKey: attachKey
            )
            guard !Task.isCancelled, isSessionValid(token) else { return }

            switch attachRes {
            case .success(let attachResult, _):
                if canUploadDocs,
                   let entryIdUuid = attachResult.entryId?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !entryIdUuid.isEmpty {
                    await uploadDraftRowDocuments(row: row, entryIdUuid: entryIdUuid, token: token)
                    guard !Task.isCancelled, isSessionValid(token) else { return }
                }
                succeededRowIds.insert(rowId)
                directEntryRowErrors.removeValue(forKey: rowId)
                directEntryLookupTasks.removeValue(forKey: rowId)?.cancel()
                directEntryCreatePayloadFingerprintByRow.removeValue(forKey: rowId)
                directEntryPatchPayloadFingerprintByRow.removeValue(forKey: rowId)
                directEntryAttachPayloadFingerprintByRow.removeValue(forKey: rowId)

            case .failure(let message, _, let errorCode, _):
                let codeUpper = (errorCode ?? "").uppercased()
                if codeUpper == "WORKER_IDENTITY_REVIEW_REQUIRED" {
                    let guidance = workerReviewHoldGuidanceMessage(detail: message)
                    if let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                        newWorkerDraftRows[curIdx].lookupStatus = .needsReconciliation
                        newWorkerDraftRows[curIdx].reconciliationMessage = guidance
                        persistDraftRowsIfAuthenticated()
                    }
                    directEntryRowErrors[rowId] = guidance
                    failedMessages.append(guidance)
                } else {
                    if codeUpper == "IDEMPOTENCY_CONFLICT",
                       let curIdx = newWorkerDraftRows.firstIndex(where: { $0.rowId == rowId }) {
                        newWorkerDraftRows[curIdx].attachIdempotencyKey = nil
                        directEntryAttachPayloadFingerprintByRow.removeValue(forKey: rowId)
                        persistDraftRowsIfAuthenticated()
                    }
                    directEntryRowErrors[rowId] = message
                    failedMessages.append(message)
                }
            }
        }

        guard !Task.isCancelled, isSessionValid(token) else { return }

        if !succeededRowIds.isEmpty {
            let remainingRows = newWorkerDraftRows.filter { !succeededRowIds.contains($0.rowId) }
            newWorkerDraftRows = remainingRows.isEmpty ? [NewWorkerEntryDraft()] : remainingRows
            persistDraftRowsIfAuthenticated()
        }

        let succeededCount = succeededRowIds.count
        let failedCount = failedMessages.count
        if succeededCount > 0 && failedCount == 0 {
            showBanner("Đã lưu thành công \(succeededCount) hồ sơ cấp mới.")
            await loadDirectEntryBatchHistory()
        } else if succeededCount > 0 && failedCount > 0 {
            showBanner(
                "Đã lưu thành công \(succeededCount) hồ sơ; còn \(failedCount) dòng lỗi cần kiểm tra lại.",
                isError: true
            )
            await loadDirectEntryBatchHistory()
        } else if let firstError = failedMessages.first {
            showBanner(firstError, isError: true)
        }
    }

    private func resolveAttachProjectId(for row: NewWorkerEntryDraft) -> String {
        let explicit = row.projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !explicit.isEmpty { return explicit }
        let disp = row.duAn.trimmingCharacters(in: .whitespacesAndNewlines)
        if let matched = directEntryOptions.catalogProjects.first(where: {
            $0.displayName.caseInsensitiveCompare(disp) == .orderedSame || $0.projectId == disp
        }) {
            return matched.projectId
        }
        return disp
    }

    private func resolveAttachRecruiterId(for row: NewWorkerEntryDraft) -> String {
        let explicit = row.recruiterId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !explicit.isEmpty { return explicit }
        let disp = row.nguoiTuyen.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetProvider = row.effectiveSourceMode.apiProviderType
        if let matched = directEntryOptions.catalogRecruiters.first(where: {
            $0.providerType.lowercased() == targetProvider && (
                $0.label.caseInsensitiveCompare(disp) == .orderedSame ||
                $0.displayName.caseInsensitiveCompare(disp) == .orderedSame ||
                $0.recruiterId == disp
            )
        }) {
            return matched.recruiterId
        }
        return disp
    }

    private func resolveAttachLaborType(for row: NewWorkerEntryDraft) -> String {
        let explicit = row.laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let disp = row.nganhNghe.trimmingCharacters(in: .whitespacesAndNewlines)
        if !explicit.isEmpty, let matched = directEntryOptions.catalogLaborTypes.first(where: {
            $0.laborTypeKey.caseInsensitiveCompare(explicit) == .orderedSame
        }) {
            return matched.laborTypeKey
        }
        if !disp.isEmpty, let matched = directEntryOptions.catalogLaborTypes.first(where: {
            $0.displayName.caseInsensitiveCompare(disp) == .orderedSame
        }) {
            return matched.laborTypeKey
        }
        if !explicit.isEmpty && explicit != "SEASONAL" {
            return explicit
        }
        if let defaultLabor = directEntryOptions.catalogLaborTypes.first(where: {
            $0.displayName.lowercased().contains("thời vụ") ||
            $0.laborTypeKey.uppercased() == "TEMPORARY" ||
            $0.laborTypeKey.uppercased().contains("SEASONAL")
        }) ?? directEntryOptions.catalogLaborTypes.first {
            return defaultLabor.laborTypeKey
        }
        return explicit.isEmpty ? "TEMPORARY" : explicit
    }

    private func buildAttachPaymentInput(for row: NewWorkerEntryDraft) -> WorkerAttachPaymentInput {
        let accNum = row.soTaiKhoan.trimmingCharacters(in: .whitespacesAndNewlines)
        let bankName = row.nganHang.trimmingCharacters(in: .whitespacesAndNewlines)
        let holder = row.bankAccountHolder.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accNum.isEmpty || !bankName.isEmpty || !holder.isEmpty else {
            return WorkerAttachPaymentInput(state: "omitted")
        }
        let matchedBankId = directEntryOptions.catalogBanks.first(where: {
            $0.displayName.caseInsensitiveCompare(bankName) == .orderedSame
                || $0.bankId.caseInsensitiveCompare(bankName) == .orderedSame
        })?.bankId
        return WorkerAttachPaymentInput(
            state: "provided",
            accountNumber: accNum.isEmpty ? nil : accNum,
            bankId: matchedBankId,
            bankName: bankName.isEmpty ? nil : bankName,
            accountHolderName: holder.isEmpty ? nil : holder
        )
    }

    private func uploadDraftRowDocuments(
        row: NewWorkerEntryDraft,
        entryIdUuid: String,
        token: SessionRequestToken
    ) async {
        var currentEntryVersion: Int = 1
        if let portrait = row.portraitFile {
            let up = await directEntryService.uploadEntryDocumentAttachmentsWithVersion(
                entryIdUuid: entryIdUuid,
                docType: DirectEntryContract.docTypeWorkerPortrait,
                attachments: [portrait],
                initialEntryVersion: currentEntryVersion
            )
            guard !Task.isCancelled, isSessionValid(token) else { return }
            currentEntryVersion = up.nextEntryVersion
        }
        if let front = row.cccdFrontFile {
            let up = await directEntryService.uploadEntryDocumentAttachmentsWithVersion(
                entryIdUuid: entryIdUuid,
                docType: DirectEntryContract.docTypeCccdFront,
                attachments: [front],
                initialEntryVersion: currentEntryVersion
            )
            guard !Task.isCancelled, isSessionValid(token) else { return }
            currentEntryVersion = up.nextEntryVersion
        }
        if let back = row.cccdBackFile {
            let up = await directEntryService.uploadEntryDocumentAttachmentsWithVersion(
                entryIdUuid: entryIdUuid,
                docType: DirectEntryContract.docTypeCccdBack,
                attachments: [back],
                initialEntryVersion: currentEntryVersion
            )
            guard !Task.isCancelled, isSessionValid(token) else { return }
            currentEntryVersion = up.nextEntryVersion
        }
        if !row.contractFiles.isEmpty {
            let up = await directEntryService.uploadEntryDocumentAttachmentsWithVersion(
                entryIdUuid: entryIdUuid,
                docType: DirectEntryContract.docTypeEmploymentContract,
                attachments: row.contractFiles,
                initialEntryVersion: currentEntryVersion
            )
            guard !Task.isCancelled, isSessionValid(token) else { return }
            currentEntryVersion = up.nextEntryVersion
        }
    }

    private func submitLegacyFullProfileBatch(
        validRows: [NewWorkerEntryDraft],
        confirmedDuplicates: Bool,
        token: SessionRequestToken
    ) async {
        if !confirmedDuplicates {
            let checkRes = await directEntryService.checkDuplicates(drafts: validRows)
            guard !Task.isCancelled, isSessionValid(token) else { return }
            if case .success(let duplicates, _) = checkRes, !duplicates.isEmpty {
                pendingDuplicateConfirmCandidates = duplicates
                showDuplicateConfirmDialog = true
                return
            }
        }

        showDuplicateConfirmDialog = false
        pendingDuplicateConfirmCandidates = []

        let submitRes = await directEntryService.submitBatch(
            drafts: validRows,
            confirmDuplicates: confirmedDuplicates
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }

        switch submitRes {
        case .success(let outcome, _):
            let canUploadDocs = currentUser?.hasCapability("document_upload") == true
            if canUploadDocs {
                for row in validRows {
                    guard !Task.isCancelled, isSessionValid(token) else { return }
                    let entryIdUuid = outcome.entryIdUuidByRowId[row.rowId]
                        ?? outcome.entryIdByRowId[row.rowId].map { String($0) }
                    if let entryIdUuid, !entryIdUuid.isEmpty {
                        await uploadDraftRowDocuments(row: row, entryIdUuid: entryIdUuid, token: token)
                        guard !Task.isCancelled, isSessionValid(token) else { return }
                    }
                }
            }

            guard !Task.isCancelled, isSessionValid(token) else { return }
            let savedRowIdSet = Set(validRows.map { $0.rowId })
            let remainingRows = newWorkerDraftRows.filter { !savedRowIdSet.contains($0.rowId) }
            newWorkerDraftRows = remainingRows.isEmpty ? [NewWorkerEntryDraft()] : remainingRows
            persistDraftRowsIfAuthenticated()

            showBanner("Đã lưu thành công \(outcome.createdCount) hồ sơ cấp mới.")
            await loadDirectEntryBatchHistory()

        case .failure(let message, _, _, _):
            showBanner(message, isError: true)
        }
    }

    // MARK: - Workers Management Actions

    /// Extracts 9 or 12 ASCII digits if the trimmed search query (ignoring spaces/dashes/dots) represents a CMND/CCCD.
    public static func extractNationalIdSearchDigits(_ raw: String) -> String? {
        let cleaned = raw
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard (cleaned.count == 9 || cleaned.count == 12),
              cleaned.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }) else {
            return nil
        }
        return cleaned
    }

    public func selectWorkerScope(_ scope: String) {
        let allowedKeys = visibleWorkerTabs.map(\.key)
        let trimmed = scope.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard allowedKeys.contains(trimmed) else { return }
        guard selectedWorkerScope != trimmed else { return }
        selectedWorkerScope = trimmed
        activeTransferDeepLinkEntryId = nil
        activeTransferDeepLinkProjectId = nil
        Task { await loadWorkers(resetPage: true) }
    }

    public func selectWorkerSourceFilter(_ filter: WorkerDirectorySourceFilter) {
        guard workerSourceFilter != filter else { return }
        workerSourceFilter = filter
        activeTransferDeepLinkEntryId = nil
        activeTransferDeepLinkProjectId = nil
        Task { await loadWorkers(resetPage: true) }
    }

    public func selectWorkerBorrowedIdOnly(_ enabled: Bool) {
        guard workerBorrowedIdOnly != enabled else { return }
        workerBorrowedIdOnly = enabled
        activeTransferDeepLinkEntryId = nil
        activeTransferDeepLinkProjectId = nil
        Task { await loadWorkers(resetPage: true) }
    }

    public func loadWorkers(resetPage: Bool = false, force: Bool = false) async {
        guard captureSessionToken() != nil else {
            selectedWorkerScope = ""
            workers = []
            workersTotalCount = 0
            workersPage = 1
            workersTotalPages = 1
            workersHasMore = false
            workersNextCursor = nil
            activeWorkerSearchWorkerId = nil
            isLoadingWorkers = false
            return
        }
        let allowedKeys = visibleWorkerTabs.map(\.key)
        guard !allowedKeys.isEmpty else {
            selectedWorkerScope = ""
            workers = []
            workersTotalCount = 0
            workersPage = 1
            workersTotalPages = 1
            workersHasMore = false
            workersNextCursor = nil
            activeWorkerSearchWorkerId = nil
            isLoadingWorkers = false
            return
        }
        let trimmedRequested = selectedWorkerScope.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let resolvedScope: String
        if trimmedRequested.isEmpty {
            resolvedScope = allowedKeys[0]
            selectedWorkerScope = resolvedScope
        } else if allowedKeys.contains(trimmedRequested) {
            resolvedScope = trimmedRequested
            selectedWorkerScope = resolvedScope
        } else {
            workers = []
            workersTotalCount = 0
            workersTotalPages = 1
            workersHasMore = false
            workersNextCursor = nil
            activeWorkerSearchWorkerId = nil
            isLoadingWorkers = false
            return
        }

        if resetPage {
            workersPage = 1
            workersNextCursor = nil
        }
        let targetSearch = workerSearchQuery
        let targetProject = workerProjectFilter
        let targetStatus = workerStatusFilter
        let targetSource = workerSourceFilter
        let targetBorrowedIdOnly = workerBorrowedIdOnly
        let dedupeKey = "workers:\(resolvedScope):\(targetSearch):\(targetProject):\(targetStatus):\(targetSource.rawValue):\(targetBorrowedIdOnly ? 1 : 0)"

        await runDeduplicatedSessionTask(key: dedupeKey, force: force) { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            self.isLoadingWorkers = true
            defer {
                if self.isSessionValid(token) {
                    self.isLoadingWorkers = false
                }
            }

            // Smart search: 9 or 12 ASCII digits -> POST /worker-profiles/search (ZERO CCCD in URL query!)
            if let cccdDigits = Self.extractNationalIdSearchDigits(targetSearch),
               !self.directEntryService.isWorkerIdentityUnavailable {
                let searchRes = await self.directEntryService.searchWorkerProfiles(
                    query: cccdDigits,
                    pageSize: 20,
                    offset: 0
                )
                guard !Task.isCancelled,
                      self.isSessionValid(token),
                      self.selectedWorkerScope == resolvedScope,
                      self.workerSearchQuery == targetSearch,
                      self.workerProjectFilter == targetProject,
                      self.workerStatusFilter == targetStatus,
                      self.workerSourceFilter == targetSource,
                      self.workerBorrowedIdOnly == targetBorrowedIdOnly else {
                    return
                }

                switch searchRes {
                case .success(let searchPage, _):
                    self.isWorkerIdentityLegacyFallback = false
                    if searchPage.items.isEmpty {
                        self.workers = []
                        self.workersTotalCount = 0
                        self.workersNextCursor = nil
                        self.workersHasMore = false
                        self.workersPage = 1
                        self.workersTotalPages = 1
                        self.activeWorkerSearchWorkerId = nil
                        return
                    }
                    if searchPage.items.count == 1, let firstHit = searchPage.items.first {
                        self.activeWorkerSearchWorkerId = firstHit.workerId
                        let workersRes = await self.repository.fetchWorkers(
                            scope: resolvedScope,
                            search: "",
                            project: targetProject,
                            status: targetStatus,
                            providerType: targetSource.queryValue ?? "",
                            cursor: nil,
                            pageSize: Self.leaveInboxPageSize,
                            workerId: firstHit.workerId,
                            borrowedIdOnly: targetBorrowedIdOnly
                        )
                        guard !Task.isCancelled,
                              self.isSessionValid(token),
                              self.selectedWorkerScope == resolvedScope,
                              self.workerSearchQuery == targetSearch else {
                            return
                        }
                        switch workersRes {
                        case .success(let data, _):
                            self.workers = data.items
                            self.workersTotalCount = data.total
                            self.workersNextCursor = data.nextCursor
                            self.workersHasMore = data.hasMore && !(data.nextCursor ?? "").isEmpty
                            self.workersPage = 1
                            self.workersTotalPages = self.workersHasMore ? 2 : 1
                        case .failure(let message, _, _, _):
                            guard !workersRes.isCancelledRequest else { return }
                            self.workers = []
                            self.workersTotalCount = 0
                            self.workersNextCursor = nil
                            self.workersHasMore = false
                            self.workersTotalPages = 1
                            self.showBanner(message, isError: true)
                        }
                        return
                    } else {
                        self.activeWorkerSearchWorkerId = nil
                        var merged: [WorkerItem] = []
                        var seenKeys: Set<String> = []
                        for hit in searchPage.items.prefix(5) {
                            let hitRes = await self.repository.fetchWorkers(
                                scope: resolvedScope,
                                search: "",
                                project: targetProject,
                                status: targetStatus,
                                providerType: targetSource.queryValue ?? "",
                                cursor: nil,
                                pageSize: Self.leaveInboxPageSize,
                                workerId: hit.workerId,
                                borrowedIdOnly: targetBorrowedIdOnly
                            )
                            guard !Task.isCancelled,
                                  self.isSessionValid(token),
                                  self.selectedWorkerScope == resolvedScope,
                                  self.workerSearchQuery == targetSearch else {
                                return
                            }
                            if case .success(let data, _) = hitRes {
                                for item in data.items where seenKeys.insert(item.canonicalDedupeKey).inserted {
                                    merged.append(item)
                                }
                            }
                        }
                        self.workers = merged
                        self.workersTotalCount = merged.count
                        self.workersNextCursor = nil
                        self.workersHasMore = false
                        self.workersPage = 1
                        self.workersTotalPages = 1
                        return
                    }

                case .failure(let message, let httpStatus, let errorCode, _):
                    if searchRes.isCancelledRequest { return }
                    if self.directEntryService.isWorkerIdentityUnavailable
                        || (httpStatus == 404 && (errorCode == nil || errorCode == "NOT_FOUND")) {
                        // Prod 404 compatibility: fall through seamlessly to GET /workers?search=
                        self.isWorkerIdentityLegacyFallback = true
                    } else {
                        self.workers = []
                        self.workersTotalCount = 0
                        self.workersNextCursor = nil
                        self.workersHasMore = false
                        self.workersTotalPages = 1
                        self.activeWorkerSearchWorkerId = nil
                        self.showBanner(message, isError: true)
                        return
                    }
                }
            }

            self.activeWorkerSearchWorkerId = nil
            let res = await self.repository.fetchWorkers(
                scope: resolvedScope,
                search: targetSearch,
                project: targetProject,
                status: targetStatus,
                providerType: targetSource.queryValue ?? "",
                cursor: nil,
                pageSize: Self.leaveInboxPageSize,
                borrowedIdOnly: targetBorrowedIdOnly
            )
            guard !Task.isCancelled,
                  self.isSessionValid(token),
                  self.selectedWorkerScope == resolvedScope,
                  self.workerSearchQuery == targetSearch,
                  self.workerProjectFilter == targetProject,
                  self.workerStatusFilter == targetStatus,
                  self.workerSourceFilter == targetSource,
                  self.workerBorrowedIdOnly == targetBorrowedIdOnly else {
                return
            }
            switch res {
            case .success(let data, _):
                self.workers = data.items
                self.workersTotalCount = data.total
                self.workersNextCursor = data.nextCursor
                self.workersHasMore = data.hasMore && !(data.nextCursor ?? "").isEmpty
                self.workersPage = 1
                self.workersTotalPages = self.workersHasMore ? 2 : 1
            case .failure(let message, _, _, _):
                guard !res.isCancelledRequest else { return }
                self.workers = []
                self.workersTotalCount = 0
                self.workersNextCursor = nil
                self.workersHasMore = false
                self.workersTotalPages = 1
                self.showBanner(message, isError: true)
            }
        }
    }

    public func loadMoreWorkers() async {
        guard let token = captureSessionToken() else { return }
        let allowedTabs = visibleWorkerTabs.map(\.key)
        guard allowedTabs.contains(selectedWorkerScope),
              !isLoadingWorkers,
              !isLoadingMoreWorkers,
              workersHasMore,
              let cursor = workersNextCursor,
              !cursor.isEmpty else {
            return
        }
        let resolvedScope = selectedWorkerScope
        let targetSearch = workerSearchQuery
        let targetProject = workerProjectFilter
        let targetStatus = workerStatusFilter
        let targetSource = workerSourceFilter
        let targetBorrowedIdOnly = workerBorrowedIdOnly
        let resolvedWorkerId = activeWorkerSearchWorkerId

        isLoadingMoreWorkers = true
        defer {
            isLoadingMoreWorkers = false
        }
        let res = await repository.fetchWorkers(
            scope: resolvedScope,
            search: resolvedWorkerId != nil ? "" : targetSearch,
            project: targetProject,
            status: targetStatus,
            providerType: targetSource.queryValue ?? "",
            cursor: cursor,
            pageSize: Self.leaveInboxPageSize,
            workerId: resolvedWorkerId,
            borrowedIdOnly: targetBorrowedIdOnly
        )
        guard !Task.isCancelled,
              isSessionValid(token),
              selectedWorkerScope == resolvedScope,
              workerSearchQuery == targetSearch,
              workerProjectFilter == targetProject,
              workerStatusFilter == targetStatus,
              workerSourceFilter == targetSource,
              workerBorrowedIdOnly == targetBorrowedIdOnly else {
            return
        }
        switch res {
        case .success(let data, _):
            let existingIds = Set(workers.map { $0.id })
            let appended = data.items.filter { !existingIds.contains($0.id) }
            workers.append(contentsOf: appended)
            workersNextCursor = data.nextCursor
            workersHasMore = data.hasMore && !(data.nextCursor ?? "").isEmpty
            workersTotalCount = max(data.total, workers.count)
            workersPage += 1
            workersTotalPages = workersHasMore ? (workersPage + 1) : workersPage
        case .failure(let message, _, _, _):
            guard !res.isCancelledRequest else { return }
            showBanner(message, isError: true)
        }
    }

    // MARK: - Canonical Worker Profile Detail & Privileged Edit (Phase 4)

    public func loadWorkerProfileDetail(workerId: String, includeRevisions: Bool = true) async {
        let cleanId = workerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            selectedWorkerProfileDetail = nil
            workerProfileDetailError = nil
            isLoadingWorkerProfileDetail = false
            return
        }
        if directEntryService.isWorkerIdentityUnavailable {
            isWorkerIdentityLegacyFallback = true
            selectedWorkerProfileDetail = nil
            workerProfileDetailError = nil
            isLoadingWorkerProfileDetail = false
            return
        }
        workerProfileDetailGeneration &+= 1
        let expectedGen = workerProfileDetailGeneration
        let expectedSessionGen = sessionGeneration

        isLoadingWorkerProfileDetail = true
        workerProfileDetailError = nil
        defer {
            if sessionGeneration == expectedSessionGen && workerProfileDetailGeneration == expectedGen {
                isLoadingWorkerProfileDetail = false
            }
        }

        let res = await directEntryService.fetchWorkerProfileDetail(
            workerId: cleanId,
            includeRevisions: includeRevisions
        )
        guard !Task.isCancelled,
              sessionGeneration == expectedSessionGen,
              workerProfileDetailGeneration == expectedGen else {
            return
        }
        switch res {
        case .success(let detail, _):
            isWorkerIdentityLegacyFallback = false
            selectedWorkerProfileDetail = detail
            workerProfileDetailError = nil
        case .failure(let message, let httpStatus, let errorCode, _):
            if res.isCancelledRequest { return }
            if directEntryService.isWorkerIdentityUnavailable
                || (httpStatus == 404 && (errorCode == nil || errorCode == "NOT_FOUND")) {
                isWorkerIdentityLegacyFallback = true
                selectedWorkerProfileDetail = nil
                workerProfileDetailError = nil
            } else {
                workerProfileDetailError = message
            }
        }
    }

    public func clearSelectedWorkerProfileDetail() {
        workerProfileDetailGeneration &+= 1
        selectedWorkerProfileDetail = nil
        isLoadingWorkerProfileDetail = false
        workerProfileDetailError = nil
        privilegedProfileEditSaving = false
        privilegedProfileEditError = nil
        privilegedProfileEditConflictBanner = nil
    }

    public func submitPrivilegedWorkerProfileEdit(
        workerId: String,
        expectedVersion: Int,
        baseline: WorkerProfileDetail,
        input: WorkerProfilePrivilegedEditInput
    ) async -> Bool {
        guard !privilegedProfileEditSaving else { return false }
        let cleanWorkerId = workerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanWorkerId.isEmpty else {
            privilegedProfileEditError = "Thiếu mã định danh hồ sơ gốc."
            return false
        }
        let cleanReason = input.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReason.isEmpty else {
            privilegedProfileEditError = BackendHttpClient.codeMessagesVi["WORKER_EDIT_REASON_REQUIRED"]
                ?? "Vui lòng nhập lý do chỉnh sửa hồ sơ gốc."
            return false
        }
        let cleanName = input.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            privilegedProfileEditError = "Họ và tên không được để trống."
            return false
        }

        var patch: [String: Any] = [:]
        var fpParts: [String] = ["v:\(expectedVersion)", "reason:\(cleanReason)"]

        if cleanName != baseline.displayName.trimmingCharacters(in: .whitespacesAndNewlines) {
            patch["display_name"] = cleanName
            fpParts.append("name:\(cleanName)")
        }

        let allowCccdEdit = baseline.allowedActions.canPrivilegedEditCccd && !baseline.cccdLocked
        if allowCccdEdit {
            let inputCccd = input.nationalId.filter { $0.isASCII && $0.isNumber }
            let baseCccd = (baseline.nationalId ?? "").filter { $0.isASCII && $0.isNumber }
            if !inputCccd.isEmpty && inputCccd != baseCccd {
                guard let validCccd = DirectEntryContract.normalizeCccd12(inputCccd) else {
                    privilegedProfileEditError = BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                        ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ)."
                    return false
                }
                patch["national_id"] = validCccd
                fpParts.append("nid:\(validCccd)")
            }
        }

        let dobIso = DirectEntryContract.normalizeIsoDate(input.dateOfBirth) ?? ""
        let baseDobIso = DirectEntryContract.normalizeIsoDate(baseline.dateOfBirth) ?? ""
        if dobIso != baseDobIso {
            patch["date_of_birth"] = dobIso.isEmpty ? NSNull() : dobIso
            fpParts.append("dob:\(dobIso)")
        }
        let genderEnum = DirectEntryContract.normalizeWorkerIdentityGender(input.gender) ?? ""
        let baseGenderEnum = DirectEntryContract.normalizeWorkerIdentityGender(baseline.gender) ?? ""
        if genderEnum != baseGenderEnum {
            patch["gender"] = genderEnum.isEmpty ? NSNull() : genderEnum
            fpParts.append("gender:\(genderEnum)")
        }
        let originalPhone = baseline.phone
        let originalPhoneMasked = HrpMaskedPhone.isMasked(
            baseline.phone,
            phoneMaskedFlag: baseline.phoneMasked
        )
        let cleanPhone = input.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        if !originalPhoneMasked && cleanPhone.contains("*") {
            privilegedProfileEditError = BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên."
            return false
        }
        let sanitizedPhone = DirectEntryService.sanitizePhoneForRootPatch(
            input: cleanPhone,
            originalPhone: originalPhone,
            originalPhoneMasked: originalPhoneMasked
        )
        let basePhone = (baseline.phone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if sanitizedPhone.shouldInclude, let phoneVal = sanitizedPhone.value {
            let newPhoneStr = (phoneVal as? String) ?? ""
            if originalPhoneMasked || newPhoneStr != basePhone {
                patch["phone"] = phoneVal
                fpParts.append("phone:\(newPhoneStr)")
            }
        }
        let cleanAddr = input.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseAddr = (baseline.address ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanAddr != baseAddr {
            patch["address"] = cleanAddr.isEmpty ? NSNull() : cleanAddr
            fpParts.append("addr:\(cleanAddr)")
        }
        let issuedIso = DirectEntryContract.normalizeIsoDate(input.nationalIdIssuedAt) ?? ""
        let baseIssuedIso = DirectEntryContract.normalizeIsoDate(baseline.nationalIdIssuedAt) ?? ""
        if issuedIso != baseIssuedIso {
            patch["national_id_issued_at"] = issuedIso.isEmpty ? NSNull() : issuedIso
            fpParts.append("issued_at:\(issuedIso)")
        }
        let cleanPlace = input.nationalIdIssuedPlace.trimmingCharacters(in: .whitespacesAndNewlines)
        let basePlace = (baseline.nationalIdIssuedPlace ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanPlace != basePlace {
            patch["national_id_issued_place"] = cleanPlace.isEmpty ? NSNull() : cleanPlace
            fpParts.append("issued_place:\(cleanPlace)")
        }

        guard !patch.isEmpty else {
            privilegedProfileEditError = "Chưa có thay đổi thông tin hồ sơ gốc nào để lưu."
            return false
        }

        let fingerprint = fpParts.joined(separator: "|")
        let idemKey: String
        if let existing = privilegedProfileEditIdempotencyByWorker[cleanWorkerId], existing.fingerprint == fingerprint {
            idemKey = existing.key
        } else {
            let fresh = UUID().uuidString.lowercased()
            privilegedProfileEditIdempotencyByWorker[cleanWorkerId] = (fingerprint: fingerprint, key: fresh)
            idemKey = fresh
        }

        let expectedSessionGen = sessionGeneration
        privilegedProfileEditSaving = true
        privilegedProfileEditError = nil
        privilegedProfileEditConflictBanner = nil
        defer {
            if sessionGeneration == expectedSessionGen {
                privilegedProfileEditSaving = false
            }
        }

        let res = await directEntryService.privilegedEditWorkerProfile(
            workerId: cleanWorkerId,
            expectedVersion: expectedVersion,
            patch: patch,
            reason: cleanReason,
            idempotencyKey: idemKey,
            originalPhone: originalPhone,
            originalPhoneMasked: originalPhoneMasked
        )
        guard !Task.isCancelled, sessionGeneration == expectedSessionGen else { return false }

        switch res {
        case .success(let patchRes, _):
            privilegedProfileEditIdempotencyByWorker.removeValue(forKey: cleanWorkerId)
            await loadWorkerProfileDetail(workerId: cleanWorkerId, includeRevisions: true)
            await loadWorkers(resetPage: false, force: true)
            let syncedMsg = patchRes.syncedEntryCount.map { " (đồng bộ \($0) đợt)" } ?? ""
            showBanner("Đã chỉnh sửa đặc quyền hồ sơ gốc \(patchRes.profile.workerCode) (v\(patchRes.version))\(syncedMsg).")
            return true

        case .failure(let message, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 && (codeUpper == "VERSION_CONFLICT" || codeUpper.contains("CONFLICT")) {
                privilegedProfileEditIdempotencyByWorker.removeValue(forKey: cleanWorkerId)
                await loadWorkerProfileDetail(workerId: cleanWorkerId, includeRevisions: true)
                let latestVer = selectedWorkerProfileDetail?.version ?? (expectedVersion + 1)
                privilegedProfileEditConflictBanner = "Hồ sơ gốc vừa được cập nhật lên phiên bản v\(latestVer). Các trường bạn đã chỉnh sửa và lý do vẫn được giữ nguyên — vui lòng kiểm tra và bấm Lưu lại."
            } else {
                if codeUpper == "IDEMPOTENCY_CONFLICT" {
                    privilegedProfileEditIdempotencyByWorker.removeValue(forKey: cleanWorkerId)
                }
                privilegedProfileEditError = message
            }
            return false
        }
    }

    public func uploadWorkerContract(maNld: String, attachments: [LocalAttachmentItem]) async -> Bool {
        guard let token = captureSessionToken(),
              let user = currentUser,
              user.hasCapability("document_upload"),
              !attachments.isEmpty else {
            return false
        }
        isUploadingWorkerContract = true
        let res = await repository.uploadWorkerContractAttachments(maNld: maNld, attachments: attachments)
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        isUploadingWorkerContract = false
        switch res {
        case .success(let fileUrl, _):
            if var detail = selectedWorkerDetail, detail.maNld == maNld {
                detail.contractFileUrl = fileUrl
                selectedWorkerDetail = detail
            }
            if let idx = workers.firstIndex(where: { $0.maNld == maNld }) {
                workers[idx].contractFileUrl = fileUrl
            }
            let summary = attachments.count >= 2
                ? "Đã ghép \(attachments.count) ảnh thành 1 file PDF và tải lên hợp đồng thành công."
                : "Đã tải lên hồ sơ hợp đồng thành công."
            showBanner(summary)
            return true
        case .failure(let message, _, _, _):
            showBanner(message, isError: true)
            return false
        }
    }

    // MARK: - Direct Edit ("Sửa trực tiếp hồ sơ NLĐ") Actions

    public func openDirectEdit(_ worker: WorkerItem) async {
        guard let token = captureSessionToken(), currentUser != nil else { return }
        guard worker.canDirectEdit else {
            showBanner("Bạn không có quyền sửa trực tiếp hồ sơ này.", isError: true)
            return
        }
        openDirectEditGeneration &+= 1
        let expectedOpenGen = openDirectEditGeneration
        let targetEntryId = worker.maNld
        directEditWorkerTarget = worker
        directEditBaselineDetail = nil
        directEditLoadingDetail = true
        directEditSavingProfile = false
        directEditErrorMessage = nil
        directEditFieldErrors = [:]
        directEditProfileSavedMessage = nil
        directEditFileStatuses = [:]

        if directEntryOptions.catalogProjects.isEmpty {
            await loadDirectEntryAssigneeOptions(allowForDirectEdit: true)
            guard !Task.isCancelled,
                  isSessionValid(token),
                  openDirectEditGeneration == expectedOpenGen,
                  directEditWorkerTarget?.maNld == targetEntryId else {
                return
            }
        }

        let detailRes = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
        guard !Task.isCancelled,
              isSessionValid(token),
              openDirectEditGeneration == expectedOpenGen,
              directEditWorkerTarget?.maNld == targetEntryId else {
            return
        }
        directEditLoadingDetail = false

        switch detailRes {
        case .success(let detail, _):
            guard detail.entryId.isEmpty
                || detail.entryId.caseInsensitiveCompare(targetEntryId) == .orderedSame
                || detail.employeeCode.caseInsensitiveCompare(targetEntryId) == .orderedSame else {
                return
            }
            directEditBaselineDetail = detail
            if !detail.canDirectEdit {
                directEditErrorMessage = "Tài khoản hiện tại không có quyền sửa trực tiếp hồ sơ này."
            }
        case .failure(let message, _, _, _):
            guard !detailRes.isCancelledRequest else { return }
            directEditErrorMessage = message
        }
    }

    public func closeDirectEdit() {
        openDirectEditGeneration &+= 1
        directEditWorkerTarget = nil
        directEditBaselineDetail = nil
        directEditLoadingDetail = false
        directEditSavingProfile = false
        directEditErrorMessage = nil
        directEditFieldErrors = [:]
        directEditProfileSavedMessage = nil
        directEditFileStatuses = [:]
    }

    public func openProposeChange(_ worker: WorkerItem) async {
        guard let token = captureSessionToken(), currentUser != nil else { return }
        guard worker.canProposeChange else {
            showBanner("Bạn không có quyền đề xuất thay đổi hồ sơ này.", isError: true)
            return
        }
        openProposeChangeGeneration &+= 1
        let expectedOpenGen = openProposeChangeGeneration
        let trimmedEntryId = worker.entryId.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetEntryId = trimmedEntryId.isEmpty ? worker.maNld : trimmedEntryId
        proposeChangeWorkerTarget = worker
        proposeChangeEntryDetail = nil
        proposeChangeLoadingDetail = true
        proposeChangeErrorMessage = nil

        if directEntryOptions.catalogProjects.isEmpty {
            await loadDirectEntryAssigneeOptions(allowForDirectEdit: true)
            guard !Task.isCancelled,
                  isSessionValid(token),
                  openProposeChangeGeneration == expectedOpenGen,
                  proposeChangeWorkerTarget?.id == worker.id else {
                return
            }
        }

        let detailRes = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
        guard !Task.isCancelled,
              isSessionValid(token),
              openProposeChangeGeneration == expectedOpenGen,
              proposeChangeWorkerTarget?.id == worker.id else {
            return
        }
        proposeChangeLoadingDetail = false

        switch detailRes {
        case .success(let detail, _):
            guard detail.entryId.isEmpty
                || detail.entryId.caseInsensitiveCompare(targetEntryId) == .orderedSame
                || detail.employeeCode.caseInsensitiveCompare(targetEntryId) == .orderedSame
                || detail.entryId.caseInsensitiveCompare(worker.maNld) == .orderedSame else {
                return
            }
            proposeChangeEntryDetail = detail
        case .failure(let message, _, _, _):
            guard !detailRes.isCancelledRequest else { return }
            proposeChangeErrorMessage = message
        }
    }

    public func closeProposeChange() {
        openProposeChangeGeneration &+= 1
        proposeChangeWorkerTarget = nil
        proposeChangeEntryDetail = nil
        proposeChangeLoadingDetail = false
        proposeChangeErrorMessage = nil
    }

    public func submitDirectEditProfileAndDocuments(
        form: DirectEditFormInput,
        stagedFiles: [String: [LocalAttachmentItem]],
        reason: String? = nil,
        onAllComplete: (() -> Void)? = nil
    ) async {
        guard !directEditSavingProfile else { return }
        guard let token = captureSessionToken(),
              let user = currentUser,
              let baseline = directEditBaselineDetail else {
            return
        }

        directEditErrorMessage = nil
        directEditFieldErrors = [:]

        let validationErrors = DirectEntryService.validateDirectEditFormFields(baseline: baseline, input: form)
        if !validationErrors.isEmpty {
            directEditFieldErrors = validationErrors
            let firstError = validationErrors.values.first ?? "Dữ liệu chỉnh sửa chưa hợp lệ."
            directEditErrorMessage = validationErrors.count == 1
                ? firstError
                : "Có \(validationErrors.count) trường chưa hợp lệ: \(firstError)"
            return
        }

        let patch = DirectEntryService.buildDirectEditPatch(baseline: baseline, input: form)
        let requestedStaged = stagedFiles.filter { !$0.value.isEmpty }
        let canDirectEdit = baseline.canDirectEdit
        let canUploadDocs = user.hasCapability("document_upload")

        if !patch.isEmpty && !canDirectEdit {
            directEditErrorMessage = "Tài khoản hiện tại không có quyền sửa trực tiếp hồ sơ này."
            return
        }
        if patch.isEmpty && !requestedStaged.isEmpty && !canUploadDocs {
            directEditErrorMessage = "Tài khoản hiện tại không có quyền tải tệp đính kèm."
            return
        }

        let nonEmptyStaged = canUploadDocs ? requestedStaged : [:]

        if patch.isEmpty && nonEmptyStaged.isEmpty {
            directEditErrorMessage = "Chưa có thay đổi thông tin hoặc tệp đính kèm nào để lưu."
            return
        }

        var currentVersion = baseline.entryVersion
        let targetEntryId = baseline.entryId

        // Step 1: Save profile fields via privileged-edit API first (if any field changed or if profile hasn't been saved yet)
        if !patch.isEmpty {
            directEditSavingProfile = true
            let editRes = await directEntryService.submitPrivilegedEdit(
                entryId: targetEntryId,
                expectedEntryVersion: currentVersion,
                patch: patch,
                reason: reason,
                originalEmploymentStatus: baseline.employmentStatus,
                originalPhone: baseline.phone,
                originalPhoneMasked: baseline.phoneMasked
            )
            guard !Task.isCancelled, isSessionValid(token) else { return }
            directEditSavingProfile = false

            switch editRes {
            case .success(let updatedDetail, _):
                currentVersion = updatedDetail.entryVersion
                let optimisticDetail = DirectEntryService.applyPrivilegedEditPatchToDetail(
                    updatedDetail,
                    patch: patch,
                    newVersion: currentVersion
                )
                directEditBaselineDetail = optimisticDetail
                directEditProfileSavedMessage = "Đã lưu thông tin hồ sơ (v\(currentVersion))."
                // Refresh baseline so subsequent retries don't re-submit already saved profile changes
                let refreshRes = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
                guard !Task.isCancelled, isSessionValid(token) else { return }
                if case .success(let refreshed, _) = refreshRes {
                    directEditBaselineDetail = refreshed
                    currentVersion = refreshed.entryVersion
                }

            case .failure(let message, let httpStatus, let errorCode, _):
                let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let isVersionConflict = codeUpper == "VERSION_CONFLICT"
                    || codeUpper == "OPTIMISTIC_LOCK_CONFLICT"
                    || (httpStatus == 409 && codeUpper.isEmpty)
                if isVersionConflict {
                    let refreshRes = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
                    guard !Task.isCancelled, isSessionValid(token) else { return }
                    if case .success(let refreshed, _) = refreshRes {
                        directEditBaselineDetail = refreshed
                    }
                    directEditErrorMessage = "Hồ sơ đã được cập nhật ở phiên bản mới trên máy chủ. Nội dung bạn vừa chỉnh sửa vẫn được giữ nguyên — vui lòng kiểm tra và bấm Lưu lại để xác nhận."
                } else {
                    if httpStatus == 409 {
                        let refreshRes = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
                        guard !Task.isCancelled, isSessionValid(token) else { return }
                        if case .success(let refreshed, _) = refreshRes {
                            directEditBaselineDetail = refreshed
                        }
                    }
                    directEditErrorMessage = message
                }
                return
            }
        }

        // Step 2: Upload staged documents sequentially via private R2 upload (reserve -> PUT -> finalize)
        var anyFileFailed = false
        if !nonEmptyStaged.isEmpty {
            let orderedDocTypes = [
                DirectEntryContract.docTypeWorkerPortrait,
                DirectEntryContract.docTypeCccdFront,
                DirectEntryContract.docTypeCccdBack,
                DirectEntryContract.docTypeEmploymentContract,
                DirectEntryContract.docTypeBankQr,
            ]
            for docType in orderedDocTypes {
                guard !Task.isCancelled, isSessionValid(token) else { return }
                guard let files = nonEmptyStaged[docType], !files.isEmpty else { continue }
                let displayName = files.count >= 2
                    ? "\(files.count) tệp ảnh (ghép PDF)"
                    : (files.first?.fileName ?? docType)
                directEditFileStatuses[docType] = DirectEditFileStatus(
                    docType: docType,
                    fileName: displayName,
                    status: .uploading,
                    message: "Đang tải tệp..."
                )
                let upRes = await directEntryService.uploadEntryDocumentAttachmentsWithVersion(
                    entryIdUuid: targetEntryId,
                    docType: docType,
                    attachments: files,
                    initialEntryVersion: currentVersion
                )
                guard !Task.isCancelled, isSessionValid(token) else { return }
                currentVersion = upRes.nextEntryVersion
                if var cur = directEditBaselineDetail {
                    cur.entryVersion = currentVersion
                    directEditBaselineDetail = cur
                }
                switch upRes.result {
                case .success:
                    directEditFileStatuses[docType] = DirectEditFileStatus(
                        docType: docType,
                        fileName: displayName,
                        status: .success,
                        message: "Đã tải tệp thành công."
                    )
                case .failure(let errMsg, let httpStatus, let errorCode, _):
                    anyFileFailed = true
                    let codeUpper = (errorCode ?? "").uppercased()
                    if httpStatus == 409 || codeUpper.contains("CONFLICT") {
                        let conflictRefresh = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
                        guard !Task.isCancelled, isSessionValid(token) else { return }
                        if case .success(let refreshed, _) = conflictRefresh {
                            directEditBaselineDetail = refreshed
                            currentVersion = refreshed.entryVersion
                        }
                    }
                    directEditFileStatuses[docType] = DirectEditFileStatus(
                        docType: docType,
                        fileName: displayName,
                        status: .error,
                        message: errMsg
                    )
                }
            }

            let finalRefresh = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
            guard !Task.isCancelled, isSessionValid(token) else { return }
            if case .success(let refreshed, _) = finalRefresh {
                directEditBaselineDetail = refreshed
            }
        }

        guard !Task.isCancelled, isSessionValid(token) else { return }
        await loadWorkers(resetPage: false)
        guard !Task.isCancelled, isSessionValid(token) else { return }

        if anyFileFailed {
            directEditErrorMessage = "Một số tệp đính kèm tải lên chưa thành công. Thông tin hồ sơ đã được bảo toàn, bạn có thể bấm Thử lại trên từng tệp lỗi."
        } else {
            showBanner("Đã lưu hồ sơ NLĐ thành công.")
            onAllComplete?()
            closeDirectEdit()
        }
    }

    public func submitWorkerDirectEdit(
        form: DirectEditFormInput,
        reason: String? = nil,
        stagedFiles: [String: [LocalAttachmentItem]] = [:],
        onAllComplete: (() -> Void)? = nil
    ) async {
        await submitDirectEditProfileAndDocuments(
            form: form,
            stagedFiles: stagedFiles,
            reason: reason,
            onAllComplete: onAllComplete
        )
    }

    public func submitWorkerChangeRequest(
        entryId: String,
        expectedVersion: Int,
        baseline: WorkerEntryDetail,
        input: DirectEditFormInput,
        reason: String,
        canEditEmploymentStatus: Bool = true
    ) async -> Bool {
        guard let token = captureSessionToken(), isAuthenticated, currentUser?.isPartner != true else {
            return false
        }
        let cleanEntryId = entryId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let intentKey = "change_req|\(cleanEntryId)|v\(expectedVersion)|\(cleanReason)|\(input.phone.trimmingCharacters(in: .whitespacesAndNewlines))|\(input.statusCode)|\(input.statusEffectiveDateUi)|\(input.leaveReason.trimmingCharacters(in: .whitespacesAndNewlines))"
        let idemKey: String
        if let existing = workerChangeRequestIdempotencyByIntent[intentKey] {
            idemKey = existing
        } else {
            let fresh = UUID().uuidString.lowercased()
            workerChangeRequestIdempotencyByIntent[intentKey] = fresh
            idemKey = fresh
        }

        let res = await directEntryService.submitChangeRequest(
            entryId: cleanEntryId,
            expectedVersion: expectedVersion,
            baseline: baseline,
            input: input,
            reason: cleanReason,
            idempotencyKey: idemKey,
            canEditEmploymentStatus: canEditEmploymentStatus
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }

        switch res {
        case .success:
            workerChangeRequestIdempotencyByIntent.removeValue(forKey: intentKey)
            showBanner("Đã gửi đề xuất chỉnh sửa hồ sơ NLĐ.")
            await loadWorkers(resetPage: false, force: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return false
            }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" {
                workerChangeRequestIdempotencyByIntent.removeValue(forKey: intentKey)
            }
            if message.hasPrefix("Đã gửi ") {
                await loadWorkers(resetPage: false, force: true)
            }
            if !res.isCancelledRequest {
                showBanner(message, isError: true)
            }
            return false
        }
    }

    public func retryDirectEditDocument(
        docType: String,
        attachments: [LocalAttachmentItem],
        onComplete: (() -> Void)? = nil
    ) async {
        guard let token = captureSessionToken(),
              let user = currentUser,
              user.hasCapability("document_upload"),
              let baseline = directEditBaselineDetail,
              !attachments.isEmpty else {
            return
        }
        let targetEntryId = baseline.entryId
        let displayName = attachments.count >= 2
            ? "\(attachments.count) tệp ảnh (ghép PDF)"
            : (attachments.first?.fileName ?? docType)

        directEditFileStatuses[docType] = DirectEditFileStatus(
            docType: docType,
            fileName: displayName,
            status: .uploading,
            message: "Đang thử tải lại..."
        )

        let upRes = await directEntryService.uploadEntryDocumentAttachmentsWithVersion(
            entryIdUuid: targetEntryId,
            docType: docType,
            attachments: attachments,
            initialEntryVersion: baseline.entryVersion
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }

        let refreshRes = await directEntryService.fetchWorkerEntryDetail(entryId: targetEntryId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success(let refreshed, _) = refreshRes {
            directEditBaselineDetail = refreshed
        } else if var cur = directEditBaselineDetail {
            cur.entryVersion = upRes.nextEntryVersion
            directEditBaselineDetail = cur
        }

        switch upRes.result {
        case .success:
            directEditFileStatuses[docType] = DirectEditFileStatus(
                docType: docType,
                fileName: displayName,
                status: .success,
                message: "Đã tải tệp thành công."
            )
            if !directEditFileStatuses.values.contains(where: { $0.status == .error }) {
                directEditErrorMessage = nil
            }
            await loadWorkers(resetPage: false)
            guard !Task.isCancelled, isSessionValid(token) else { return }
            onComplete?()
        case .failure(let errMsg, let httpStatus, let errorCode, _):
            directEditFileStatuses[docType] = DirectEditFileStatus(
                docType: docType,
                fileName: displayName,
                status: .error,
                message: errMsg
            )
            let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let isVersionConflict = codeUpper == "VERSION_CONFLICT"
                || codeUpper == "OPTIMISTIC_LOCK_CONFLICT"
                || (httpStatus == 409 && codeUpper.isEmpty)
            if isVersionConflict {
                directEditErrorMessage = "Hồ sơ đã được cập nhật ở phiên bản mới trên máy chủ. Dữ liệu mới nhất đã được tải lại — vui lòng kiểm tra và bấm Thử lại để xác nhận."
            }
        }
    }

    // MARK: - Salary Advance ("Ứng lương" for QLDA) Actions

    public var canShowPmSalaryAdvanceButton: Bool {
        SalaryAdvanceContract.canShowPmSalaryAdvanceEntry(salaryAdvanceContext)
    }

    public var canShowSalaryAdvanceEntryButton: Bool {
        if SalaryAdvanceContract.canOpenSalaryAdvanceWorkspace(salaryAdvanceContext) {
            return true
        }
        if currentUser?.hasCapability("salary_advance_supervisory_viewer") == true {
            return true
        }
        guard let caps = homeSummary?.capabilities else { return false }
        return caps.isProjectAccountant || caps.isProjectManager || caps.isBod || caps.isFullAdmin
    }

    public var selectedSalaryAdvanceWorker: SalaryAdvanceWorkerOption? {
        guard let selectedId = salaryAdvanceSelectedWorkerId else { return nil }
        return salaryAdvanceWorkers.first(where: { $0.workerEntryId == selectedId })
    }

    public func loadSalaryAdvanceContext(force: Bool = false, allowNonPmActor: Bool = false) async {
        guard isAuthenticated,
              let user = currentUser,
              !user.isPartner,
              (allowNonPmActor
                  || user.canAttemptPmSalaryAdvanceContext
                  || user.hasCapability("salary_advance_supervisory_viewer")
                  || homeSummary?.capabilities.isProjectAccountant == true
                  || homeSummary?.capabilities.isBod == true
                  || homeSummary?.capabilities.isFullAdmin == true),
              captureSessionToken() != nil else {
            if !allowNonPmActor {
                salaryAdvanceContext = nil
                salaryAdvanceSelectedProjectId = nil
                salaryAdvanceContextLoadedGeneration = nil
            }
            return
        }
        if !force && salaryAdvanceContextLoadedGeneration == sessionGeneration && salaryAdvanceContext != nil {
            return
        }
        await runDeduplicatedSessionTask(key: "salary_advance_context", force: force) { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            let res = await self.salaryAdvanceService.fetchContext()
            guard !Task.isCancelled, self.isSessionValid(token) else { return }
            switch res {
            case .success(let ctx, _):
                let ctxUserId = ctx.appUserId.trimmingCharacters(in: .whitespacesAndNewlines)
                if !ctxUserId.isEmpty && ctxUserId.caseInsensitiveCompare(token.userId) != .orderedSame {
                    self.salaryAdvanceContext = nil
                    self.salaryAdvanceSelectedProjectId = nil
                    self.salaryAdvanceContextLoadedGeneration = nil
                    return
                }
                let activeProjects = ctx.activeManagedProjects
                let resolvedCtx = SalaryAdvanceActorContext(
                    appUserId: ctx.appUserId,
                    displayName: ctx.displayName,
                    authorizationDate: ctx.authorizationDate,
                    isFullAdmin: ctx.isFullAdmin,
                    isBod: ctx.isBod,
                    isProjectManager: ctx.isProjectManager,
                    isProjectAccountant: ctx.isProjectAccountant,
                    isSupervisoryViewer: ctx.isSupervisoryViewer,
                    managedProjects: activeProjects,
                    accountantProjects: ctx.activeAccountantProjects,
                    supervisoryProjects: ctx.activeSupervisoryProjects,
                    requestCreators: ctx.requestCreators
                )
                self.salaryAdvanceContext = resolvedCtx
                self.salaryAdvanceListQueue = SalaryAdvanceContract.defaultQueue(for: resolvedCtx)
                self.salaryAdvanceContextLoadedGeneration = token.generation
                let currentProjectId = self.salaryAdvanceSelectedProjectId
                let resolvedProjectId: String?
                if let currentProjectId, activeProjects.contains(where: { $0.projectId == currentProjectId }) {
                    resolvedProjectId = currentProjectId
                } else {
                    resolvedProjectId = activeProjects.first?.projectId
                }
                self.salaryAdvanceSelectedProjectId = resolvedProjectId
            case .failure:
                self.salaryAdvanceContext = nil
                self.salaryAdvanceSelectedProjectId = nil
                self.salaryAdvanceContextLoadedGeneration = token.generation
            }
        }
    }

    public func openSalaryAdvanceSheet(preferredQueue: String? = nil) async {
        if salaryAdvanceContext == nil {
            await loadSalaryAdvanceContext(allowNonPmActor: true)
        }
        guard SalaryAdvanceContract.canOpenSalaryAdvanceWorkspace(salaryAdvanceContext) else {
            showBanner("Tài khoản hiện tại không có quyền truy cập phân hệ ứng lương NLĐ.", isError: true)
            return
        }
        let canCreateAsPm = SalaryAdvanceContract.canShowPmSalaryAdvanceEntry(salaryAdvanceContext)
        let projects = salaryAdvanceContext?.activeManagedProjects ?? []
        let resolvedProjectId: String?
        if let cur = salaryAdvanceSelectedProjectId, projects.contains(where: { $0.projectId == cur }) {
            resolvedProjectId = cur
        } else {
            resolvedProjectId = projects.first?.projectId
        }

        let availableQueueKeys = SalaryAdvanceContract.availableQueues(for: salaryAdvanceContext).map(\.key)
        let cleanPreferredQueue = preferredQueue?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let pref = cleanPreferredQueue, availableQueueKeys.contains(pref) {
            salaryAdvanceListQueue = pref
        } else if !availableQueueKeys.contains(salaryAdvanceListQueue) {
            salaryAdvanceListQueue = SalaryAdvanceContract.defaultQueue(for: salaryAdvanceContext)
        }

        salaryAdvanceSheetOpen = true
        salaryAdvanceWorkspaceTab = (cleanPreferredQueue != nil && cleanPreferredQueue != "PM")
            ? "LIST"
            : (canCreateAsPm ? "CREATE" : "LIST")
        salaryAdvanceSelectedProjectId = resolvedProjectId
        salaryAdvanceWorkerSearch = ""
        salaryAdvanceWorkerEligibilityFilter = "ALL"
        salaryAdvanceWorkerPickerExpanded = true
        salaryAdvanceWorkers = []
        salaryAdvanceWorkersLoading = false
        salaryAdvanceWorkersLoadingMore = false
        salaryAdvanceWorkersError = nil
        salaryAdvanceWorkersNextCursor = nil
        salaryAdvanceWorkersHasMore = false
        salaryAdvanceSelectedWorkerId = nil
        salaryAdvancePaymentMethod = SalaryAdvanceContract.paymentMethodCash
        salaryAdvanceAmountRaw = ""
        salaryAdvanceInitialContent = ""
        salaryAdvanceCreateSubmitting = false
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = nil
        salaryAdvancePendingSignature = nil
        salaryAdvanceHistoryOpen = false

        if canCreateAsPm, let projectId = resolvedProjectId, !projectId.isEmpty {
            await loadSalaryAdvanceProjectWorkers(
                projectId: projectId,
                search: "",
                cursor: nil,
                append: false
            )
        }
        await refreshSalaryAdvanceRequests()
    }

    public func closeSalaryAdvanceSheet() {
        salaryAdvanceWorkersFetchToken &+= 1
        salaryAdvanceSearchTask?.cancel()
        salaryAdvanceListSearchTask?.cancel()
        salaryAdvanceSheetOpen = false
        salaryAdvanceCreateSubmitting = false
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = nil
        salaryAdvancePendingSignature = nil
        salaryAdvanceHistoryOpen = false
    }

    public func selectSalaryAdvanceWorkspaceTab(_ tab: String) {
        let clean = tab.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard clean == "CREATE" || clean == "LIST" || clean == "DETAIL" else { return }
        salaryAdvanceWorkspaceTab = clean
        if clean == "LIST" {
            Task { await refreshSalaryAdvanceRequests() }
        }
    }

    public func updateSalaryAdvanceWorkerEligibilityFilter(_ filterCode: String) {
        let clean = filterCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        salaryAdvanceWorkerEligibilityFilter = clean.isEmpty ? "ALL" : clean
    }

    public func expandSalaryAdvanceWorkerPicker(_ expanded: Bool = true) {
        salaryAdvanceWorkerPickerExpanded = expanded
    }

    public func refreshSalaryAdvanceCreateTab() async {
        guard !salaryAdvanceCreateSubmitting else { return }
        await loadSalaryAdvanceContext()
        await refreshSalaryAdvanceRequests()
        let projectId = (salaryAdvanceSelectedProjectId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let currentQuery = salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        if !projectId.isEmpty {
            await loadSalaryAdvanceProjectWorkers(
                projectId: projectId,
                search: currentQuery,
                cursor: nil,
                append: false
            )
        }
    }

    public func selectSalaryAdvanceProject(_ projectId: String) async {
        let trimmed = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        salaryAdvanceWorkersFetchToken &+= 1
        salaryAdvanceSearchTask?.cancel()
        salaryAdvanceSelectedProjectId = trimmed
        salaryAdvanceSelectedWorkerId = nil
        salaryAdvanceWorkerPickerExpanded = true
        salaryAdvanceWorkers = []
        salaryAdvanceWorkersLoading = false
        salaryAdvanceWorkersLoadingMore = false
        salaryAdvanceWorkersError = nil
        salaryAdvanceWorkersNextCursor = nil
        salaryAdvanceWorkersHasMore = false
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = nil
        salaryAdvancePendingSignature = nil
        let currentQuery = salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        await loadSalaryAdvanceProjectWorkers(
            projectId: trimmed,
            search: currentQuery,
            cursor: nil,
            append: false
        )
    }

    public func updateSalaryAdvanceWorkerSearch(_ query: String) {
        let previousTrimmed = salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = String(query.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").prefix(120))
        salaryAdvanceWorkerSearch = clean
        salaryAdvanceWorkerPickerExpanded = true
        let trimmed = clean.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == previousTrimmed && (!salaryAdvanceWorkers.isEmpty || salaryAdvanceWorkersLoading) {
            return
        }
        salaryAdvanceWorkersFetchToken &+= 1
        salaryAdvanceSearchTask?.cancel()
        guard let projectId = salaryAdvanceSelectedProjectId, !projectId.isEmpty else {
            salaryAdvanceWorkersLoading = false
            salaryAdvanceWorkersLoadingMore = false
            salaryAdvanceWorkersError = nil
            salaryAdvanceWorkersHasMore = false
            salaryAdvanceWorkersNextCursor = nil
            if let selectedId = salaryAdvanceSelectedWorkerId, !selectedId.isEmpty {
                salaryAdvanceWorkers = salaryAdvanceWorkers.filter { $0.workerEntryId == selectedId }
            } else {
                salaryAdvanceWorkers = []
            }
            return
        }
        salaryAdvanceSearchTask = Task { [weak self] in
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            guard !Task.isCancelled else { return }
            await self?.loadSalaryAdvanceProjectWorkers(
                projectId: projectId,
                search: trimmed,
                cursor: nil,
                append: false
            )
        }
    }

    public func loadMoreSalaryAdvanceWorkers() async {
        let currentQuery = salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !salaryAdvanceWorkersLoading,
              !salaryAdvanceWorkersLoadingMore,
              salaryAdvanceWorkersHasMore,
              let cursor = salaryAdvanceWorkersNextCursor, !cursor.isEmpty,
              let projectId = salaryAdvanceSelectedProjectId, !projectId.isEmpty else {
            return
        }
        await loadSalaryAdvanceProjectWorkers(
            projectId: projectId,
            search: currentQuery,
            cursor: cursor,
            append: true
        )
    }

    public func loadSalaryAdvanceProjectWorkers(
        projectId: String,
        search: String,
        cursor: String?,
        append: Bool
    ) async {
        let trimmedSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        salaryAdvanceWorkersFetchToken &+= 1
        let token = salaryAdvanceWorkersFetchToken

        if append {
            salaryAdvanceWorkersLoadingMore = true
        } else {
            salaryAdvanceWorkersLoading = true
            salaryAdvanceWorkersError = nil
        }

        let res = await salaryAdvanceService.listProjectWorkers(
            projectId: projectId,
            search: trimmedSearch,
            cursor: cursor,
            pageSize: 30
        )

        guard token == salaryAdvanceWorkersFetchToken, salaryAdvanceSelectedProjectId == projectId else {
            return
        }

        switch res {
        case .success(var page, _):
            let includeIneligibleOnSearch = !trimmedSearch.isEmpty
            var filtered = SalaryAdvanceContract.filterSelectableProjectWorkers(
                page.workers,
                includeIneligibleOnSearch: includeIneligibleOnSearch
            )
            if !append && !trimmedSearch.isEmpty && filtered.isEmpty {
                let fallbackRes = await salaryAdvanceService.listProjectWorkers(
                    projectId: projectId,
                    search: "",
                    cursor: nil,
                    pageSize: 100
                )
                guard token == salaryAdvanceWorkersFetchToken, salaryAdvanceSelectedProjectId == projectId else {
                    return
                }
                if case .success(let fallbackPage, _) = fallbackRes {
                    let fallbackSelectable = SalaryAdvanceContract.filterSelectableProjectWorkers(
                        fallbackPage.workers,
                        includeIneligibleOnSearch: includeIneligibleOnSearch
                    )
                    filtered = fallbackSelectable.filter { worker in
                        SalaryAdvanceContract.matchesWorkerSearchQuery(
                            worker: worker,
                            query: trimmedSearch,
                            eligibilityFilter: "ALL"
                        )
                    }
                    page = SalaryAdvanceProjectWorkersPage(
                        projectId: page.projectId,
                        nextCursor: nil,
                        hasMore: false,
                        workers: filtered
                    )
                }
            }

            if append {
                salaryAdvanceWorkersLoadingMore = false
            } else {
                salaryAdvanceWorkersLoading = false
            }

            let combined: [SalaryAdvanceWorkerOption]
            if append {
                let existingIds = Set(salaryAdvanceWorkers.map { $0.workerEntryId })
                combined = salaryAdvanceWorkers + filtered.filter { !existingIds.contains($0.workerEntryId) }
            } else {
                if let cur = salaryAdvanceSelectedWorkerId, !cur.isEmpty,
                   !filtered.contains(where: { $0.workerEntryId == cur }),
                   let preserved = salaryAdvanceWorkers.first(where: { $0.workerEntryId == cur }) {
                    combined = [preserved] + filtered
                } else {
                    combined = filtered
                }
            }
            salaryAdvanceWorkers = combined
            salaryAdvanceWorkersError = nil
            salaryAdvanceWorkersNextCursor = page.nextCursor
            salaryAdvanceWorkersHasMore = page.hasMore

        case .failure(let message, _, _, _):
            if append {
                salaryAdvanceWorkersLoadingMore = false
            } else {
                salaryAdvanceWorkersLoading = false
            }
            guard !res.isCancelledRequest else { return }
            salaryAdvanceWorkersError = message
        }
    }

    public func selectSalaryAdvanceWorker(_ workerEntryId: String) {
        guard !salaryAdvanceCreateSubmitting else { return }
        let trimmed = workerEntryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let matched = salaryAdvanceWorkers.first(where: { $0.workerEntryId == trimmed })
        let currentMethod = salaryAdvancePaymentMethod
        let nextMethod: String
        if currentMethod == SalaryAdvanceContract.paymentMethodBankTransfer,
           let matched,
           !matched.bankTransferEligible {
            nextMethod = SalaryAdvanceContract.paymentMethodCash
        } else {
            nextMethod = currentMethod
        }
        salaryAdvanceSelectedWorkerId = trimmed
        salaryAdvancePaymentMethod = nextMethod
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = nil
        salaryAdvancePendingSignature = nil
        if let matched, SalaryAdvanceContract.describeWorkerEligibility(matched).isEligible {
            salaryAdvanceWorkerPickerExpanded = false
        }
    }

    public func updateSalaryAdvancePaymentMethod(_ method: String) {
        let normalized = method.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard normalized == SalaryAdvanceContract.paymentMethodCash ||
              normalized == SalaryAdvanceContract.paymentMethodBankTransfer else { return }
        salaryAdvancePaymentMethod = normalized
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = nil
        salaryAdvancePendingSignature = nil
    }

    public func updateSalaryAdvanceAmount(_ rawAmount: String) {
        let digitsOnly = String(rawAmount.filter { $0.isNumber }.prefix(12))
        salaryAdvanceAmountRaw = digitsOnly
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = nil
        salaryAdvancePendingSignature = nil
    }

    public func updateSalaryAdvanceInitialContent(_ content: String) {
        salaryAdvanceInitialContent = content
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = nil
        salaryAdvancePendingSignature = nil
    }

    public func submitSalaryAdvanceRequest() async {
        guard !salaryAdvanceCreateSubmitting else { return }
        let projectId = (salaryAdvanceSelectedProjectId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !projectId.isEmpty else {
            salaryAdvanceCreateError = "Vui lòng chọn dự án."
            return
        }
        let selectedProject = salaryAdvanceContext?.activeManagedProjects.first(where: { $0.projectId == projectId })
        if selectedProject?.hasActiveAccountant == false {
            salaryAdvanceCreateError = SalaryAdvanceContract.describeSalaryAdvanceError(
                code: "SALARY_ADVANCE_PROJECT_HAS_NO_ACTIVE_ACCOUNTANT",
                httpStatus: 422,
                fallback: nil
            )
            return
        }
        guard let worker = selectedSalaryAdvanceWorker else {
            salaryAdvanceCreateError = SalaryAdvanceContract.validateMissingWorkerMessage(
                workerSearchText: salaryAdvanceWorkerSearch
            )
            return
        }
        let eligibilityDesc = SalaryAdvanceContract.describeWorkerEligibility(worker)
        guard eligibilityDesc.isEligible else {
            salaryAdvanceCreateError = eligibilityDesc.blockingMessage
                ?? "Người lao động chưa đủ điều kiện ứng lương."
            return
        }
        let bankDesc = SalaryAdvanceContract.describeWorkerBankTransferEligibility(worker)
        if salaryAdvancePaymentMethod == SalaryAdvanceContract.paymentMethodBankTransfer &&
            !bankDesc.canUseBankTransfer {
            salaryAdvanceCreateError = bankDesc.blockingMessage
                ?? "Người lao động chưa đủ điều kiện nhận chuyển khoản."
            return
        }
        guard let normalizedAmount = SalaryAdvanceContract.normalizePositiveVndInput(salaryAdvanceAmountRaw) else {
            salaryAdvanceCreateError = "Số tiền đề nghị phải là số nguyên dương (VNĐ)."
            return
        }
        let trimmedContent = salaryAdvanceInitialContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedContent.count <= 2000 else {
            salaryAdvanceCreateError = "Nội dung đề nghị ứng lương tối đa 2.000 ký tự."
            return
        }

        let signature = "\(projectId)|\(worker.workerEntryId)|\(normalizedAmount)|\(salaryAdvancePaymentMethod)|\(trimmedContent)"
        let idempotencyKey: String
        if salaryAdvancePendingSignature == signature,
           let existingKey = salaryAdvancePendingIdempotencyKey, !existingKey.isEmpty {
            idempotencyKey = existingKey
        } else {
            idempotencyKey = UUID().uuidString.lowercased()
        }

        salaryAdvanceCreateSubmitting = true
        salaryAdvanceCreateError = nil
        salaryAdvancePendingIdempotencyKey = idempotencyKey
        salaryAdvancePendingSignature = signature

        let res = await salaryAdvanceService.createRequest(
            projectId: projectId,
            workerEntryId: worker.workerEntryId,
            requestedAmountRaw: normalizedAmount,
            paymentMethod: salaryAdvancePaymentMethod,
            initialContent: trimmedContent,
            idempotencyKey: idempotencyKey
        )

        salaryAdvanceCreateSubmitting = false

        switch res {
        case .success(let reqId, _):
            let workerName = worker.displayName
            let formattedAmount = SalaryAdvanceContract.formatVndAmount(normalizedAmount)
            salaryAdvanceSelectedWorkerId = nil
            salaryAdvanceAmountRaw = ""
            salaryAdvanceInitialContent = ""
            salaryAdvanceWorkerPickerExpanded = true
            salaryAdvancePendingIdempotencyKey = nil
            salaryAdvancePendingSignature = nil
            showBanner("Đã tạo yêu cầu ứng lương cho \(workerName) (\(formattedAmount)).")
            await refreshSalaryAdvanceRequests()
            if !reqId.isEmpty && reqId != "created" {
                await openSalaryAdvanceRequestDetail(reqId)
            } else {
                salaryAdvanceWorkspaceTab = "LIST"
            }
        case .failure(let message, let httpStatus, let errorCode, _):
            if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                salaryAdvancePendingIdempotencyKey = nil
                salaryAdvancePendingSignature = nil
            }
            salaryAdvanceCreateError = message
        }
    }

    // MARK: - Salary Advance PM Queue Request List & Filtering

    public func refreshSalaryAdvanceRequests() async {
        await loadSalaryAdvanceRequests(append: false, cursor: nil)
    }

    public func updateSalaryAdvanceListProjectFilter(_ projectFilter: String) {
        let clean = projectFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = clean.isEmpty ? "ALL" : clean
        guard salaryAdvanceListProjectFilter != resolved else { return }
        salaryAdvanceListProjectFilter = resolved
        Task { await loadSalaryAdvanceRequests(append: false, cursor: nil) }
    }

    public func updateSalaryAdvanceListStateFilter(_ stateFilter: String) {
        let clean = stateFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let resolved = clean.isEmpty ? "ALL" : clean
        guard salaryAdvanceListStateFilter != resolved else { return }
        salaryAdvanceListStateFilter = resolved
        Task { await loadSalaryAdvanceRequests(append: false, cursor: nil) }
    }

    public func updateSalaryAdvanceListEvidenceFilter(_ evidenceFilter: String) {
        let clean = evidenceFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let resolved = clean.isEmpty ? "ALL" : clean
        guard salaryAdvanceListEvidenceFilter != resolved else { return }
        salaryAdvanceListEvidenceFilter = resolved
        Task { await loadSalaryAdvanceRequests(append: false, cursor: nil) }
    }

    public func updateSalaryAdvanceListQueue(_ queue: String) {
        let clean = queue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let resolved = ["PM", "ACCOUNTANT", "SUPERVISORY"].contains(clean) ? clean : SalaryAdvanceContract.defaultQueue(for: salaryAdvanceContext)
        guard salaryAdvanceListQueue != resolved else { return }
        salaryAdvanceListQueue = resolved
        salaryAdvanceListCompletionFilter = .pending
        salaryAdvanceListProjectFilter = "ALL"
        Task { await loadSalaryAdvanceRequests(append: false, cursor: nil) }
    }

    public func updateSalaryAdvanceListCompletionFilter(_ filter: SalaryAdvanceCompletionFilter) {
        salaryAdvanceListCompletionFilter = filter
    }

    public func updateSalaryAdvanceListCreatorFilter(_ creatorUserId: String) {
        let clean = creatorUserId.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = (clean.isEmpty || clean.uppercased() == "ALL") ? "ALL" : clean
        guard salaryAdvanceListCreatorFilter != resolved else { return }
        salaryAdvanceListCreatorFilter = resolved
        Task { await loadSalaryAdvanceRequests(append: false, cursor: nil) }
    }

    public func updateSalaryAdvanceListSearch(_ search: String) {
        let clean = String(search.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").prefix(120))
        salaryAdvanceListSearch = clean
        salaryAdvanceListSearchTask?.cancel()
        salaryAdvanceListSearchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await self?.loadSalaryAdvanceRequests(append: false, cursor: nil)
        }
    }

    public func loadMoreSalaryAdvanceRequests() async {
        guard !salaryAdvanceRequestsLoading,
              !salaryAdvanceRequestsLoadingMore,
              salaryAdvanceRequestsHasMore,
              let cursor = salaryAdvanceRequestsNextCursor, !cursor.isEmpty else {
            return
        }
        await loadSalaryAdvanceRequests(append: true, cursor: cursor)
    }

    private func loadSalaryAdvanceRequests(append: Bool, cursor: String?) async {
        let isAppend = append && !(cursor ?? "").isEmpty
        if isAppend {
            salaryAdvanceRequestsLoadingMore = true
        } else {
            salaryAdvanceRequestsLoading = true
            salaryAdvanceRequestsError = nil
        }

        let availableQueueKeys = SalaryAdvanceContract.availableQueues(for: salaryAdvanceContext).map(\.key)
        let activeQueue = availableQueueKeys.contains(salaryAdvanceListQueue)
            ? salaryAdvanceListQueue
            : SalaryAdvanceContract.defaultQueue(for: salaryAdvanceContext)
        let res = await salaryAdvanceService.listRequests(
            queue: activeQueue,
            projectFilter: salaryAdvanceListProjectFilter,
            requestStateFilter: salaryAdvanceListStateFilter,
            evidenceStateFilter: salaryAdvanceListEvidenceFilter,
            createdByUserId: salaryAdvanceListCreatorFilter == "ALL" ? nil : salaryAdvanceListCreatorFilter,
            search: salaryAdvanceListSearch,
            cursor: isAppend ? cursor : nil,
            pageSize: 25,
            includeBadge: true
        )

        if isAppend {
            salaryAdvanceRequestsLoadingMore = false
        } else {
            salaryAdvanceRequestsLoading = false
        }

        switch res {
        case .success(let payload, _):
            if isAppend {
                let existingIds = Set(salaryAdvanceRequests.map { $0.requestId })
                salaryAdvanceRequests = salaryAdvanceRequests + payload.requests.filter { !existingIds.contains($0.requestId) }
            } else {
                salaryAdvanceRequests = payload.requests
            }
            salaryAdvanceRequestsHasMore = payload.hasMore
            salaryAdvanceRequestsNextCursor = payload.nextCursor
            if let badge = payload.badgeCount {
                salaryAdvancePmBadgeCount = badge
            }
            salaryAdvanceRequestsError = nil
        case .failure(let message, _, _, _):
            guard !res.isCancelledRequest else { return }
            salaryAdvanceRequestsError = message
        }
    }

    // MARK: - Salary Advance Request Detail, Messages, Transition Actions & Evidence Upload

    public func openSalaryAdvanceRequestDetail(_ requestId: String) async {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        salaryAdvanceSelectedRequestId = cleanId
        salaryAdvanceWorkspaceTab = "DETAIL"
        salaryAdvanceDetailError = nil
        salaryAdvanceConflictBanner = nil
        salaryAdvanceEvidenceError = nil
        salaryAdvanceMessageDraft = ""
        salaryAdvanceActionNoteDraft = ""
        salaryAdvanceEvidenceCaptionDraft = ""
        salaryAdvanceSelectedEvidenceVersion = nil
        salaryAdvanceMessageIdempotencyKey = UUID().uuidString.lowercased()
        salaryAdvanceActionIdempotencyKey = UUID().uuidString.lowercased()
        salaryAdvanceEvidenceReserveKey = UUID().uuidString.lowercased()
        salaryAdvanceEvidenceFinalizeKey = UUID().uuidString.lowercased()
        salaryAdvanceEvidenceReviewIdempotencyKey = UUID().uuidString.lowercased()
        await loadSalaryAdvanceRequestDetail(cleanId)
    }

    public func backFromSalaryAdvanceDetailToList() {
        salaryAdvanceWorkspaceTab = "LIST"
        salaryAdvanceConflictBanner = nil
        salaryAdvanceDetailError = nil
        salaryAdvanceEvidenceError = nil
    }

    public func refreshSalaryAdvanceActiveDetail() async {
        guard let reqId = salaryAdvanceSelectedRequestId, !reqId.isEmpty else { return }
        await loadSalaryAdvanceRequestDetail(reqId)
    }

    private func loadSalaryAdvanceRequestDetail(_ requestId: String) async {
        salaryAdvanceDetailLoading = true
        salaryAdvanceDetailError = nil
        let res = await salaryAdvanceService.getRequestDetail(requestId: requestId)
        salaryAdvanceDetailLoading = false
        switch res {
        case .success(let detail, _):
            applyUpdatedSalaryAdvanceDetail(detail)
        case .failure(let message, _, _, _):
            guard !res.isCancelledRequest else { return }
            salaryAdvanceDetailError = message
        }
    }

    private func applyUpdatedSalaryAdvanceDetail(_ detail: SalaryAdvanceRequestDetail) {
        salaryAdvanceActiveDetail = detail
        let currentEvVer = detail.request.currentEvidence?.evidenceVersion ?? detail.evidenceVersions.first?.evidenceVersion
        salaryAdvanceSelectedEvidenceVersion = currentEvVer
        if let idx = salaryAdvanceRequests.firstIndex(where: { $0.requestId == detail.request.requestId }) {
            salaryAdvanceRequests[idx] = detail.request
        } else {
            salaryAdvanceRequests.insert(detail.request, at: 0)
        }
    }

    public func selectSalaryAdvanceEvidenceVersion(_ version: Int?) {
        salaryAdvanceSelectedEvidenceVersion = version
    }

    public func updateSalaryAdvanceMessageDraft(_ text: String) {
        guard !salaryAdvanceMessageSubmitting else { return }
        salaryAdvanceMessageDraft = String(text.prefix(2000))
        salaryAdvanceDetailError = nil
    }

    public func postSalaryAdvanceMessage() async {
        guard !salaryAdvanceMessageSubmitting,
              let detail = salaryAdvanceActiveDetail,
              detail.request.allowedActions.canPostMessage else { return }
        let cleanText = salaryAdvanceMessageDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty else {
            salaryAdvanceDetailError = "Vui lòng nhập nội dung trao đổi."
            return
        }
        let reqId = detail.request.requestId
        let expectedVersion = detail.request.version
        let key = salaryAdvanceMessageIdempotencyKey

        salaryAdvanceDetailError = nil
        salaryAdvanceConflictBanner = nil
        salaryAdvanceMessageSubmitting = true

        let res = await salaryAdvanceService.postMessage(
            requestId: reqId,
            expectedVersion: expectedVersion,
            messageText: cleanText,
            idempotencyKey: key
        )
        salaryAdvanceMessageSubmitting = false

        switch res {
        case .success(let updated, _):
            salaryAdvanceMessageIdempotencyKey = UUID().uuidString.lowercased()
            salaryAdvanceMessageDraft = ""
            applyUpdatedSalaryAdvanceDetail(updated)
            showBanner("Đã gửi tin nhắn trao đổi.")
        case .failure(let message, let httpStatus, let errorCode, _):
            if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                salaryAdvanceMessageIdempotencyKey = UUID().uuidString.lowercased()
                salaryAdvanceConflictBanner = message
                await loadSalaryAdvanceRequestDetail(reqId)
                await loadSalaryAdvanceRequests(append: false, cursor: nil)
            } else {
                salaryAdvanceDetailError = message
            }
        }
    }

    public func updateSalaryAdvanceActionNoteDraft(_ text: String) {
        guard !salaryAdvanceActionSubmitting else { return }
        salaryAdvanceActionNoteDraft = String(text.prefix(2000))
        salaryAdvanceDetailError = nil
    }

    public func submitSalaryAdvanceTransitionAction(_ action: String, noteOverride: String? = nil) async {
        guard !salaryAdvanceActionSubmitting,
              let detail = salaryAdvanceActiveDetail else { return }
        let cleanAction = action.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let note = (noteOverride ?? salaryAdvanceActionNoteDraft).trimmingCharacters(in: .whitespacesAndNewlines)

        switch cleanAction {
        case "PROVIDE_INFO":
            guard detail.request.allowedActions.canProvideInfo else { return }
            if note.count > 2000 {
                salaryAdvanceDetailError = "Nội dung phản hồi bổ sung thông tin tối đa 2.000 ký tự."
                return
            }
        case "WITHDRAW":
            guard detail.request.allowedActions.canWithdraw else { return }
        case "CONFIRM_DISBURSED":
            guard detail.request.canConfirmDisbursed || detail.request.allowedActions.canConfirmDisbursed else { return }
        case "APPROVE":
            guard detail.request.allowedActions.canApprove else { return }
        case "REJECT":
            guard detail.request.allowedActions.canReject else { return }
            if note.count > 1000 {
                salaryAdvanceDetailError = "Lý do từ chối hoặc hủy đơn tối đa 1.000 ký tự."
                return
            }
        case "REQUEST_INFO":
            guard detail.request.allowedActions.canRequestInfo else { return }
            if note.count > 2000 {
                salaryAdvanceDetailError = "Nội dung yêu cầu bổ sung thông tin tối đa 2.000 ký tự."
                return
            }
        case "MARK_HANDLED_EXTERNALLY":
            guard detail.request.allowedActions.canMarkHandledExternally else { return }
        default:
            return
        }

        let reqId = detail.request.requestId
        let expectedVersion = detail.request.version
        let key = salaryAdvanceActionIdempotencyKey

        salaryAdvanceDetailError = nil
        salaryAdvanceConflictBanner = nil
        salaryAdvanceActionSubmitting = true

        let res = await salaryAdvanceService.submitTransitionAction(
            requestId: reqId,
            action: cleanAction,
            expectedVersion: expectedVersion,
            messageText: note.isEmpty ? nil : note,
            idempotencyKey: key
        )
        salaryAdvanceActionSubmitting = false

        switch res {
        case .success(let updated, _):
            salaryAdvanceActionIdempotencyKey = UUID().uuidString.lowercased()
            salaryAdvanceActionNoteDraft = ""
            applyUpdatedSalaryAdvanceDetail(updated)
            await loadSalaryAdvanceRequests(append: false, cursor: nil)
            let successBanner: String = {
                switch cleanAction {
                case "WITHDRAW": return "Đã rút yêu cầu ứng lương."
                case "CONFIRM_DISBURSED": return "Đã xác nhận chi tiền ứng lương."
                case "APPROVE": return "Đã chấp thuận yêu cầu ứng lương."
                case "REJECT": return "Đã từ chối / hủy đơn ứng lương."
                case "REQUEST_INFO": return "Đã gửi yêu cầu bổ sung thông tin."
                case "MARK_HANDLED_EXTERNALLY": return "Đã đánh dấu xử lý ngoài hệ thống."
                default: return "Đã gửi bổ sung thông tin cho Kế toán."
                }
            }()
            showBanner(successBanner)
        case .failure(let message, let httpStatus, let errorCode, _):
            if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                salaryAdvanceActionIdempotencyKey = UUID().uuidString.lowercased()
                salaryAdvanceConflictBanner = message
                await loadSalaryAdvanceRequestDetail(reqId)
                await loadSalaryAdvanceRequests(append: false, cursor: nil)
            } else {
                salaryAdvanceDetailError = message
            }
        }
    }

    /// Executes `CONFIRM_DISBURSED` (or `APPROVE` with optional inline disbursement when authorized as Disbursing Accountant),
    /// then uploads any attached Bill CK (`BANK_TRANSFER_RECEIPT`) or Phiếu chi (`CASH_HANDOVER_PHOTO`) images
    /// sequentially via the existing `reserve -> PUT -> finalize` flow, advancing `expected_version` after each photo.
    public func submitSalaryAdvanceTransitionWithOptionalReceipts(
        action: String,
        note: String?,
        confirmDisbursed: Bool,
        receipts: [(data: Data, fileName: String)]
    ) async -> (ok: Bool, errorMessage: String?) {
        guard !salaryAdvanceActionSubmitting, !salaryAdvanceEvidenceUploading,
              let detail = salaryAdvanceActiveDetail else {
            return (false, "Đang xử lý thao tác khác, vui lòng chờ.")
        }
        let cleanAction = action.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanNote = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanAction == "CONFIRM_DISBURSED" || cleanAction == "APPROVE" else {
            return (false, "Thao tác không hợp lệ.")
        }

        if cleanAction == "CONFIRM_DISBURSED" {
            guard detail.request.canConfirmDisbursed || detail.request.allowedActions.canConfirmDisbursed else {
                return (false, "Tài khoản hiện tại không có quyền xác nhận chi tiền cho phiếu này.")
            }
            guard confirmDisbursed else {
                return (false, "Vui lòng tick «Xác nhận đã chi tiền» trước khi gửi.")
            }
        } else {
            guard detail.request.allowedActions.canApprove else {
                return (false, "Tài khoản hiện tại không có quyền chấp thuận phiếu này.")
            }
        }

        if cleanNote.count > 1000 {
            return (false, "Ghi chú không được vượt quá 1.000 ký tự.")
        }

        let reqId = detail.request.requestId
        let maxSlots = cleanAction == "APPROVE"
            ? SalaryAdvanceContract.evidenceMaxPhotosPerBatch
            : max(0, SalaryAdvanceContract.evidenceMaxPhotosPerBatch - SalaryAdvanceContract.countCurrentCycleEvidencePhotos(detail: detail))
        let cappedReceipts = Array(receipts.prefix(maxSlots))

        salaryAdvanceDetailError = nil
        salaryAdvanceEvidenceError = nil
        salaryAdvanceConflictBanner = nil
        salaryAdvanceActionSubmitting = true

        // Step 1: Execute primary action (`CONFIRM_DISBURSED` or `APPROVE`)
        let primaryRes = await salaryAdvanceService.submitTransitionAction(
            requestId: reqId,
            action: cleanAction,
            expectedVersion: detail.request.version,
            messageText: cleanNote.isEmpty ? nil : cleanNote,
            idempotencyKey: salaryAdvanceActionIdempotencyKey
        )
        salaryAdvanceActionIdempotencyKey = UUID().uuidString.lowercased()

        var latestDetail: SalaryAdvanceRequestDetail
        switch primaryRes {
        case .success(let updated, _):
            latestDetail = updated
            applyUpdatedSalaryAdvanceDetail(updated)
        case .failure(let message, let httpStatus, let errorCode, _):
            salaryAdvanceActionSubmitting = false
            if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                salaryAdvanceConflictBanner = message
                await loadSalaryAdvanceRequestDetail(reqId)
                await loadSalaryAdvanceRequests(append: false, cursor: nil)
            } else {
                salaryAdvanceDetailError = message
            }
            return (false, message)
        }

        // Step 2: If `APPROVE` with checkbox checked and server authorizes disbursement, run `CONFIRM_DISBURSED`
        var didConfirmDisbursed = (cleanAction == "CONFIRM_DISBURSED")
        let canFollowUpDisburse = cleanAction == "APPROVE"
            && confirmDisbursed
            && (latestDetail.request.canConfirmDisbursed || latestDetail.request.allowedActions.canConfirmDisbursed)
        if canFollowUpDisburse {
            let disbRes = await salaryAdvanceService.submitTransitionAction(
                requestId: reqId,
                action: "CONFIRM_DISBURSED",
                expectedVersion: latestDetail.request.version,
                messageText: cleanNote.isEmpty ? nil : cleanNote,
                idempotencyKey: UUID().uuidString.lowercased()
            )
            switch disbRes {
            case .success(let afterDisb, _):
                latestDetail = afterDisb
                didConfirmDisbursed = true
                applyUpdatedSalaryAdvanceDetail(afterDisb)
            case .failure(let message, let httpStatus, let errorCode, _):
                salaryAdvanceActionSubmitting = false
                if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                    salaryAdvanceConflictBanner = message
                    await loadSalaryAdvanceRequestDetail(reqId)
                }
                await loadSalaryAdvanceRequests(append: false, cursor: nil)
                let combinedMsg = "Đã chấp thuận yêu cầu nhưng xác nhận chi tiền thất bại: \(message)"
                salaryAdvanceDetailError = combinedMsg
                return (false, combinedMsg)
            }
        }
        salaryAdvanceActionSubmitting = false

        // Step 3: Upload optional Bill CK / Phiếu chi photos if authorized by server
        let shouldUploadReceipts = didConfirmDisbursed && !cappedReceipts.isEmpty
        if shouldUploadReceipts {
            if !latestDetail.request.allowedActions.canUploadEvidence {
                await loadSalaryAdvanceRequests(append: false, cursor: nil)
                let msg = "Đã xác nhận chi tiền nhưng tài khoản chưa có quyền tải chứng từ lên phiếu này."
                salaryAdvanceEvidenceError = msg
                return (false, msg)
            }

            salaryAdvanceEvidenceUploading = true
            salaryAdvanceEvidenceUploadProgress = nil
            var nextVersion = latestDetail.request.version
            var uploadedCount = 0

            for (idx, item) in cappedReceipts.enumerated() {
                salaryAdvanceEvidenceUploadProgress = "Đang tải chứng từ \(idx + 1)/\(cappedReceipts.count)..."
                let lowerName = item.fileName.lowercased()
                let inferredMime = lowerName.hasSuffix(".png") ? "image/png" : "image/jpeg"
                let attachment = LocalAttachmentItem(fileName: item.fileName, mimeType: inferredMime, data: item.data)
                let preparedPayload: PreparedContractUploadPayload
                do {
                    preparedPayload = try PdfContractMerger.prepareContractUploadPayload(attachments: [attachment])
                } catch {
                    salaryAdvanceEvidenceUploading = false
                    salaryAdvanceEvidenceUploadProgress = nil
                    await loadSalaryAdvanceRequests(append: false, cursor: nil)
                    let msg = uploadedCount > 0
                        ? "Đã xác nhận chi và tải \(uploadedCount)/\(cappedReceipts.count) ảnh; lỗi ảnh #\(idx + 1): \(error.localizedDescription)"
                        : "Đã xác nhận chi tiền nhưng lỗi xử lý ảnh #\(idx + 1): \(error.localizedDescription)"
                    salaryAdvanceEvidenceError = msg
                    return (false, msg)
                }

                let uploadRes = await salaryAdvanceService.uploadEvidenceBytes(
                    requestId: reqId,
                    expectedVersion: nextVersion,
                    imageData: preparedPayload.data,
                    mimeType: preparedPayload.mimeType,
                    captionNote: cleanNote.isEmpty ? nil : cleanNote,
                    reserveIdempotencyKey: UUID().uuidString.lowercased(),
                    finalizeIdempotencyKey: UUID().uuidString.lowercased()
                )
                switch uploadRes {
                case .success(let afterUpload, _):
                    latestDetail = afterUpload
                    nextVersion = afterUpload.request.version
                    uploadedCount += 1
                    applyUpdatedSalaryAdvanceDetail(afterUpload)
                case .failure(let message, let httpStatus, let errorCode, _):
                    salaryAdvanceEvidenceUploading = false
                    salaryAdvanceEvidenceUploadProgress = nil
                    if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                        salaryAdvanceConflictBanner = message
                        await loadSalaryAdvanceRequestDetail(reqId)
                    }
                    await loadSalaryAdvanceRequests(append: false, cursor: nil)
                    let msg = uploadedCount > 0
                        ? "Đã xác nhận chi và tải \(uploadedCount)/\(cappedReceipts.count) ảnh; lỗi ảnh #\(idx + 1): \(message)"
                        : "Đã xác nhận chi tiền nhưng tải chứng từ thất bại: \(message)"
                    salaryAdvanceEvidenceError = msg
                    return (false, msg)
                }
            }

            salaryAdvanceEvidenceUploading = false
            salaryAdvanceEvidenceUploadProgress = nil
            await loadSalaryAdvanceRequests(append: false, cursor: nil)
            showBanner(
                cleanAction == "APPROVE"
                    ? "Đã chấp thuận, xác nhận chi tiền và tải lên \(uploadedCount) ảnh chứng từ."
                    : "Đã xác nhận chi tiền và tải lên \(uploadedCount) ảnh chứng từ."
            )
            return (true, nil)
        }

        await loadSalaryAdvanceRequests(append: false, cursor: nil)
        if cleanAction == "APPROVE" {
            showBanner(didConfirmDisbursed ? "Đã chấp thuận & xác nhận đã chi tiền." : "Đã chấp thuận yêu cầu ứng lương.")
        } else {
            showBanner("Đã xác nhận chi tiền ứng lương.")
        }
        return (true, nil)
    }

    // MARK: - Salary Advance Quick STK / BANK_QR Update (Create SA Screen)

    public func loadSalaryAdvanceQuickBankCatalogIfNeeded() async {
        guard salaryAdvanceQuickBankCatalog.isEmpty, !salaryAdvanceQuickBankCatalogLoading else { return }
        salaryAdvanceQuickBankCatalogLoading = true
        let res = await directEntryService.fetchAssigneeOptions()
        salaryAdvanceQuickBankCatalogLoading = false
        if case .success(let options, _) = res {
            salaryAdvanceQuickBankCatalog = options.catalogBanks
        }
    }

    public func saveSalaryAdvanceQuickBankAccount(
        bankId: String?,
        customBankName: String?,
        accountNumber: String,
        accountHolderName: String
    ) async -> Bool {
        guard let worker = selectedSalaryAdvanceWorker,
              let projectId = salaryAdvanceSelectedProjectId, !projectId.isEmpty,
              !salaryAdvanceQuickBankSaving else {
            return false
        }
        salaryAdvanceQuickBankError = nil

        let patch: [String: Any]
        let validated = SalaryAdvanceContract.validateQuickBankAccountInput(
            bankId: bankId,
            customBankName: customBankName,
            accountNumber: accountNumber,
            accountHolderName: accountHolderName
        )
        do {
            patch = try SalaryAdvanceContract.buildQuickBankPrivilegedEditPatch(
                bankId: bankId,
                customBankName: customBankName,
                accountNumber: accountNumber,
                accountHolderName: accountHolderName
            )
        } catch {
            salaryAdvanceQuickBankError = error.localizedDescription
            return false
        }

        let entryId = worker.workerEntryId
        let refreshSearch = salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? worker.employeeCode
            : salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)

        salaryAdvanceQuickBankSaving = true
        defer { salaryAdvanceQuickBankSaving = false }

        let detailRes = await directEntryService.fetchWorkerEntryDetail(entryId: entryId)
        guard case .success(let entryDetail, _) = detailRes else {
            salaryAdvanceQuickBankError = "Không đọc được phiên bản hồ sơ NLĐ để cập nhật STK. Vui lòng thử lại."
            return false
        }

        let editRes = await directEntryService.submitPrivilegedEdit(
            entryId: entryId,
            expectedEntryVersion: entryDetail.version,
            patch: patch,
            reason: "Cập nhật nhanh STK nhận tiền từ màn hình ứng lương"
        )
        switch editRes {
        case .success:
            showBanner("Đã cập nhật STK cho \(worker.displayName) · STK \(validated.sanitizedAccountNumber).")
            await loadSalaryAdvanceProjectWorkers(projectId: projectId, search: refreshSearch, cursor: nil, append: false)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            let code = (errorCode ?? "").uppercased()
            if code == "FORBIDDEN" || httpStatus == 403 {
                salaryAdvanceQuickBankError = "Tài khoản hiện tại không có quyền cập nhật trực tiếp hồ sơ NLĐ này."
            } else if code == "ENTRY_VERSION_CONFLICT" || httpStatus == 409 {
                salaryAdvanceQuickBankError = "Hồ sơ NLĐ vừa có thay đổi mới, vui lòng bấm «Lưu STK vào hồ sơ NLĐ» lại."
            } else {
                salaryAdvanceQuickBankError = message.isEmpty
                    ? "Không thể cập nhật STK vào hồ sơ NLĐ. Vui lòng kiểm tra lại thông tin."
                    : message
            }
            return false
        }
    }

    public func uploadSalaryAdvanceQuickBankQr(
        data: Data,
        fileName: String,
        mimeType: String
    ) async -> Bool {
        guard let worker = selectedSalaryAdvanceWorker,
              let projectId = salaryAdvanceSelectedProjectId, !projectId.isEmpty,
              !salaryAdvanceQuickQrUploading else {
            return false
        }
        salaryAdvanceQuickQrError = nil

        let cleanMime = mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanMime == "image/jpeg" || cleanMime == "image/png" else {
            salaryAdvanceQuickQrError = "Ảnh mã QR chỉ chấp nhận định dạng JPEG hoặc PNG."
            return false
        }
        guard data.count >= 1 && data.count <= SalaryAdvanceContract.evidenceMaxBytes else {
            salaryAdvanceQuickQrError = "Ảnh mã QR phải lớn hơn 0 và không vượt quá 10 MB."
            return false
        }

        let entryId = worker.workerEntryId
        let refreshSearch = salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? worker.employeeCode
            : salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)

        salaryAdvanceQuickQrUploading = true
        defer { salaryAdvanceQuickQrUploading = false }

        let detailRes = await directEntryService.fetchWorkerEntryDetail(entryId: entryId)
        guard case .success(let entryDetail, _) = detailRes else {
            salaryAdvanceQuickQrError = "Không đọc được phiên bản hồ sơ NLĐ để tải ảnh mã QR. Vui lòng thử lại."
            return false
        }

        let attachment = LocalAttachmentItem(fileName: fileName, mimeType: cleanMime, data: data)
        let uploadRes = await directEntryService.uploadEntryDocumentAttachments(
            entryIdUuid: entryId,
            docType: DirectEntryContract.docTypeBankQr,
            attachments: [attachment],
            initialEntryVersion: entryDetail.version
        )
        switch uploadRes {
        case .success:
            showBanner("Đã tải ảnh mã QR nhận tiền (BANK_QR) cho \(worker.displayName).")
            await loadSalaryAdvanceProjectWorkers(projectId: projectId, search: refreshSearch, cursor: nil, append: false)
            return true
        case .failure(let message, _, _, _):
            salaryAdvanceQuickQrError = message.isEmpty
                ? "Không thể tải ảnh mã QR nhận tiền. Vui lòng thử lại."
                : message
            return false
        }
    }

    // MARK: - Quick WORKER_PORTRAIT Instant Upload on CASH Requests (BI commit 02955862)

    public func uploadSalaryAdvanceQuickWorkerPortrait(
        data: Data,
        fileName: String,
        mimeType: String
    ) async -> Bool {
        guard let worker = selectedSalaryAdvanceWorker,
              let projectId = salaryAdvanceSelectedProjectId, !projectId.isEmpty,
              !salaryAdvanceQuickPortraitUploading else {
            return false
        }
        salaryAdvanceQuickPortraitError = nil

        if let validationErr = SalaryAdvanceContract.validateQuickWorkerPortraitFile(
            mimeType: mimeType,
            sizeBytes: data.count
        ) {
            salaryAdvanceQuickPortraitError = validationErr
            return false
        }

        let entryId = worker.workerEntryId
        let refreshSearch = salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? worker.employeeCode
            : salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)

        salaryAdvanceQuickPortraitUploading = true
        defer { salaryAdvanceQuickPortraitUploading = false }

        let detailRes = await directEntryService.fetchWorkerEntryDetail(entryId: entryId)
        guard case .success(let entryDetail, _) = detailRes else {
            salaryAdvanceQuickPortraitError = "Không đọc được phiên bản hồ sơ NLĐ để tải ảnh chân dung. Vui lòng thử lại."
            return false
        }

        let cleanMime = mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let attachment = LocalAttachmentItem(fileName: fileName, mimeType: cleanMime, data: data)
        let uploadRes = await directEntryService.uploadEntryDocumentAttachments(
            entryIdUuid: entryId,
            docType: DirectEntryContract.docTypeWorkerPortrait,
            attachments: [attachment],
            initialEntryVersion: entryDetail.version,
            reason: "Cập nhật nhanh ảnh chân dung hồ sơ NLĐ từ màn hình ứng lương",
            idempotencyKeyPrefix: "sa-qpt"
        )
        switch uploadRes {
        case .success:
            showBanner("Đã cập nhật ảnh chân dung hồ sơ NLĐ")
            await loadSalaryAdvanceProjectWorkers(projectId: projectId, search: refreshSearch, cursor: nil, append: false)
            return true
        case .failure(let message, _, _, _):
            salaryAdvanceQuickPortraitError = message.isEmpty
                ? "Không thể tải ảnh chân dung hồ sơ NLĐ. Vui lòng thử lại."
                : message
            return false
        }
    }

    public func uploadSalaryAdvanceDetailWorkerPortrait(
        data: Data,
        fileName: String,
        mimeType: String
    ) async -> Bool {
        guard let activeDetail = salaryAdvanceActiveDetail,
              !salaryAdvanceDetailPortraitUploading else {
            return false
        }
        salaryAdvanceDetailPortraitError = nil

        if let validationErr = SalaryAdvanceContract.validateQuickWorkerPortraitFile(
            mimeType: mimeType,
            sizeBytes: data.count
        ) {
            salaryAdvanceDetailPortraitError = validationErr
            return false
        }

        let entryId = activeDetail.request.workerEntryId
        let targetRequestId = activeDetail.request.requestId

        salaryAdvanceDetailPortraitUploading = true
        defer { salaryAdvanceDetailPortraitUploading = false }

        let detailRes = await directEntryService.fetchWorkerEntryDetail(entryId: entryId)
        guard case .success(let entryDetail, _) = detailRes else {
            salaryAdvanceDetailPortraitError = "Không đọc được phiên bản hồ sơ NLĐ để tải ảnh chân dung. Vui lòng thử lại."
            return false
        }

        let cleanMime = mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let attachment = LocalAttachmentItem(fileName: fileName, mimeType: cleanMime, data: data)
        let uploadRes = await directEntryService.uploadEntryDocumentAttachments(
            entryIdUuid: entryId,
            docType: DirectEntryContract.docTypeWorkerPortrait,
            attachments: [attachment],
            initialEntryVersion: entryDetail.version,
            reason: "Cập nhật nhanh ảnh chân dung hồ sơ NLĐ trên phiếu ứng lương tiền mặt",
            idempotencyKeyPrefix: "sa-dpt"
        )
        switch uploadRes {
        case .success:
            showBanner("Đã cập nhật ảnh chân dung hồ sơ NLĐ")
            if salaryAdvanceSelectedRequestId == targetRequestId {
                await loadSalaryAdvanceRequestDetail(targetRequestId)
            }
            await loadSalaryAdvanceRequests(append: false, cursor: nil)
            return true
        case .failure(let message, _, _, _):
            salaryAdvanceDetailPortraitError = message.isEmpty
                ? "Không thể tải ảnh chân dung hồ sơ NLĐ. Vui lòng thử lại."
                : message
            return false
        }
    }

    public func updateSalaryAdvanceEvidenceCaptionDraft(_ caption: String) {
        guard !salaryAdvanceEvidenceUploading else { return }
        salaryAdvanceEvidenceCaptionDraft = String(caption.prefix(1000))
        salaryAdvanceEvidenceError = nil
    }

    public func uploadSalaryAdvanceEvidenceData(_ rawData: Data, fileName: String = "evidence.jpg") async {
        await uploadSalaryAdvanceEvidenceBatch([(data: rawData, fileName: fileName)])
    }

    public func uploadSalaryAdvanceEvidenceBatch(_ items: [(data: Data, fileName: String)]) async {
        guard !salaryAdvanceEvidenceUploading,
              let detail = salaryAdvanceActiveDetail,
              detail.request.allowedActions.canUploadEvidence else { return }

        let cappedItems = Array(items.prefix(SalaryAdvanceContract.evidenceMaxPhotosPerBatch))
        guard !cappedItems.isEmpty else { return }

        salaryAdvanceEvidenceError = nil
        salaryAdvanceConflictBanner = nil
        salaryAdvanceEvidenceUploading = true
        salaryAdvanceEvidenceUploadProgress = nil

        let reqId = detail.request.requestId
        var expectedVersion = detail.request.version
        let captionDraft = salaryAdvanceEvidenceCaptionDraft
        let totalCount = cappedItems.count
        var uploadedCount = 0

        for (idx, item) in cappedItems.enumerated() {
            salaryAdvanceEvidenceUploadProgress = "Đang tải ảnh \(idx + 1)/\(totalCount)..."

            let lowerName = item.fileName.lowercased()
            let inferredMime: String = lowerName.hasSuffix(".png") ? "image/png" : "image/jpeg"
            let attachment = LocalAttachmentItem(
                fileName: item.fileName,
                mimeType: inferredMime,
                data: item.data
            )
            let preparedPayload: PreparedContractUploadPayload
            do {
                preparedPayload = try PdfContractMerger.prepareContractUploadPayload(attachments: [attachment])
            } catch {
                salaryAdvanceEvidenceUploading = false
                salaryAdvanceEvidenceUploadProgress = nil
                salaryAdvanceEvidenceError = uploadedCount > 0
                    ? "Đã tải \(uploadedCount)/\(totalCount) ảnh. Lỗi ở ảnh \(idx + 1): \(error.localizedDescription)"
                    : error.localizedDescription
                if uploadedCount > 0 {
                    await loadSalaryAdvanceRequests(append: false, cursor: nil)
                }
                return
            }

            let reserveKey = idx == 0 ? salaryAdvanceEvidenceReserveKey : UUID().uuidString.lowercased()
            let finalizeKey = idx == 0 ? salaryAdvanceEvidenceFinalizeKey : UUID().uuidString.lowercased()

            let res = await salaryAdvanceService.uploadEvidenceBytes(
                requestId: reqId,
                expectedVersion: expectedVersion,
                imageData: preparedPayload.data,
                mimeType: preparedPayload.mimeType,
                captionNote: captionDraft,
                reserveIdempotencyKey: reserveKey,
                finalizeIdempotencyKey: finalizeKey
            )
            salaryAdvanceEvidenceReserveKey = UUID().uuidString.lowercased()
            salaryAdvanceEvidenceFinalizeKey = UUID().uuidString.lowercased()

            switch res {
            case .success(let updated, _):
                // Advance optimistic lock version from finalize response before uploading next photo
                // to prevent `409 SALARY_ADVANCE_VERSION_CONFLICT` during sequential multi-photo uploads.
                expectedVersion = updated.request.version
                uploadedCount += 1
                applyUpdatedSalaryAdvanceDetail(updated)
            case .failure(let message, let httpStatus, let errorCode, _):
                salaryAdvanceEvidenceUploading = false
                salaryAdvanceEvidenceUploadProgress = nil
                if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                    salaryAdvanceConflictBanner = message
                    await loadSalaryAdvanceRequestDetail(reqId)
                    await loadSalaryAdvanceRequests(append: false, cursor: nil)
                } else {
                    salaryAdvanceEvidenceError = uploadedCount > 0
                        ? "Đã tải \(uploadedCount)/\(totalCount) ảnh. Lỗi ở ảnh \(idx + 1): \(message)"
                        : message
                    if uploadedCount > 0 {
                        await loadSalaryAdvanceRequests(append: false, cursor: nil)
                    }
                }
                return
            }
        }

        salaryAdvanceEvidenceUploading = false
        salaryAdvanceEvidenceUploadProgress = nil
        salaryAdvanceEvidenceCaptionDraft = ""
        await loadSalaryAdvanceRequests(append: false, cursor: nil)
        showBanner(
            totalCount == 1
                ? "Đã tải lên ảnh chứng từ nhận tiền thành công."
                : "Đã tải lên \(uploadedCount) ảnh chứng từ thành công."
        )
    }

    public func submitSalaryAdvanceEvidenceReview(decision: String, note: String? = nil) async -> Bool {
        guard !salaryAdvanceEvidenceReviewSubmitting,
              let detail = salaryAdvanceActiveDetail,
              detail.request.allowedActions.canReviewEvidence else {
            return false
        }
        let currentEvVer = detail.request.currentEvidence?.evidenceVersion
            ?? detail.evidenceVersions.first?.evidenceVersion
            ?? 0
        guard currentEvVer >= 1 else {
            salaryAdvanceEvidenceError = "Chưa có phiên bản ảnh chứng từ để đối chiếu."
            return false
        }
        let rawKind = detail.request.currentEvidence?.evidenceKind
            ?? detail.evidenceVersions.first?.evidenceKind
            ?? (detail.request.paymentMethod.uppercased() == "BANK_TRANSFER" ? "BANK_TRANSFER_RECEIPT" : "CASH_HANDOVER_PHOTO")
        let cleanDecision = decision.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let reqId = detail.request.requestId
        let expectedVersion = detail.request.version
        let portraitDocId = detail.request.workerPortrait?.documentId
        let portraitVer = detail.request.workerPortrait?.version
        let idemKey = salaryAdvanceEvidenceReviewIdempotencyKey

        salaryAdvanceEvidenceError = nil
        salaryAdvanceConflictBanner = nil
        salaryAdvanceEvidenceReviewSubmitting = true

        let res = await salaryAdvanceService.reviewEvidence(
            requestId: reqId,
            expectedVersion: expectedVersion,
            evidenceVersion: currentEvVer,
            decision: cleanDecision,
            evidenceKind: rawKind,
            expectedWorkerPortraitDocumentId: portraitDocId,
            expectedWorkerPortraitVersion: portraitVer,
            note: note,
            idempotencyKey: idemKey
        )
        salaryAdvanceEvidenceReviewSubmitting = false

        switch res {
        case .success(let updated, _):
            salaryAdvanceEvidenceReviewIdempotencyKey = UUID().uuidString.lowercased()
            applyUpdatedSalaryAdvanceDetail(updated)
            await loadSalaryAdvanceRequests(append: false, cursor: nil)
            showBanner(
                cleanDecision == "REVIEWED"
                    ? "Đã xác nhận đối chiếu chứng từ."
                    : "Đã gửi yêu cầu chụp lại ảnh chứng từ."
            )
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if SalaryAdvanceContract.isConflictError(statusCode: httpStatus, errorCode: errorCode) {
                salaryAdvanceEvidenceReviewIdempotencyKey = UUID().uuidString.lowercased()
                salaryAdvanceConflictBanner = message
                await loadSalaryAdvanceRequestDetail(reqId)
                await loadSalaryAdvanceRequests(append: false, cursor: nil)
            } else {
                salaryAdvanceEvidenceError = message
            }
            return false
        }
    }

    // MARK: - Salary Advance Worker History (PM Modal)

    private static func currentVnYearMonth() -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        df.dateFormat = "yyyy-MM"
        return df.string(from: Date())
    }

    public func openSalaryAdvanceWorkerHistory() async {
        guard let worker = selectedSalaryAdvanceWorker,
              let projectId = salaryAdvanceSelectedProjectId, !projectId.isEmpty else { return }
        let defaultMonth = salaryAdvanceHistoryMonth.isEmpty ? Self.currentVnYearMonth() : salaryAdvanceHistoryMonth
        salaryAdvanceHistoryTargetRequestId = nil
        salaryAdvanceHistoryOpen = true
        salaryAdvanceHistoryPeriodMode = SalaryAdvanceContract.periodModeLast30Days
        salaryAdvanceHistoryMonth = defaultMonth
        salaryAdvanceHistoryLoading = true
        salaryAdvanceHistoryLoadingMore = false
        salaryAdvanceHistoryError = nil
        salaryAdvanceHistoryResponse = nil
        salaryAdvanceHistoryItems = []
        salaryAdvanceHistoryNextCursor = nil
        salaryAdvanceHistoryHasMore = false

        await fetchSalaryAdvanceWorkerHistoryInternal(
            requestId: nil,
            projectId: projectId,
            workerEntryId: worker.workerEntryId,
            periodMode: SalaryAdvanceContract.periodModeLast30Days,
            month: defaultMonth,
            fromDate: salaryAdvanceHistoryFromDate,
            toDate: salaryAdvanceHistoryToDate,
            cursor: nil,
            append: false
        )
    }

    public func openSalaryAdvanceRequestWorkerHistory(_ requestId: String) async {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        let defaultMonth = salaryAdvanceHistoryMonth.isEmpty ? Self.currentVnYearMonth() : salaryAdvanceHistoryMonth
        salaryAdvanceHistoryTargetRequestId = cleanId
        salaryAdvanceHistoryOpen = true
        salaryAdvanceHistoryPeriodMode = SalaryAdvanceContract.periodModeLast30Days
        salaryAdvanceHistoryMonth = defaultMonth
        salaryAdvanceHistoryLoading = true
        salaryAdvanceHistoryLoadingMore = false
        salaryAdvanceHistoryError = nil
        salaryAdvanceHistoryResponse = nil
        salaryAdvanceHistoryItems = []
        salaryAdvanceHistoryNextCursor = nil
        salaryAdvanceHistoryHasMore = false

        await fetchSalaryAdvanceWorkerHistoryInternal(
            requestId: cleanId,
            projectId: "",
            workerEntryId: "",
            periodMode: SalaryAdvanceContract.periodModeLast30Days,
            month: defaultMonth,
            fromDate: salaryAdvanceHistoryFromDate,
            toDate: salaryAdvanceHistoryToDate,
            cursor: nil,
            append: false
        )
    }

    public func closeSalaryAdvanceWorkerHistory() {
        salaryAdvanceHistoryOpen = false
        salaryAdvanceHistoryTargetRequestId = nil
        salaryAdvanceHistoryLoading = false
        salaryAdvanceHistoryLoadingMore = false
        salaryAdvanceHistoryError = nil
    }

    public func selectSalaryAdvanceHistoryPeriodMode(_ periodMode: String, month: String? = nil) async {
        let targetReqId = salaryAdvanceHistoryTargetRequestId
        let projectId = salaryAdvanceSelectedProjectId ?? ""
        let workerId = selectedSalaryAdvanceWorker?.workerEntryId ?? ""
        guard !(targetReqId ?? "").isEmpty || (!projectId.isEmpty && !workerId.isEmpty) else { return }

        let normalizedMode = periodMode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let nextMonth = (month ?? salaryAdvanceHistoryMonth).trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedMonth = nextMonth.isEmpty ? Self.currentVnYearMonth() : nextMonth

        salaryAdvanceHistoryPeriodMode = normalizedMode
        salaryAdvanceHistoryMonth = resolvedMonth
        salaryAdvanceHistoryError = nil

        if normalizedMode == SalaryAdvanceContract.periodModeCustomRange &&
            (salaryAdvanceHistoryFromDate.isEmpty || salaryAdvanceHistoryToDate.isEmpty) {
            return
        }

        await fetchSalaryAdvanceWorkerHistoryInternal(
            requestId: targetReqId,
            projectId: projectId,
            workerEntryId: workerId,
            periodMode: normalizedMode,
            month: resolvedMonth,
            fromDate: salaryAdvanceHistoryFromDate,
            toDate: salaryAdvanceHistoryToDate,
            cursor: nil,
            append: false
        )
    }

    public func applySalaryAdvanceHistoryCustomRange(fromDate: String, toDate: String) async {
        let targetReqId = salaryAdvanceHistoryTargetRequestId
        let projectId = salaryAdvanceSelectedProjectId ?? ""
        let workerId = selectedSalaryAdvanceWorker?.workerEntryId ?? ""
        guard !(targetReqId ?? "").isEmpty || (!projectId.isEmpty && !workerId.isEmpty) else { return }

        let f = fromDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = toDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !f.isEmpty && !t.isEmpty else {
            salaryAdvanceHistoryError = "Vui lòng nhập đầy đủ từ ngày và đến ngày (DD/MM/YYYY hoặc YYYY-MM-DD)."
            return
        }
        salaryAdvanceHistoryPeriodMode = SalaryAdvanceContract.periodModeCustomRange
        salaryAdvanceHistoryFromDate = f
        salaryAdvanceHistoryToDate = t
        salaryAdvanceHistoryError = nil

        await fetchSalaryAdvanceWorkerHistoryInternal(
            requestId: targetReqId,
            projectId: projectId,
            workerEntryId: workerId,
            periodMode: SalaryAdvanceContract.periodModeCustomRange,
            month: salaryAdvanceHistoryMonth,
            fromDate: f,
            toDate: t,
            cursor: nil,
            append: false
        )
    }

    public func loadMoreSalaryAdvanceWorkerHistory() async {
        let targetReqId = salaryAdvanceHistoryTargetRequestId
        let projectId = salaryAdvanceSelectedProjectId ?? ""
        let workerId = selectedSalaryAdvanceWorker?.workerEntryId ?? ""
        guard !salaryAdvanceHistoryLoading,
              !salaryAdvanceHistoryLoadingMore,
              salaryAdvanceHistoryHasMore,
              let cursor = salaryAdvanceHistoryNextCursor, !cursor.isEmpty,
              (!(targetReqId ?? "").isEmpty || (!projectId.isEmpty && !workerId.isEmpty)) else {
            return
        }
        await fetchSalaryAdvanceWorkerHistoryInternal(
            requestId: targetReqId,
            projectId: projectId,
            workerEntryId: workerId,
            periodMode: salaryAdvanceHistoryPeriodMode,
            month: salaryAdvanceHistoryMonth,
            fromDate: salaryAdvanceHistoryFromDate,
            toDate: salaryAdvanceHistoryToDate,
            cursor: cursor,
            append: true
        )
    }

    private func fetchSalaryAdvanceWorkerHistoryInternal(
        requestId: String?,
        projectId: String,
        workerEntryId: String,
        periodMode: String,
        month: String,
        fromDate: String,
        toDate: String,
        cursor: String?,
        append: Bool
    ) async {
        if append {
            salaryAdvanceHistoryLoadingMore = true
        } else {
            salaryAdvanceHistoryLoading = true
            salaryAdvanceHistoryError = nil
        }

        let res: MiniBiApiResult<SalaryAdvanceWorkerHistoryResponse>
        if let reqId = requestId, !reqId.isEmpty {
            res = await salaryAdvanceService.fetchWorkerHistoryForRequest(
                requestId: reqId,
                periodMode: periodMode,
                month: periodMode == SalaryAdvanceContract.periodModeMonth ? month : nil,
                fromDate: periodMode == SalaryAdvanceContract.periodModeCustomRange ? fromDate : nil,
                toDate: periodMode == SalaryAdvanceContract.periodModeCustomRange ? toDate : nil,
                cursor: cursor,
                pageSize: 20
            )
        } else {
            res = await salaryAdvanceService.fetchWorkerHistoryForPm(
                projectId: projectId,
                workerEntryId: workerEntryId,
                periodMode: periodMode,
                month: periodMode == SalaryAdvanceContract.periodModeMonth ? month : nil,
                fromDate: periodMode == SalaryAdvanceContract.periodModeCustomRange ? fromDate : nil,
                toDate: periodMode == SalaryAdvanceContract.periodModeCustomRange ? toDate : nil,
                cursor: cursor,
                pageSize: 20
            )
        }

        if append {
            salaryAdvanceHistoryLoadingMore = false
        } else {
            salaryAdvanceHistoryLoading = false
        }

        switch res {
        case .success(let payload, _):
            let combined = append ? (salaryAdvanceHistoryItems + payload.items) : payload.items
            salaryAdvanceHistoryResponse = payload
            salaryAdvanceHistoryItems = combined
            salaryAdvanceHistoryNextCursor = payload.nextCursor
            salaryAdvanceHistoryHasMore = payload.hasMore
            salaryAdvanceHistoryError = nil
        case .failure(let message, _, _, _):
            guard !res.isCancelledRequest else { return }
            salaryAdvanceHistoryError = message
        }
    }

    // MARK: - Attendance Actions

    public var attendancePendingCount: Int {
        attendanceOutboxItems.filter {
            AttendanceContract.isRetryableStatus($0.status) || $0.status == AttendanceContract.statusUploading
        }.count
    }

    public func refreshAttendanceTimeEvaluation() {
        attendanceTimeEvaluation = timeAnchorManager.evaluateAnchor()
    }

    public func canAttemptTimeAnchorAutoSync() -> Bool {
        !isSyncingTimeAnchor && timeAnchorManager.clock.elapsedRealtimeMs() >= nextAllowedTimeAnchorSyncElapsedMs
    }

    public func canAttemptOutboxAutoFlush() -> Bool {
        !isSyncingAttendance && !isSubmittingAttendance && timeAnchorManager.clock.elapsedRealtimeMs() >= nextAllowedOutboxFlushElapsedMs
    }

    private func recordTimeAnchorSyncSuccess() {
        timeAnchorBackoffAttempt = 0
        nextAllowedTimeAnchorSyncElapsedMs = 0
    }

    private func recordTimeAnchorSyncFailure(httpStatus: Int?) {
        guard AttendanceRetryBackoffPolicy.isRetryableFailure(httpStatus: httpStatus) else { return }
        timeAnchorBackoffAttempt += 1
        let delayMs = AttendanceRetryBackoffPolicy.computeDelayMs(
            attempt: timeAnchorBackoffAttempt,
            jitterSample: backoffJitterProvider()
        )
        nextAllowedTimeAnchorSyncElapsedMs = timeAnchorManager.clock.elapsedRealtimeMs() + delayMs
    }

    private func recordOutboxFlushSuccess() {
        outboxBackoffAttempt = 0
        nextAllowedOutboxFlushElapsedMs = 0
    }

    private func recordOutboxFlushFailure(httpStatus: Int?) {
        guard AttendanceRetryBackoffPolicy.isRetryableFailure(httpStatus: httpStatus) else { return }
        outboxBackoffAttempt += 1
        let delayMs = AttendanceRetryBackoffPolicy.computeDelayMs(
            attempt: outboxBackoffAttempt,
            jitterSample: backoffJitterProvider()
        )
        nextAllowedOutboxFlushElapsedMs = timeAnchorManager.clock.elapsedRealtimeMs() + delayMs
    }

    /// Operation 1 (isolated): Synchronizes the server time anchor (`GET /api/attendance/time`) ONLY.
    /// Never chains check-in (`POST /api/attendance/check-in`) or history (`GET /api/attendance/history`).
    @discardableResult
    public func syncAttendanceTimeAnchorOnly(force: Bool = false, isAutomatic: Bool = false) async -> Bool {
        guard let token = captureSessionToken() else { return false }
        if isAutomatic && !canAttemptTimeAnchorAutoSync() {
            return false
        }
        if !force {
            let eval = timeAnchorManager.evaluateAnchor()
            if eval.isTrusted, let remaining = eval.remainingValidMs, remaining > AttendanceTimeContract.refreshBeforeExpiryMs {
                attendanceTimeEvaluation = eval
                return true
            }
        }
        guard !isSyncingTimeAnchor else { return false }
        isSyncingTimeAnchor = true
        defer {
            isSyncingTimeAnchor = false
        }

        let res = await timeAnchorManager.syncTimeAnchor()
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        attendanceTimeEvaluation = timeAnchorManager.evaluateAnchor()

        switch res {
        case .success:
            recordTimeAnchorSyncSuccess()
            return true
        case .failure(_, let httpStatus, _, _):
            recordTimeAnchorSyncFailure(httpStatus: httpStatus)
            return false
        }
    }

    public func syncAttendanceTimeAnchor() async {
        _ = await syncAttendanceTimeAnchorOnly(force: true, isAutomatic: false)
    }

    /// Operation 2 (isolated): Flushes retryable offline outbox records (`POST /api/attendance/check-in`).
    /// Only refreshes server history (`GET /api/attendance/history`) when at least one record is newly synced (`syncedCount > 0`).
    /// Never refreshes history when check-in fails.
    @discardableResult
    public func flushAttendanceOutboxOnly(isManual: Bool = false) async -> AttendanceOutboxFlushSummary {
        let emptySummary = AttendanceOutboxFlushSummary(
            processedCount: 0,
            syncedCount: 0,
            retryableFailureCount: 0,
            remainingRetryableCount: attendancePendingCount
        )
        guard let token = captureSessionToken(),
              let userKey = currentUser?.username.trimmingCharacters(in: .whitespacesAndNewlines),
              !userKey.isEmpty else {
            return emptySummary
        }
        guard !isSyncingAttendance && !isSubmittingAttendance else {
            return emptySummary
        }
        if !isManual && !canAttemptOutboxAutoFlush() {
            return emptySummary
        }
        attendanceOutboxService.recoverInterruptedUploads()
        guard attendanceOutboxService.pendingCountForUser(userKey: userKey) > 0 else {
            return emptySummary
        }

        isSyncingAttendance = true
        defer {
            isSyncingAttendance = false
        }

        let summary = await attendanceOutboxService.flushRetryableOutboxWithSummary(userKey: userKey)
        guard !Task.isCancelled, isSessionValid(token) else {
            return summary
        }

        if summary.retryableFailureCount > 0 {
            recordOutboxFlushFailure(httpStatus: summary.lastFailureHttpStatus)
        } else if summary.syncedCount > 0 && summary.remainingRetryableCount == 0 {
            recordOutboxFlushSuccess()
        }

        attendanceOutboxItems = attendanceOutboxService.listItemsForUser(userKey: userKey)

        if summary.syncedCount > 0 {
            _ = await refreshAttendanceHistoryOnly(force: true)
        }

        return summary
    }

    /// Operation 3 (isolated): Refreshes server attendance history (`GET /api/attendance/history`).
    @discardableResult
    public func refreshAttendanceHistoryOnly(force: Bool = false) async -> Bool {
        guard let token = captureSessionToken(),
              let userKey = currentUser?.username.trimmingCharacters(in: .whitespacesAndNewlines),
              !userKey.isEmpty else {
            return false
        }
        if !force && hasLoadedAttendanceHistoryInSession {
            return true
        }
        let targetDate = selectedAttendanceHistoryDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDate = LeaveContract.isValidIsoDate(targetDate) ? targetDate : LeaveContract.todayVietnamIsoDate()
        let histRes = await attendanceOutboxService.syncServerHistoryForUser(
            userKey: userKey,
            fromDate: resolvedDate,
            toDate: resolvedDate,
            page: 1,
            pageSize: Self.leaveInboxPageSize
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch histRes {
        case .success(let data, _):
            hasLoadedAttendanceHistoryInSession = true
            attendanceOutboxItems = data.items
            todayServerAttendanceCount = data.todayCount
            attendanceHistoryPage = 1
            attendanceHistoryHasMore = attendanceOutboxService.lastHistorySyncHasMore
            attendanceHistoryTotalCount = attendanceOutboxService.lastHistorySyncTotalCount
            if let empName = attendanceOutboxService.lastResolvedEmployeeDisplayName {
                applyResolvedCurrentUserFullNameIfNeeded(empName)
            }
            return true
        case .failure:
            attendanceOutboxItems = attendanceOutboxService.listItemsForUser(userKey: userKey)
            return false
        }
    }

    public func selectAttendanceHistoryDate(_ dateIso: String) {
        let clean = dateIso.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LeaveContract.isValidIsoDate(clean) else { return }
        let todayIso = LeaveContract.todayVietnamIsoDate()
        let clamped = clean > todayIso ? todayIso : clean
        selectedAttendanceHistoryDate = clamped
        attendanceHistoryPage = 1
        Task {
            _ = await refreshAttendanceHistoryOnly(force: true)
        }
    }

    public func loadMoreAttendanceHistory() async {
        guard let token = captureSessionToken(),
              let userKey = currentUser?.username.trimmingCharacters(in: .whitespacesAndNewlines),
              !userKey.isEmpty,
              attendanceHistoryHasMore,
              !isLoadingMoreAttendanceHistory,
              !isSyncingAttendance else {
            return
        }
        let targetDate = selectedAttendanceHistoryDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDate = LeaveContract.isValidIsoDate(targetDate) ? targetDate : LeaveContract.todayVietnamIsoDate()
        let nextPage = attendanceHistoryPage + 1
        isLoadingMoreAttendanceHistory = true
        defer {
            isLoadingMoreAttendanceHistory = false
        }
        let histRes = await attendanceOutboxService.syncServerHistoryForUser(
            userKey: userKey,
            fromDate: resolvedDate,
            toDate: resolvedDate,
            page: nextPage,
            pageSize: Self.leaveInboxPageSize
        )
        guard !Task.isCancelled, isSessionValid(token), selectedAttendanceHistoryDate == resolvedDate else { return }
        if case .success(let data, _) = histRes {
            attendanceOutboxItems = data.items
            todayServerAttendanceCount = data.todayCount
            attendanceHistoryPage = nextPage
            attendanceHistoryHasMore = attendanceOutboxService.lastHistorySyncHasMore
            attendanceHistoryTotalCount = max(attendanceHistoryTotalCount, attendanceOutboxService.lastHistorySyncTotalCount)
        }
    }

    /// Deduplicated initial load flow for the `Chấm công` screen (at most once per authenticated session generation).
    /// Respects strict failure gates:
    /// - If `GET /api/attendance/time` fails -> does NOT call `check-in` or `history`.
    /// - If `POST /api/attendance/check-in` fails -> does NOT call `history`.
    public func loadInitialAttendanceScreenDataIfNeeded() async {
        guard captureSessionToken() != nil else { return }
        await runDeduplicatedSessionTask(key: "attendance_initial_load") { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            let isFirstLoadInSession = (self.initialAttendanceLoadedGeneration != token.generation)
            if isFirstLoadInSession {
                self.initialAttendanceLoadedGeneration = token.generation

                let timeOk = await self.syncAttendanceTimeAnchorOnly(force: true, isAutomatic: true)
                guard !Task.isCancelled, self.isSessionValid(token) else { return }

                if timeOk, let userKey = self.currentUser?.username.trimmingCharacters(in: .whitespacesAndNewlines), !userKey.isEmpty {
                    self.attendanceOutboxService.recoverInterruptedUploads()
                    if self.attendanceOutboxService.pendingCountForUser(userKey: userKey) > 0 {
                        let flushSummary = await self.flushAttendanceOutboxOnly(isManual: false)
                        guard !Task.isCancelled, self.isSessionValid(token) else { return }
                        if flushSummary.retryableFailureCount == 0 && !self.hasLoadedAttendanceHistoryInSession {
                            _ = await self.refreshAttendanceHistoryOnly(force: false)
                        }
                    } else {
                        _ = await self.refreshAttendanceHistoryOnly(force: false)
                    }
                }
            } else {
                _ = await self.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
            }

            guard !Task.isCancelled, self.isSessionValid(token) else { return }
            if self.myLeaveSummary == nil && !self.isLoadingMyLeave {
                await self.refreshMyLeaveSummary(year: self.leaveYear)
            }
            guard !Task.isCancelled, self.isSessionValid(token) else { return }
            if self.myExplanationsOverview == nil && !self.isLoadingMyExplanations {
                await self.refreshMyAttendanceExplanations()
            }
        }
    }

    public func submitAttendanceCheckIn(
        lat: Double,
        lng: Double,
        accuracyM: Double?,
        photoData: Data,
        note: String,
        frozenTimestamp: CapturedAttendanceTimestamp? = nil
    ) async {
        let userKey = currentUser?.username ?? "guest"
        isSubmittingAttendance = true
        defer {
            isSubmittingAttendance = false
        }
        let (item, apiResult) = await attendanceOutboxService.submitCheckIn(
            userKey: userKey,
            lat: lat,
            lng: lng,
            accuracyM: accuracyM,
            locationCapturedAt: frozenTimestamp?.capturedAtIso,
            photoData: photoData,
            mimeType: "image/jpeg",
            note: note,
            captureTimestampOverride: frozenTimestamp
        )
        attendanceOutboxItems = attendanceOutboxService.listItemsForUser(userKey: userKey)

        switch apiResult {
        case .success:
            recordOutboxFlushSuccess()
            if let empName = attendanceOutboxService.lastResolvedEmployeeDisplayName {
                applyResolvedCurrentUserFullNameIfNeeded(empName)
            }
            todayServerAttendanceCount = max(
                todayServerAttendanceCount,
                attendanceOutboxService.todaySyncedCountForUser(userKey: userKey)
            )
            _ = await refreshAttendanceHistoryOnly(force: true)
            showBanner("Chấm công thành công! Đã đồng bộ lên máy chủ.")
        case .failure(let message, let httpStatus, _, _):
            if item.status == AttendanceContract.statusFailedPermanent {
                showBanner(message, isError: true)
            } else {
                recordOutboxFlushFailure(httpStatus: httpStatus)
                showBanner("Đã lưu chấm công vào hàng đợi ngoại tuyến (\(message)). Sẽ tự động gửi bù khi có mạng.", isError: false)
            }
        }
    }

    public func flushAttendanceOutboxNow() async {
        guard let userKey = currentUser?.username.trimmingCharacters(in: .whitespacesAndNewlines),
              !userKey.isEmpty else { return }
        guard !isSyncingAttendance && !isSubmittingAttendance else { return }

        attendanceOutboxService.recoverInterruptedUploads()
        if attendanceOutboxService.pendingCountForUser(userKey: userKey) > 0 {
            let summary = await flushAttendanceOutboxOnly(isManual: true)
            if summary.syncedCount > 0 {
                showBanner("Đã gửi bù thành công \(summary.syncedCount) bản ghi chấm công.")
            } else if summary.retryableFailureCount > 0 {
                showBanner("Chưa thể gửi bù chấm công lúc này. Sẽ thử lại sau theo chu kỳ an toàn.", isError: true)
            }
        } else {
            isSyncingAttendance = true
            defer {
                isSyncingAttendance = false
            }
            _ = await refreshAttendanceHistoryOnly(force: true)
            showBanner("Đã đồng bộ trạng thái chấm công.")
        }
    }

    // MARK: - Leave Request ("Xin nghỉ") & Leave Approval ("Duyệt nghỉ") Actions

    public static let leaveInboxPageSize: Int = 15

    public var currentLeaveActorAppUserId: String? {
        if let authId = myLeaveSummary?.authority.appUserId.trimmingCharacters(in: .whitespacesAndNewlines),
           !authId.isEmpty {
            return authId
        }
        if let userId = currentUser?.id.trimmingCharacters(in: .whitespacesAndNewlines),
           !userId.isEmpty {
            return userId
        }
        return nil
    }

    public func resolveVisibleAttendanceTabs() -> [AttendanceAreaTab] {
        LeaveContract.resolveVisibleAttendanceTabs(
            authority: myLeaveSummary?.authority,
            errorCode: myLeaveErrorCode,
            explanationViewer: myExplanationsOverview?.viewer,
            explanationInboxViewer: explanationApprovalInbox?.viewer,
            explanationErrorCode: myExplanationsErrorCode,
            explanationInboxErrorCode: explanationInboxErrorCode
        )
    }

    public func selectAttendanceTab(_ tab: AttendanceAreaTab) {
        let visibleTabs = resolveVisibleAttendanceTabs()
        let safeTab = visibleTabs.contains(tab) ? tab : .checkIn
        activeAttendanceTab = safeTab
        leaveMutationError = nil
        explanationMutationError = nil

        switch safeTab {
        case .checkIn:
            if isAuthenticated {
                Task { await syncAttendanceTimeAnchor() }
            }
        case .explanation:
            if myExplanationsOverview == nil && !isLoadingMyExplanations {
                Task { await refreshMyAttendanceExplanations() }
            }
        case .leaveRequest:
            ensureInitialLeaveDraftDay()
            if myLeaveSummary == nil && !isLoadingMyLeave {
                Task { await refreshMyLeaveSummary(year: leaveYear) }
            }
        case .explanationApproval:
            Task {
                await refreshExplanationApprovalInbox(
                    statusFilter: explanationInboxStatusFilter,
                    page: explanationInboxPage
                )
            }
        case .leaveApproval:
            Task {
                await refreshLeaveApprovalInbox(
                    statusFilter: leaveInboxStatusFilter,
                    page: leaveInboxPage
                )
            }
        }
    }

    public func ensureInitialLeaveDraftDay() {
        let summary = myLeaveSummary
        let defaultType = (summary != nil && summary!.balance.availableUnits <= 0) ? "UNPAID" : "ANNUAL"
        if leaveDraftDays.isEmpty {
            let asOf = summary?.asOfDate ?? ""
            let defaultDate = LeaveContract.isValidIsoDate(asOf)
                ? asOf
                : LeaveContract.todayVietnamIsoDate()
            leaveDraftDays = [
                LeaveDraftDayInput(leaveDate: defaultDate, sessionCode: "FULL", leaveType: defaultType)
            ]
        } else if let summary,
                  summary.balance.availableUnits <= 0,
                  leaveDraftDays.count == 1,
                  leaveDraftDays[0].leaveType == "ANNUAL" {
            leaveDraftDays[0].leaveType = "UNPAID"
        }
    }

    public func addLeaveDraftDay() {
        if leaveDraftDays.count >= 120 {
            leaveMutationError = "Mỗi đơn chỉ được tối đa 120 dòng ngày/buổi nghỉ."
            return
        }
        leaveMutationError = nil
        let summary = myLeaveSummary
        let fallbackDate = summary?.asOfDate ?? LeaveContract.todayVietnamIsoDate()
        let defaultType = leaveDraftDays.last?.leaveType
            ?? ((summary != nil && summary!.balance.availableUnits <= 0) ? "UNPAID" : "ANNUAL")
        if let lastDate = leaveDraftDays.last?.leaveDate {
            let nextDate = LeaveContract.nextIsoDateAfter(lastDate, fallbackDate: fallbackDate)
            leaveDraftDays.append(LeaveDraftDayInput(leaveDate: nextDate, sessionCode: "FULL", leaveType: defaultType))
        } else {
            let startDate = LeaveContract.isValidIsoDate(fallbackDate) ? fallbackDate : LeaveContract.todayVietnamIsoDate()
            leaveDraftDays.append(LeaveDraftDayInput(leaveDate: startDate, sessionCode: "FULL", leaveType: defaultType))
        }
    }

    public func removeLeaveDraftDay(id: String) {
        leaveMutationError = nil
        leaveDraftDays.removeAll(where: { $0.id == id })
        ensureInitialLeaveDraftDay()
    }

    public func updateLeaveDraftDayDate(id: String, leaveDate: String) {
        leaveMutationError = nil
        guard let idx = leaveDraftDays.firstIndex(where: { $0.id == id }) else { return }
        leaveDraftDays[idx].leaveDate = leaveDate.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func updateLeaveDraftDaySession(id: String, sessionCode: String) {
        leaveMutationError = nil
        let normalized = sessionCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard LeaveContract.sessionCodes.contains(normalized),
              let idx = leaveDraftDays.firstIndex(where: { $0.id == id }) else {
            return
        }
        leaveDraftDays[idx].sessionCode = normalized
    }

    public func updateLeaveDraftDayType(id: String, leaveType: String) {
        leaveMutationError = nil
        let normalized = leaveType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard LeaveContract.leaveTypes.contains(normalized),
              let idx = leaveDraftDays.firstIndex(where: { $0.id == id }) else {
            return
        }
        leaveDraftDays[idx].leaveType = normalized
    }

    public func splitLeaveDraftDayToHalfDays(id: String) {
        if leaveDraftDays.count >= 120 {
            leaveMutationError = "Mỗi đơn chỉ được tối đa 120 dòng ngày/buổi nghỉ."
            return
        }
        leaveMutationError = nil
        guard let idx = leaveDraftDays.firstIndex(where: { $0.id == id }) else { return }
        let target = leaveDraftDays[idx]
        guard target.sessionCode.uppercased() == "FULL" else { return }
        let rawType = target.leaveType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let primaryType = LeaveContract.leaveTypes.contains(rawType) ? rawType : "ANNUAL"
        let secondaryType = primaryType == "ANNUAL" ? "UNPAID" : "ANNUAL"
        var amRow = target
        amRow.sessionCode = "AM"
        amRow.leaveType = primaryType
        let pmRow = LeaveDraftDayInput(
            leaveDate: target.leaveDate,
            sessionCode: "PM",
            leaveType: secondaryType
        )
        leaveDraftDays[idx] = amRow
        leaveDraftDays.insert(pmRow, at: idx + 1)
    }

    public func autoAllocateLeaveDraftDaysByBalance() {
        leaveMutationError = nil
        let availableUnits = max(0, myLeaveSummary?.balance.availableUnits ?? 0)
        leaveDraftDays = LeaveContract.autoAllocateDraftDaysByBalance(
            days: leaveDraftDays,
            availableUnits: availableUnits
        )
    }

    @discardableResult
    public func applyLeaveDraftDateRange(
        startDateIso: String,
        endDateIso: String,
        leaveType: String,
        skipSundays: Bool = false
    ) -> Bool {
        leaveMutationError = nil
        let res = LeaveContract.generateDraftDaysFromRange(
            startDateIso: startDateIso,
            endDateIso: endDateIso,
            leaveType: leaveType,
            sessionCode: "FULL",
            skipSundays: skipSundays
        )
        if let err = res.errorMessage {
            leaveMutationError = err
            return false
        }
        leaveDraftDays = res.days
        return true
    }

    public func updateLeaveDraftReason(_ reason: String) {
        leaveMutationError = nil
        leaveDraftReason = reason
    }

    public func clearLeaveMutationError() {
        leaveMutationError = nil
    }

    public func setLeaveYear(_ year: Int) {
        guard (2000...2100).contains(year) else { return }
        leaveYear = year
        Task { await refreshMyLeaveSummary(year: year) }
    }

    public func refreshMyLeaveSummary(year: Int? = nil, force: Bool = false) async {
        guard captureSessionToken() != nil else { return }
        let targetYear = year ?? leaveYear
        await runDeduplicatedSessionTask(key: "leave_me:\(targetYear)", force: force) { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            self.isLoadingMyLeave = true
            self.myLeaveError = nil
            self.myLeaveErrorCode = nil
            defer {
                if self.isSessionValid(token) {
                    self.isLoadingMyLeave = false
                }
            }
            let result = await self.leaveService.fetchMyLeaveSummary(leaveYear: targetYear)
            guard !Task.isCancelled, self.isSessionValid(token) else { return }

            switch result {
            case .success(let summary, _):
                self.myLeaveSummary = summary
                self.leaveYear = summary.leaveYear
                self.myLeaveError = nil
                self.myLeaveErrorCode = nil
                if let accName = summary.account?.displayName, !accName.isEmpty {
                    self.applyResolvedCurrentUserFullNameIfNeeded(accName)
                }
                if let recId = summary.account?.recruiterId?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !recId.isEmpty,
                   let matchedRec = self.directEntryOptions.catalogRecruiters.first(where: {
                       $0.recruiterId.caseInsensitiveCompare(recId) == .orderedSame
                   }) {
                    self.applyResolvedCurrentUserFullNameIfNeeded(matchedRec.displayName)
                }
                self.ensureInitialLeaveDraftDay()

                let visibleTabs = self.resolveVisibleAttendanceTabs()
                if !visibleTabs.contains(self.activeAttendanceTab) {
                    self.activeAttendanceTab = .checkIn
                }
                if summary.authority.canApproveRequests &&
                    !summary.authority.isSharedNonEmployee &&
                    (self.activeAttendanceTab == .leaveApproval || self.leaveApprovalInbox != nil) {
                    await self.refreshLeaveApprovalInbox(
                        statusFilter: self.leaveInboxStatusFilter,
                        page: self.leaveInboxPage
                    )
                }

            case .failure(let message, _, let errorCode, _):
                guard !result.isCancelledRequest else { return }
                self.myLeaveError = message
                self.myLeaveErrorCode = errorCode
                if errorCode?.uppercased() == "LEAVE_SHARED_ACCOUNT_FORBIDDEN" {
                    self.myLeaveSummary = nil
                    self.activeAttendanceTab = .checkIn
                }
            }
        }
    }

    public func submitLeaveRequest(onSuccess: (() -> Void)? = nil) async {
        guard !isMutatingLeave else { return }
        let daysSnapshot = leaveDraftDays
        let reasonSnapshot = leaveDraftReason
        let summary = myLeaveSummary

        if let validationError = LeaveContract.validateCreateDraftInput(
            days: daysSnapshot,
            reason: reasonSnapshot,
            leaveYear: summary?.leaveYear,
            availableUnits: summary?.balance.availableUnits
        ) {
            leaveMutationError = validationError
            showBanner(validationError, isError: true)
            return
        }

        isMutatingLeave = true
        leaveMutationError = nil
        let result = await leaveService.createLeaveRequest(
            days: daysSnapshot,
            reason: reasonSnapshot
        )
        isMutatingLeave = false

        switch result {
        case .success:
            leaveDraftDays = []
            ensureInitialLeaveDraftDay()
            leaveDraftReason = ""
            showBanner("Đã gửi đơn xin nghỉ phép thành công.")
            await refreshMyLeaveSummary(year: leaveYear)
            onSuccess?()

        case .failure(let message, let httpStatus, let errorCode, _):
            leaveMutationError = message
            showBanner(message, isError: true)
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 ||
                codeUpper == "LEAVE_ROW_VERSION_CONFLICT" ||
                codeUpper == "LEAVE_INVALID_STATE_TRANSITION" {
                await refreshMyLeaveSummary(year: leaveYear)
            }
        }
    }

    public func withdrawLeaveRequest(
        request: LeaveRequestProjection,
        reason: String?,
        onSuccess: (() -> Void)? = nil
    ) async {
        guard !isMutatingLeave else { return }
        let actorId = currentLeaveActorAppUserId
        guard LeaveContract.canWithdrawOwnLeaveRequest(actorAppUserId: actorId, request: request) else {
            let msg = "Đơn này không ở trạng thái Chờ duyệt hoặc không thuộc quyền tự rút của bạn."
            leaveMutationError = msg
            showBanner(msg, isError: true)
            return
        }

        isMutatingLeave = true
        leaveMutationError = nil
        let result = await leaveService.withdrawLeaveRequest(
            requestId: request.requestId,
            expectedRowVersion: request.rowVersion,
            reason: reason
        )
        isMutatingLeave = false

        switch result {
        case .success:
            showBanner("Đã rút đơn xin nghỉ phép.")
            await refreshMyLeaveSummary(year: leaveYear)
            onSuccess?()

        case .failure(let message, let httpStatus, let errorCode, _):
            leaveMutationError = message
            showBanner(message, isError: true)
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 ||
                codeUpper == "LEAVE_ROW_VERSION_CONFLICT" ||
                codeUpper == "LEAVE_INVALID_STATE_TRANSITION" {
                await refreshMyLeaveSummary(year: leaveYear)
            }
        }
    }

    public func setLeaveInboxFilter(_ statusFilter: String) {
        let clean = statusFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard LeaveContract.requestStatusFilters.contains(clean) else { return }
        leaveInboxStatusFilter = clean
        leaveInboxPage = 1
        Task {
            await refreshLeaveApprovalInbox(statusFilter: clean, page: 1)
        }
    }

    public func setLeaveInboxSearch(_ query: String) {
        let clean = String(query.replacingOccurrences(of: "\n", with: " ").prefix(120))
        leaveInboxSearch = clean
        leaveInboxPage = 1
        leaveInboxSearchTask?.cancel()
        leaveInboxSearchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            await self?.refreshLeaveApprovalInbox(statusFilter: self?.leaveInboxStatusFilter, page: 1)
        }
    }

    public func setLeaveInboxLeaveTypeFilter(_ leaveType: String) {
        let upper = leaveType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let resolved = (upper.isEmpty || upper == "ALL" || !LeaveContract.leaveTypes.contains(upper)) ? "ALL" : upper
        guard leaveInboxLeaveTypeFilter != resolved else { return }
        leaveInboxLeaveTypeFilter = resolved
        leaveInboxPage = 1
        Task {
            await refreshLeaveApprovalInbox(statusFilter: leaveInboxStatusFilter, page: 1)
        }
    }

    public func setLeaveInboxUnitKindFilter(_ unitKind: String) {
        let upper = unitKind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let resolved = (upper.isEmpty || upper == "ALL" || !LeaveContract.unitKinds.contains(upper)) ? "ALL" : upper
        guard leaveInboxUnitKindFilter != resolved else { return }
        leaveInboxUnitKindFilter = resolved
        leaveInboxPage = 1
        Task {
            await refreshLeaveApprovalInbox(statusFilter: leaveInboxStatusFilter, page: 1)
        }
    }

    public func setLeaveInboxDateRange(fromDate: String, toDate: String) {
        let cleanFrom = fromDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTo = toDate.trimmingCharacters(in: .whitespacesAndNewlines)
        leaveInboxFromDate = LeaveContract.isValidIsoDate(cleanFrom) ? cleanFrom : ""
        leaveInboxToDate = LeaveContract.isValidIsoDate(cleanTo) ? cleanTo : ""
        leaveInboxPage = 1
        Task {
            await refreshLeaveApprovalInbox(statusFilter: leaveInboxStatusFilter, page: 1)
        }
    }

    public func resetLeaveInboxFilters() {
        leaveInboxSearchTask?.cancel()
        leaveInboxSearch = ""
        leaveInboxLeaveTypeFilter = "ALL"
        leaveInboxUnitKindFilter = "ALL"
        leaveInboxFromDate = ""
        leaveInboxToDate = ""
        leaveInboxPage = 1
        Task {
            await refreshLeaveApprovalInbox(statusFilter: leaveInboxStatusFilter, page: 1)
        }
    }

    public func setLeaveInboxPage(_ page: Int) {
        let safePage = max(page, 1)
        leaveInboxPage = safePage
        Task {
            await refreshLeaveApprovalInbox(statusFilter: leaveInboxStatusFilter, page: safePage)
        }
    }

    public func refreshLeaveApprovalInbox(
        statusFilter: String? = nil,
        page: Int? = nil
    ) async {
        if let authority = myLeaveSummary?.authority,
           (!authority.canApproveRequests || authority.isSharedNonEmployee) {
            leaveApprovalInbox = nil
            return
        }

        let effectiveFilter = statusFilter ?? leaveInboxStatusFilter
        let safePage = max(page ?? leaveInboxPage, 1)
        let limit = Self.leaveInboxPageSize
        let offset = (safePage - 1) * limit
        let searchParam = leaveInboxSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : leaveInboxSearch
        let typeParam = leaveInboxLeaveTypeFilter == "ALL" ? nil : leaveInboxLeaveTypeFilter
        let unitParam = leaveInboxUnitKindFilter == "ALL" ? nil : leaveInboxUnitKindFilter
        let fromParam = leaveInboxFromDate.isEmpty ? nil : leaveInboxFromDate
        let toParam = leaveInboxToDate.isEmpty ? nil : leaveInboxToDate
        if let f = fromParam, let t = toParam, f > t {
            leaveInboxError = "Ngày bắt đầu không được lớn hơn ngày kết thúc."
            return
        }
        let dedupeKey = "leave_inbox:\(effectiveFilter):\(safePage):\(searchParam ?? ""):\(typeParam ?? ""):\(unitParam ?? ""):\(fromParam ?? ""):\(toParam ?? "")"

        if captureSessionToken() != nil {
            await runDeduplicatedSessionTask(key: dedupeKey, force: true) { [weak self] token in
                guard let self, self.isSessionValid(token) else { return }
                self.isLoadingLeaveInbox = true
                self.leaveInboxError = nil
                defer {
                    if self.isSessionValid(token) {
                        self.isLoadingLeaveInbox = false
                    }
                }
                let result = await self.leaveService.fetchApprovalInbox(
                    statusFilter: effectiveFilter,
                    limit: limit,
                    offset: offset,
                    search: searchParam,
                    leaveType: typeParam,
                    unitKind: unitParam,
                    fromDate: fromParam,
                    toDate: toParam
                )
                guard !Task.isCancelled, self.isSessionValid(token) else { return }

                switch result {
                case .success(let inbox, _):
                    self.leaveApprovalInbox = inbox
                    self.leaveInboxError = nil

                case .failure(let message, let httpStatus, let errorCode, _):
                    guard !result.isCancelledRequest else { return }
                    self.leaveInboxError = message
                    let codeUpper = (errorCode ?? "").uppercased()
                    if httpStatus == 403 || codeUpper == "LEAVE_APPROVAL_FORBIDDEN" {
                        self.leaveApprovalInbox = nil
                        if self.activeAttendanceTab == .leaveApproval {
                            self.activeAttendanceTab = .checkIn
                        }
                    }
                }
            }
        } else {
            isLoadingLeaveInbox = true
            leaveInboxError = nil
            defer {
                isLoadingLeaveInbox = false
            }
            let result = await leaveService.fetchApprovalInbox(
                statusFilter: effectiveFilter,
                limit: limit,
                offset: offset,
                search: searchParam,
                leaveType: typeParam,
                unitKind: unitParam,
                fromDate: fromParam,
                toDate: toParam
            )
            guard !Task.isCancelled else { return }

            switch result {
            case .success(let inbox, _):
                leaveApprovalInbox = inbox
                leaveInboxError = nil

            case .failure(let message, let httpStatus, let errorCode, _):
                guard !result.isCancelledRequest else { return }
                leaveInboxError = message
                let codeUpper = (errorCode ?? "").uppercased()
                if httpStatus == 403 || codeUpper == "LEAVE_APPROVAL_FORBIDDEN" {
                    leaveApprovalInbox = nil
                    if activeAttendanceTab == .leaveApproval {
                        activeAttendanceTab = .checkIn
                    }
                }
            }
        }
    }

    public func loadMoreLeaveApprovalInbox() async {
        guard let currentInbox = leaveApprovalInbox,
              !isLoadingLeaveInbox,
              !isLoadingMoreLeaveInbox,
              currentInbox.items.count < currentInbox.total else {
            return
        }
        let nextOffset = currentInbox.items.count
        let limit = Self.leaveInboxPageSize
        let effectiveFilter = leaveInboxStatusFilter
        let searchParam = leaveInboxSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : leaveInboxSearch
        let typeParam = leaveInboxLeaveTypeFilter == "ALL" ? nil : leaveInboxLeaveTypeFilter
        let unitParam = leaveInboxUnitKindFilter == "ALL" ? nil : leaveInboxUnitKindFilter
        let fromParam = leaveInboxFromDate.isEmpty ? nil : leaveInboxFromDate
        let toParam = leaveInboxToDate.isEmpty ? nil : leaveInboxToDate

        isLoadingMoreLeaveInbox = true
        let result = await leaveService.fetchApprovalInbox(
            statusFilter: effectiveFilter,
            limit: limit,
            offset: nextOffset,
            search: searchParam,
            leaveType: typeParam,
            unitKind: unitParam,
            fromDate: fromParam,
            toDate: toParam
        )
        isLoadingMoreLeaveInbox = false

        if case .success(let pageData, _) = result {
            let existingIds = Set(currentInbox.items.map { $0.requestId })
            let appended = pageData.items.filter { !existingIds.contains($0.requestId) }
            let combined = currentInbox.items + appended
            leaveApprovalInbox = LeaveApprovalInboxProjection(
                asOfDate: pageData.asOfDate,
                statusFilter: pageData.statusFilter,
                search: pageData.search,
                leaveType: pageData.leaveType,
                unitKind: pageData.unitKind,
                fromDate: pageData.fromDate,
                toDate: pageData.toDate,
                total: max(pageData.total, combined.count),
                limit: limit,
                offset: 0,
                items: combined
            )
            leaveInboxPage = max(1, (combined.count + limit - 1) / limit)
        }
    }

    // MARK: - Employee Leave History Sheet (PR #154 / #403)

    public func openLeaveEmployeeHistory(appUserId: String, displayName: String) {
        let cleanId = appUserId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanId.isEmpty else { return }
        leaveEmployeeHistoryTargetUserId = cleanId
        leaveEmployeeHistoryTargetName = displayName
        leaveEmployeeHistoryYear = LeaveContract.currentVietnamLeaveYear()
        leaveEmployeeHistoryYearMonth = ""
        leaveEmployeeHistoryStatusFilter = "ALL"
        leaveEmployeeHistoryPage = 1
        leaveEmployeeHistoryData = nil
        leaveEmployeeHistoryError = nil
        leaveEmployeeHistoryOpen = true
        Task {
            await loadLeaveEmployeeHistory(page: 1)
        }
    }

    public func closeLeaveEmployeeHistory() {
        leaveEmployeeHistoryOpen = false
        leaveEmployeeHistoryTargetUserId = nil
        leaveEmployeeHistoryLoading = false
        leaveEmployeeHistoryError = nil
    }

    public func setLeaveEmployeeHistoryYear(_ year: Int) {
        guard year >= 2020 && year <= 2100 else { return }
        leaveEmployeeHistoryYear = year
        leaveEmployeeHistoryYearMonth = ""
        leaveEmployeeHistoryPage = 1
        Task {
            await loadLeaveEmployeeHistory(page: 1)
        }
    }

    public func setLeaveEmployeeHistoryMonth(_ yearMonth: String) {
        let clean = yearMonth.trimmingCharacters(in: .whitespacesAndNewlines)
        leaveEmployeeHistoryYearMonth = (clean.isEmpty || clean.uppercased() == "ALL") ? "" : clean
        if leaveEmployeeHistoryYearMonth.count == 7, let y = Int(leaveEmployeeHistoryYearMonth.prefix(4)) {
            leaveEmployeeHistoryYear = y
        }
        leaveEmployeeHistoryPage = 1
        Task {
            await loadLeaveEmployeeHistory(page: 1)
        }
    }

    public func setLeaveEmployeeHistoryStatus(_ statusFilter: String) {
        let clean = statusFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard LeaveContract.requestStatusFilters.contains(clean) else { return }
        leaveEmployeeHistoryStatusFilter = clean
        leaveEmployeeHistoryPage = 1
        Task {
            await loadLeaveEmployeeHistory(page: 1)
        }
    }

    public func loadLeaveEmployeeHistory(page: Int = 1) async {
        guard let targetUserId = leaveEmployeeHistoryTargetUserId, !targetUserId.isEmpty else { return }
        let safePage = max(1, page)
        let pageSize = 10
        let offset = (safePage - 1) * pageSize
        leaveEmployeeHistorySeq &+= 1
        let seq = leaveEmployeeHistorySeq
        leaveEmployeeHistoryPage = safePage
        leaveEmployeeHistoryLoading = true
        leaveEmployeeHistoryError = nil

        let result = await leaveService.fetchEmployeeLeaveHistory(
            appUserId: targetUserId,
            year: leaveEmployeeHistoryYearMonth.isEmpty ? leaveEmployeeHistoryYear : nil,
            yearMonth: leaveEmployeeHistoryYearMonth.isEmpty ? nil : leaveEmployeeHistoryYearMonth,
            statusFilter: leaveEmployeeHistoryStatusFilter,
            limit: pageSize,
            offset: offset
        )
        guard seq == leaveEmployeeHistorySeq else { return }
        leaveEmployeeHistoryLoading = false

        switch result {
        case .success(let data, _):
            leaveEmployeeHistoryData = data
            leaveEmployeeHistoryError = nil
        case .failure(let message, _, _, _):
            guard !result.isCancelledRequest else { return }
            leaveEmployeeHistoryError = message
        }
    }

    public func decideLeaveRequest(
        request: LeaveRequestProjection,
        decision: String,
        reason: String?,
        onSuccess: (() -> Void)? = nil
    ) async {
        guard !isMutatingLeave else { return }
        let actorId = currentLeaveActorAppUserId
        let validation = LeaveContract.validateApproverDecisionInput(
            actorAppUserId: actorId,
            request: request,
            decision: decision,
            reason: reason ?? ""
        )
        guard validation.isValid else {
            let msg = validation.errorMessage ?? "Quyết định xử lý đơn không hợp lệ."
            leaveMutationError = msg
            showBanner(msg, isError: true)
            return
        }

        let cleanDecision = decision.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        isMutatingLeave = true
        leaveMutationError = nil
        let result = await leaveService.decideLeaveRequest(
            requestId: request.requestId,
            decision: cleanDecision,
            expectedRowVersion: request.rowVersion,
            reason: reason
        )
        isMutatingLeave = false

        switch result {
        case .success:
            let successMsg: String
            switch cleanDecision {
            case "APPROVE":
                successMsg = "Đã duyệt đơn nghỉ phép."
            case "REJECT":
                successMsg = "Đã từ chối đơn nghỉ phép."
            case "CANCEL_APPROVED":
                successMsg = "Đã hủy đơn nghỉ phép đã duyệt và hoàn phép."
            default:
                successMsg = "Đã cập nhật quyết định duyệt nghỉ phép."
            }
            showBanner(successMsg)
            await refreshLeaveApprovalInbox(
                statusFilter: leaveInboxStatusFilter,
                page: leaveInboxPage
            )
            await refreshMyLeaveSummary(year: leaveYear)
            onSuccess?()

        case .failure(let message, let httpStatus, let errorCode, _):
            leaveMutationError = message
            showBanner(message, isError: true)
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 ||
                codeUpper == "LEAVE_ROW_VERSION_CONFLICT" ||
                codeUpper == "LEAVE_INVALID_STATE_TRANSITION" {
                await refreshLeaveApprovalInbox(
                    statusFilter: leaveInboxStatusFilter,
                    page: leaveInboxPage
                )
                await refreshMyLeaveSummary(year: leaveYear)
            }
        }
    }

    // MARK: - Attendance Explanation ("Giải trình chấm công") & Approval ("Xét duyệt giải trình") Actions

    public var currentExplanationActorAppUserId: String? {
        if let inboxViewerId = explanationApprovalInbox?.viewer.appUserId.trimmingCharacters(in: .whitespacesAndNewlines),
           !inboxViewerId.isEmpty {
            return inboxViewerId
        }
        if let viewerId = myExplanationsOverview?.viewer.appUserId.trimmingCharacters(in: .whitespacesAndNewlines),
           !viewerId.isEmpty {
            return viewerId
        }
        if let authId = myLeaveSummary?.authority.appUserId.trimmingCharacters(in: .whitespacesAndNewlines),
           !authId.isEmpty {
            return authId
        }
        if let userId = currentUser?.id.trimmingCharacters(in: .whitespacesAndNewlines),
           !userId.isEmpty {
            return userId
        }
        return nil
    }

    public func clearExplanationMutationError() {
        explanationMutationError = nil
    }

    public func setExplanationSelectedDate(_ businessDate: String) {
        let cleanDate = businessDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AttendanceExplanationContract.isValidIsoDate(cleanDate) else {
            explanationMutationError = "Ngày tra cứu phải đúng định dạng YYYY-MM-DD."
            return
        }
        let todayLocal: String = {
            if let tl = myExplanationsOverview?.todayLocal, AttendanceExplanationContract.isValidIsoDate(tl) {
                return tl
            }
            return AttendanceExplanationContract.todayVietnamIsoDate()
        }()
        if cleanDate > todayLocal {
            explanationMutationError = "Chưa thể tra cứu hoặc gửi giải trình cho ngày trong tương lai."
            return
        }
        explanationMutationError = nil
        explanationSelectedDate = cleanDate
        Task {
            await refreshMyAttendanceExplanations(businessDate: cleanDate)
        }
    }

    public func shiftExplanationSelectedDate(days: Int) {
        let current = explanationSelectedDate
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "yyyy-MM-dd"
        guard let parsed = df.date(from: current) else { return }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let nextDate = cal.date(byAdding: .day, value: days, to: parsed) else { return }
        let nextStr = df.string(from: nextDate)
        let todayLocal = myExplanationsOverview?.todayLocal ?? AttendanceExplanationContract.todayVietnamIsoDate()
        if nextStr <= todayLocal {
            setExplanationSelectedDate(nextStr)
        }
    }

    public func refreshMyAttendanceExplanations(businessDate: String? = nil, force: Bool = false) async {
        guard captureSessionToken() != nil else { return }
        let targetDate: String? = {
            let candidate = businessDate ?? explanationSelectedDate
            let clean = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            return AttendanceExplanationContract.isValidIsoDate(clean) ? clean : nil
        }()
        await runDeduplicatedSessionTask(key: "explanations_me:\(targetDate ?? "")", force: force) { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            self.isLoadingMyExplanations = true
            self.myExplanationsError = nil
            self.myExplanationsErrorCode = nil
            defer {
                if self.isSessionValid(token) {
                    self.isLoadingMyExplanations = false
                }
            }
            let result = await self.attendanceExplanationService.fetchMyExplanationsOverview(
                businessDate: targetDate,
                limit: Self.leaveInboxPageSize,
                offset: 0
            )
            guard !Task.isCancelled, self.isSessionValid(token) else { return }

            switch result {
            case .success(let overview, _):
                self.myExplanationsOverview = overview
                self.explanationSelectedDate = overview.selectedDate
                self.myExplanationsError = nil
                self.myExplanationsErrorCode = nil

                let visibleTabs = self.resolveVisibleAttendanceTabs()
                if !visibleTabs.contains(self.activeAttendanceTab) {
                    self.activeAttendanceTab = .checkIn
                }
                if overview.viewer.canApproveExplanations &&
                    !overview.viewer.isSharedNonEmployee &&
                    (self.activeAttendanceTab == .explanationApproval || self.explanationApprovalInbox != nil) {
                    await self.refreshExplanationApprovalInbox(
                        statusFilter: self.explanationInboxStatusFilter,
                        page: self.explanationInboxPage
                    )
                }

            case .failure(let message, _, let errorCode, _):
                guard !result.isCancelledRequest else { return }
                self.myExplanationsError = message
                self.myExplanationsErrorCode = errorCode
                let codeUpper = (errorCode ?? "").uppercased()
                if codeUpper == "ATTENDANCE_EXPLANATION_ACCESS_DENIED" ||
                    codeUpper == "LEAVE_SHARED_ACCOUNT_FORBIDDEN" {
                    self.myExplanationsOverview = nil
                    let visibleTabs = self.resolveVisibleAttendanceTabs()
                    if !visibleTabs.contains(self.activeAttendanceTab) {
                        self.activeAttendanceTab = .checkIn
                    }
                }
            }
        }
    }

    public func loadMoreMyExplanations() async {
        guard let currentOverview = myExplanationsOverview,
              !isLoadingMyExplanations,
              !isLoadingMoreMyExplanations,
              currentOverview.items.count < currentOverview.pagination.totalRows else {
            return
        }
        let nextOffset = currentOverview.items.count
        let limit = Self.leaveInboxPageSize
        let targetDate = explanationSelectedDate

        isLoadingMoreMyExplanations = true
        let result = await attendanceExplanationService.fetchMyExplanationsOverview(
            businessDate: targetDate,
            limit: limit,
            offset: nextOffset
        )
        isLoadingMoreMyExplanations = false

        if case .success(let pageData, _) = result {
            let existingIds = Set(currentOverview.items.map { $0.explanationId })
            let appended = pageData.items.filter { !existingIds.contains($0.explanationId) }
            let combined = currentOverview.items + appended
            myExplanationsOverview = AttendanceMyExplanationsOverviewProjection(
                viewer: pageData.viewer,
                routing: pageData.routing,
                todayLocal: pageData.todayLocal,
                selectedDate: pageData.selectedDate,
                dayEvaluation: pageData.dayEvaluation,
                pagination: AttendanceExplanationPaginationProjection(
                    limit: limit,
                    offset: 0,
                    totalRows: max(pageData.pagination.totalRows, combined.count)
                ),
                items: combined
            )
        }
    }

    public func submitAttendanceExplanation(
        businessDate: String? = nil,
        slotCode: String,
        reason: String,
        onSuccess: (() -> Void)? = nil
    ) async {
        guard !isMutatingExplanation else { return }
        let cleanDate = (businessDate ?? explanationSelectedDate).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSlot = slotCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let todayLocal = myExplanationsOverview?.todayLocal
        if let validationError = AttendanceExplanationContract.validateSubmitInput(
            businessDate: cleanDate,
            slotCode: cleanSlot,
            reason: reason,
            todayLocal: todayLocal
        ) {
            explanationMutationError = validationError
            showBanner(validationError, isError: true)
            return
        }

        isMutatingExplanation = true
        explanationMutationError = nil
        let result = await attendanceExplanationService.submitExplanation(
            businessDate: cleanDate,
            slotCode: cleanSlot,
            reason: reason
        )
        isMutatingExplanation = false

        switch result {
        case .success:
            showBanner("Đã gửi giải trình chấm công thành công.")
            await refreshMyAttendanceExplanations(businessDate: cleanDate)
            onSuccess?()

        case .failure(let message, let httpStatus, let errorCode, _):
            explanationMutationError = message
            showBanner(message, isError: true)
            if AttendanceExplanationContract.isConflictError(httpStatus: httpStatus, errorCode: errorCode) {
                await refreshMyAttendanceExplanations(businessDate: cleanDate)
            }
        }
    }

    public func setExplanationInboxFilter(_ statusFilter: String) {
        let clean = statusFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard AttendanceExplanationContract.approvalStatusFilters.contains(clean) else { return }
        explanationInboxStatusFilter = clean
        explanationInboxPage = 1
        Task {
            await refreshExplanationApprovalInbox(statusFilter: clean, page: 1)
        }
    }

    public func setExplanationInboxPage(_ page: Int) {
        let safePage = max(1, page)
        explanationInboxPage = safePage
        Task {
            await refreshExplanationApprovalInbox(statusFilter: explanationInboxStatusFilter, page: safePage)
        }
    }

    public func refreshExplanationApprovalInbox(
        statusFilter: String? = nil,
        page: Int? = nil
    ) async {
        let overviewViewer = myExplanationsOverview?.viewer
        let authority = myLeaveSummary?.authority
        let explicitlyDenied: Bool = {
            if let ov = overviewViewer {
                return !ov.canApproveExplanations || ov.isSharedNonEmployee
            }
            if let auth = authority {
                return !auth.canApproveRequests || auth.isSharedNonEmployee
            }
            return false
        }()
        if explicitlyDenied {
            explanationApprovalInbox = nil
            return
        }

        let effectiveFilter = statusFilter ?? explanationInboxStatusFilter
        let safePage = max(1, page ?? explanationInboxPage)
        let limit = Self.leaveInboxPageSize
        let offset = (safePage - 1) * limit
        let dedupeKey = "explanation_inbox:\(effectiveFilter):\(safePage)"

        if captureSessionToken() != nil {
            await runDeduplicatedSessionTask(key: dedupeKey, force: true) { [weak self] token in
                guard let self, self.isSessionValid(token) else { return }
                self.isLoadingExplanationInbox = true
                self.explanationInboxError = nil
                self.explanationInboxErrorCode = nil
                defer {
                    if self.isSessionValid(token) {
                        self.isLoadingExplanationInbox = false
                    }
                }
                let result = await self.attendanceExplanationService.fetchApprovalInbox(
                    statusFilter: effectiveFilter,
                    limit: limit,
                    offset: offset
                )
                guard !Task.isCancelled, self.isSessionValid(token) else { return }

                switch result {
                case .success(let inbox, _):
                    self.explanationApprovalInbox = inbox
                    self.explanationInboxError = nil
                    self.explanationInboxErrorCode = nil
                    if !inbox.viewer.canApproveExplanations && self.activeAttendanceTab == .explanationApproval {
                        self.activeAttendanceTab = .checkIn
                    }

                case .failure(let message, let httpStatus, let errorCode, _):
                    guard !result.isCancelledRequest else { return }
                    self.explanationInboxError = message
                    self.explanationInboxErrorCode = errorCode
                    let codeUpper = (errorCode ?? "").uppercased()
                    if httpStatus == 403 || codeUpper == "ATTENDANCE_EXPLANATION_APPROVAL_ACCESS_DENIED" {
                        self.explanationApprovalInbox = nil
                        if self.activeAttendanceTab == .explanationApproval {
                            self.activeAttendanceTab = .checkIn
                        }
                    }
                }
            }
        } else {
            isLoadingExplanationInbox = true
            explanationInboxError = nil
            explanationInboxErrorCode = nil
            defer {
                isLoadingExplanationInbox = false
            }
            let result = await attendanceExplanationService.fetchApprovalInbox(
                statusFilter: effectiveFilter,
                limit: limit,
                offset: offset
            )
            guard !Task.isCancelled else { return }

            switch result {
            case .success(let inbox, _):
                explanationApprovalInbox = inbox
                explanationInboxError = nil
                explanationInboxErrorCode = nil
                if !inbox.viewer.canApproveExplanations && activeAttendanceTab == .explanationApproval {
                    activeAttendanceTab = .checkIn
                }

            case .failure(let message, let httpStatus, let errorCode, _):
                guard !result.isCancelledRequest else { return }
                explanationInboxError = message
                explanationInboxErrorCode = errorCode
                let codeUpper = (errorCode ?? "").uppercased()
                if httpStatus == 403 || codeUpper == "ATTENDANCE_EXPLANATION_APPROVAL_ACCESS_DENIED" {
                    explanationApprovalInbox = nil
                    if activeAttendanceTab == .explanationApproval {
                        activeAttendanceTab = .checkIn
                    }
                }
            }
        }
    }

    public func loadMoreExplanationApprovalInbox() async {
        guard let currentInbox = explanationApprovalInbox,
              !isLoadingExplanationInbox,
              !isLoadingMoreExplanationInbox,
              currentInbox.items.count < currentInbox.pagination.totalRows else {
            return
        }
        let nextOffset = currentInbox.items.count
        let limit = Self.leaveInboxPageSize
        let effectiveFilter = explanationInboxStatusFilter

        isLoadingMoreExplanationInbox = true
        let result = await attendanceExplanationService.fetchApprovalInbox(
            statusFilter: effectiveFilter,
            limit: limit,
            offset: nextOffset
        )
        isLoadingMoreExplanationInbox = false

        if case .success(let pageData, _) = result {
            let existingIds = Set(currentInbox.items.map { $0.explanationId })
            let appended = pageData.items.filter { !existingIds.contains($0.explanationId) }
            let combined = currentInbox.items + appended
            explanationApprovalInbox = AttendanceExplanationApprovalInboxProjection(
                viewer: pageData.viewer,
                pagination: AttendanceExplanationApprovalInboxPaginationProjection(
                    limit: limit,
                    offset: 0,
                    totalRows: max(pageData.pagination.totalRows, combined.count),
                    pendingCount: pageData.pagination.pendingCount
                ),
                items: combined
            )
            explanationInboxPage = max(1, (combined.count + limit - 1) / limit)
        }
    }

    public func decideAttendanceExplanation(
        item: AttendanceExplanationItemProjection,
        decision: String,
        decisionNote: String?,
        onSuccess: (() -> Void)? = nil
    ) async {
        guard !isMutatingExplanation else { return }
        let actorId = currentUser?.id
            ?? explanationApprovalInbox?.viewer.appUserId
            ?? myExplanationsOverview?.viewer.appUserId
            ?? myLeaveSummary?.authority.appUserId
        if let validationError = AttendanceExplanationContract.validateDecisionInput(
            actorAppUserId: actorId,
            item: item,
            decision: decision,
            decisionNote: decisionNote
        ) {
            explanationMutationError = validationError
            showBanner(validationError, isError: true)
            return
        }

        let cleanDecision = decision.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        isMutatingExplanation = true
        explanationMutationError = nil
        let result = await attendanceExplanationService.decideExplanation(
            explanationId: item.explanationId,
            decision: cleanDecision,
            expectedRowVersion: item.rowVersion,
            decisionNote: decisionNote
        )
        isMutatingExplanation = false

        switch result {
        case .success:
            let msg = cleanDecision == "APPROVE"
                ? "Đã duyệt giải trình chấm công."
                : "Đã từ chối giải trình chấm công."
            showBanner(msg)
            await refreshExplanationApprovalInbox(
                statusFilter: explanationInboxStatusFilter,
                page: explanationInboxPage
            )
            await refreshMyAttendanceExplanations()
            onSuccess?()

        case .failure(let message, let httpStatus, let errorCode, _):
            explanationMutationError = message
            showBanner(message, isError: true)
            if AttendanceExplanationContract.isConflictError(httpStatus: httpStatus, errorCode: errorCode) {
                await refreshExplanationApprovalInbox(
                    statusFilter: explanationInboxStatusFilter,
                    page: explanationInboxPage
                )
                await refreshMyAttendanceExplanations()
            }
        }
    }

    // MARK: - Work Reports Actions (Including `is_overdue` & `WORK_REPORT_DEADLINE_PASSED` Contract)

    public var visibleWorkReportsSubTabs: [WorkReportsSubTab] {
        WorkReportsSubTab.visibleTabs(for: currentUser)
    }

    public func normalizeSelectedWorkReportsSubTab() {
        let visible = visibleWorkReportsSubTabs
        if !visible.contains(selectedWorkReportsSubTab) {
            selectedWorkReportsSubTab = visible.first ?? .actionable
        }
    }

    public func loadWorkReportsData(force: Bool = false) async {
        guard captureSessionToken() != nil else { return }
        normalizeSelectedWorkReportsSubTab()
        await runDeduplicatedSessionTask(key: "work_reports", force: force) { [weak self] token in
            guard let self, self.isSessionValid(token) else { return }
            self.isLoadingWorkReports = true
            defer {
                if self.isSessionValid(token) {
                    self.isLoadingWorkReports = false
                }
            }

            self.normalizeSelectedWorkReportsSubTab()
            await self.loadWorkReportObligations()
            guard !Task.isCancelled, self.isSessionValid(token) else { return }

            let canReview = self.currentUser?.canViewWorkReportReviewQueue == true
            let canAnalytics = self.currentUser?.canViewWorkReportAnalytics == true

            if !canReview {
                self.workReportReviews = []
                self.workReportReviewsPage = 1
                self.workReportReviewsNextCursor = nil
                self.workReportReviewsHasMore = false
            }
            if !canAnalytics {
                self.workReportAnalyticsOptions = WorkReportAnalyticsOptions()
                self.workReportTemplates = []
                self.workReportAnalytics = WorkReportsAnalyticsSnapshot()
                self.selectedWorkReportAnalyticsTemplateId = ""
                self.isLoadingWorkReportAnalytics = false
            }

            async let reviewsTask: MiniBiApiResult<[WorkReportReviewItem]>? = canReview
                ? self.workReportsService.fetchPendingReviews(cursor: nil, pageSize: Self.leaveInboxPageSize)
                : nil
            async let optionsTask: MiniBiApiResult<WorkReportAnalyticsOptions>? = canAnalytics
                ? self.workReportsService.fetchAnalyticsOptions()
                : nil

            let revRes = await reviewsTask
            let optsRes = await optionsTask
            guard !Task.isCancelled, self.isSessionValid(token) else { return }

            if let revRes, case .success(let revs, _) = revRes {
                self.workReportReviews = revs
                self.workReportReviewsPage = 1
                self.workReportReviewsNextCursor = self.workReportsService.lastPendingReviewsNextCursor
                self.workReportReviewsHasMore = self.workReportsService.lastPendingReviewsHasMore
                    && !(self.workReportReviewsNextCursor ?? "").isEmpty
            }

            if let optsRes, case .success(let opts, _) = optsRes {
                self.workReportAnalyticsOptions = opts
                self.workReportTemplates = opts.templates
                if opts.templates.isEmpty {
                    self.selectedWorkReportAnalyticsTemplateId = ""
                    self.workReportAnalytics = WorkReportsAnalyticsSnapshot()
                } else {
                    let currentSelected = self.selectedWorkReportAnalyticsTemplateId.trimmingCharacters(in: .whitespacesAndNewlines)
                    let targetTemplateId: String
                    if !currentSelected.isEmpty,
                       opts.templates.contains(where: { $0.templateId == currentSelected }) {
                        targetTemplateId = currentSelected
                    } else {
                        targetTemplateId = opts.templates.first?.templateId ?? ""
                    }
                    self.selectedWorkReportAnalyticsTemplateId = targetTemplateId
                    if !targetTemplateId.isEmpty {
                        self.isLoadingWorkReportAnalytics = true
                        let anaRes = await self.workReportsService.fetchAnalyticsSnapshot(templateId: targetTemplateId)
                        guard !Task.isCancelled, self.isSessionValid(token) else { return }
                        self.isLoadingWorkReportAnalytics = false
                        if case .success(let ana, _) = anaRes {
                            self.workReportAnalytics = ana
                        }
                    } else {
                        self.workReportAnalytics = WorkReportsAnalyticsSnapshot()
                    }
                }
            }
        }
    }

    public func selectWorkReportAnalyticsTemplate(_ templateId: String) async {
        let cleanId = templateId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let token = captureSessionToken(),
              currentUser?.canViewWorkReportAnalytics == true,
              !cleanId.isEmpty else {
            return
        }
        selectedWorkReportAnalyticsTemplateId = cleanId
        isLoadingWorkReportAnalytics = true
        defer {
            if isSessionValid(token), selectedWorkReportAnalyticsTemplateId == cleanId {
                isLoadingWorkReportAnalytics = false
            }
        }
        let res = await workReportsService.fetchAnalyticsSnapshot(templateId: cleanId)
        guard !Task.isCancelled,
              isSessionValid(token),
              selectedWorkReportAnalyticsTemplateId == cleanId else {
            return
        }
        if case .success(let ana, _) = res {
            self.workReportAnalytics = ana
        }
    }

    public func selectWorkReportHistoryDate(_ dateIso: String) {
        let clean = dateIso.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LeaveContract.isValidIsoDate(clean) else { return }
        let todayIso = LeaveContract.todayVietnamIsoDate()
        let clamped = clean > todayIso ? todayIso : clean
        workReportHistorySelectedDate = clamped
        workReportHistoryFilterByDate = true
    }

    public func setWorkReportHistoryFilterMode(byDate: Bool) {
        workReportHistoryFilterByDate = byDate
    }

    public func loadMoreWorkReportReviews() async {
        guard let token = captureSessionToken(),
              !isLoadingWorkReports,
              !isLoadingMoreWorkReportReviews,
              workReportReviewsHasMore,
              let cursor = workReportReviewsNextCursor,
              !cursor.isEmpty else {
            return
        }
        let nextPage = workReportReviewsPage + 1
        isLoadingMoreWorkReportReviews = true
        defer {
            isLoadingMoreWorkReportReviews = false
        }
        let revRes = await workReportsService.fetchPendingReviews(
            cursor: cursor,
            pageSize: Self.leaveInboxPageSize
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success(let newItems, _) = revRes {
            let existingIds = Set(workReportReviews.map { $0.id })
            let appended = newItems.filter { !existingIds.contains($0.id) }
            workReportReviews.append(contentsOf: appended)
            workReportReviewsPage = nextPage
            workReportReviewsNextCursor = workReportsService.lastPendingReviewsNextCursor
            workReportReviewsHasMore = workReportsService.lastPendingReviewsHasMore
                && !(workReportReviewsNextCursor ?? "").isEmpty
        }
    }

    public func loadWorkReportObligations() async {
        guard let token = captureSessionToken() else { return }
        let res = await workReportsService.fetchMyObligations()
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success(let list, _) = res {
            workReportObligations = list
            if let user = currentUser {
                let cleanUserId = user.id.trimmingCharacters(in: .whitespacesAndNewlines)
                if let matchedOb = list.first(where: {
                    !$0.assigneeDisplayName.isEmpty &&
                    !MiniBiUser.looksLikeLoginHandle($0.assigneeDisplayName, username: user.username) &&
                    (!cleanUserId.isEmpty && $0.assigneeUserId.caseInsensitiveCompare(cleanUserId) == .orderedSame)
                }) ?? list.first(where: {
                    !$0.assigneeDisplayName.isEmpty &&
                    !MiniBiUser.looksLikeLoginHandle($0.assigneeDisplayName, username: user.username)
                }) {
                    applyResolvedCurrentUserFullNameIfNeeded(matchedOb.assigneeDisplayName)
                }
            }
            // Keep open editor synchronized if present (without wiping unsaved editorFieldValues!)
            if let currentEditor = selectedObligationEditor,
               let refreshed = list.first(where: {
                   (!currentEditor.obligationIdUuid.isEmpty && $0.obligationIdUuid == currentEditor.obligationIdUuid)
                   || ($0.id != 0 && $0.id == currentEditor.id)
               }) {
                var merged = refreshed
                if merged.sections.isEmpty {
                    merged.sections = currentEditor.sections
                }
                if merged.formPayload.isEmpty {
                    merged.formPayload = currentEditor.formPayload
                }
                if merged.submissionVersion == nil {
                    merged.submissionVersion = currentEditor.submissionVersion
                }
                selectedObligationEditor = merged
            }
        }
    }

    private static func seedDefaultFieldValues(
        base: [String: String],
        sections: [WorkReportSectionSchema]
    ) -> [String: String] {
        var result = base
        for section in sections {
            for field in section.fields where result[field.id] == nil {
                if let def = field.defaultValue, !def.isEmpty {
                    result[field.id] = def
                } else if field.isBooleanType {
                    result[field.id] = "false"
                }
            }
        }
        return result
    }

    public func openObligationEditor(_ obligation: WorkReportObligationItem) async {
        guard let token = captureSessionToken() else { return }
        selectedObligationEditor = obligation
        editorFieldValues = Self.seedDefaultFieldValues(base: obligation.formPayload, sections: obligation.sections)

        // Fetch full detail to ensure latest schema_json, payload_json, submission_version, and `is_overdue`
        let detailRes = await workReportsService.fetchObligationDetail(
            obligationIdUuid: obligation.obligationIdUuid,
            fallback: obligation
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success(let detail, _) = detailRes {
            selectedObligationEditor = detail
            editorFieldValues = Self.seedDefaultFieldValues(base: detail.formPayload, sections: detail.sections)
            if let idx = workReportObligations.firstIndex(where: {
                (!detail.obligationIdUuid.isEmpty && $0.obligationIdUuid == detail.obligationIdUuid)
                || ($0.id != 0 && $0.id == detail.id)
            }) {
                workReportObligations[idx] = detail
            }
        }
    }

    public func closeObligationEditor() {
        selectedObligationEditor = nil
        editorFieldValues = [:]
    }

    public func saveWorkReportDraft() async {
        guard let token = captureSessionToken(),
              let editor = selectedObligationEditor else {
            return
        }
        guard WorkReportsContract.isEditableObligation(editor) else {
            let isInactive = editor.obligationStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() != WorkReportsContract.obligationStatusActive
            showBanner(isInactive ? WorkReportsContract.obligationInactiveMessageVi : WorkReportsContract.deadlinePassedMessageVi, isError: true)
            return
        }

        isSavingWorkReport = true
        let result = await workReportsService.saveDraft(
            obligationIdUuid: editor.obligationIdUuid,
            expectedVersion: editor.submissionVersion,
            formPayload: editorFieldValues,
            sections: editor.sections,
            fallback: editor
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        isSavingWorkReport = false

        await handleWorkReportMutationResult(result, currentEditor: editor, isFinalSubmit: false, token: token)
    }

    public func submitWorkReportFinal() async {
        guard let token = captureSessionToken(),
              let editor = selectedObligationEditor else {
            return
        }
        guard WorkReportsContract.isEditableObligation(editor) else {
            let isInactive = editor.obligationStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() != WorkReportsContract.obligationStatusActive
            showBanner(isInactive ? WorkReportsContract.obligationInactiveMessageVi : WorkReportsContract.deadlinePassedMessageVi, isError: true)
            return
        }

        // Validate required fields (boolean toggle fields are valid at both "Có / Đạt" and "Không")
        if let validationError = WorkReportsContract.validateFormPayloadForSubmit(
            formPayload: editorFieldValues,
            sections: editor.sections
        ) {
            showBanner(validationError, isError: true)
            return
        }

        isSavingWorkReport = true
        let result = await workReportsService.submitReport(
            obligationIdUuid: editor.obligationIdUuid,
            expectedVersion: editor.submissionVersion,
            formPayload: editorFieldValues,
            sections: editor.sections,
            fallback: editor
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        isSavingWorkReport = false

        await handleWorkReportMutationResult(result, currentEditor: editor, isFinalSubmit: true, token: token)
    }

    private func handleWorkReportMutationResult(
        _ result: MiniBiApiResult<WorkReportObligationItem>,
        currentEditor: WorkReportObligationItem,
        isFinalSubmit: Bool,
        token: SessionRequestToken
    ) async {
        guard !Task.isCancelled, isSessionValid(token) else { return }
        switch result {
        case .success(let updated, _):
            var merged = updated
            if merged.id == 0 && merged.obligationIdUuid.isEmpty { merged = currentEditor }
            if merged.sections.isEmpty { merged.sections = currentEditor.sections }
            if merged.formPayload.isEmpty { merged.formPayload = editorFieldValues }
            if isFinalSubmit {
                merged.submissionState = WorkReportsContract.stateSubmitted
            } else if merged.submissionState == WorkReportsContract.stateNotStarted {
                merged.submissionState = WorkReportsContract.stateDraft
            }
            selectedObligationEditor = merged
            editorFieldValues = Self.seedDefaultFieldValues(base: merged.formPayload, sections: merged.sections)
            if let idx = workReportObligations.firstIndex(where: {
                (!currentEditor.obligationIdUuid.isEmpty && $0.obligationIdUuid == currentEditor.obligationIdUuid)
                || ($0.id != 0 && $0.id == currentEditor.id)
            }) {
                workReportObligations[idx] = merged
            }
            showBanner(isFinalSubmit ? "Đã nộp báo cáo công việc thành công." : "Đã lưu bản nháp báo cáo.")
            await loadWorkReportObligations()

        case .failure(let message, let httpStatus, let errorCode, _):
            let normalizedCode = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 409 && normalizedCode == WorkReportsContract.codeDeadlinePassed {
                // Requirement 3.6:
                // 1. Display exact Vietnamese message: "Đã quá hạn nộp báo cáo."
                showBanner(WorkReportsContract.deadlinePassedMessageVi, isError: true)
                // 2. Immediately switch form to read-only mode
                var lockedEditor = currentEditor
                lockedEditor.isOverdue = true
                selectedObligationEditor = lockedEditor
                // 3. Move item in obligations list to History tab and reload from server
                if let idx = workReportObligations.firstIndex(where: {
                    (!currentEditor.obligationIdUuid.isEmpty && $0.obligationIdUuid == currentEditor.obligationIdUuid)
                    || ($0.id != 0 && $0.id == currentEditor.id)
                }) {
                    workReportObligations[idx].isOverdue = true
                }
                await loadWorkReportObligations()
            } else if httpStatus == 409 {
                // Version conflict (NOT deadline passed): reload latest version from server,
                // preserve the user's unsaved draft (`editorFieldValues`), and prompt confirmation to re-submit.
                let detailRes = await workReportsService.fetchObligationDetail(
                    obligationIdUuid: currentEditor.obligationIdUuid,
                    fallback: currentEditor
                )
                guard !Task.isCancelled, isSessionValid(token) else { return }
                if case .success(let refreshed, _) = detailRes {
                    var updatedEditor = refreshed
                    if updatedEditor.sections.isEmpty {
                        updatedEditor.sections = currentEditor.sections
                    }
                    selectedObligationEditor = updatedEditor
                    // Seed only missing default keys if any new schema fields appeared; NEVER overwrite user's edited `editorFieldValues`!
                    for (k, v) in Self.seedDefaultFieldValues(base: refreshed.formPayload, sections: updatedEditor.sections) where editorFieldValues[k] == nil {
                        editorFieldValues[k] = v
                    }
                    if let idx = workReportObligations.firstIndex(where: {
                        (!refreshed.obligationIdUuid.isEmpty && $0.obligationIdUuid == refreshed.obligationIdUuid)
                        || ($0.id != 0 && $0.id == refreshed.id)
                    }) {
                        workReportObligations[idx] = updatedEditor
                    }
                }
                showBanner(
                    "Dữ liệu báo cáo đã thay đổi trên hệ thống (phiên bản mới). Nội dung bạn đang nhập được giữ nguyên — vui lòng kiểm tra lại và xác nhận lưu/gửi lại.",
                    isError: true
                )
            } else if httpStatus == 403 {
                showBanner(message, isError: true)
                await loadWorkReportObligations()
                guard !Task.isCancelled, isSessionValid(token) else { return }
                if let refreshed = workReportObligations.first(where: {
                    (!currentEditor.obligationIdUuid.isEmpty && $0.obligationIdUuid == currentEditor.obligationIdUuid)
                    || ($0.id != 0 && $0.id == currentEditor.id)
                }) {
                    selectedObligationEditor = refreshed
                }
            } else {
                showBanner(message, isError: true)
            }
        }
    }

    public func fetchWorkReportReviewDetail(review: WorkReportReviewItem) async -> MiniBiApiResult<WorkReportReviewItem> {
        let targetId = review.obligationIdUuid.isEmpty ? review.submissionIdUuid : review.obligationIdUuid
        return await workReportsService.fetchReviewSubmissionDetail(obligationIdUuid: targetId, fallback: review)
    }

    public func submitWorkReportReviewDecision(
        review: WorkReportReviewItem,
        decision: String,
        comment: String
    ) async {
        guard let token = captureSessionToken() else { return }
        let targetObligationId = review.obligationIdUuid.isEmpty ? review.submissionIdUuid : review.obligationIdUuid
        let res = await workReportsService.decideReview(
            submissionIdUuid: targetObligationId,
            decision: decision,
            comment: comment,
            expectedVersion: review.version
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        switch res {
        case .success:
            selectedReviewDetail = nil
            showBanner(decision == WorkReportsContract.decisionApprove ? "Đã phê duyệt báo cáo." : "Đã từ chối báo cáo.")
            await loadWorkReportsData()
        case .failure(let message, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").uppercased()
            if httpStatus == 409 || codeUpper.contains("CONFLICT") {
                await loadWorkReportsData()
                guard !Task.isCancelled, isSessionValid(token) else { return }
                if let refreshed = workReportReviews.first(where: {
                    $0.id == review.id
                    || (!review.obligationIdUuid.isEmpty && $0.obligationIdUuid == review.obligationIdUuid)
                }) {
                    selectedReviewDetail = refreshed
                }
                showBanner(
                    "Báo cáo đã thay đổi phiên bản trên máy chủ. Dữ liệu mới nhất đã được tải lại và ghi chú của bạn được giữ nguyên — vui lòng kiểm tra rồi xác nhận lại.",
                    isError: true
                )
            } else {
                showBanner(message, isError: true)
            }
        }
    }

    // MARK: - Recruitment Posts ("Tin tuyển dụng" — Read-Only Feed & Detail)

    public func cancelInFlightRecruitmentPostRequests() {
        recruitmentPostsFetchGeneration &+= 1
        cancelInFlightTasksWithPrefix("recruitment_posts:")
        recruitmentPostsLoading = false
        recruitmentPostsLoadingMore = false
        recruitmentPostDetailFetchGeneration &+= 1
        cancelInFlightTasksWithPrefix("recruitment_post_detail:")
        recruitmentPostDetailLoading = false
    }

    public var hasActiveRecruitmentPostFilter: Bool {
        selectedRecruitmentIndustrialParkId != nil || selectedRecruitmentLaborTypeKey != nil
    }

    public var hasServerRecruitmentFacets: Bool {
        recruitmentCatalogTotalCount != nil
            || recruitmentTotalCount != nil
            || recruitmentServerIndustrialParks.contains(where: { $0.jobCount > 0 })
            || recruitmentServerLaborTypes.contains(where: { $0.jobCount > 0 })
    }

    public var recruitmentCatalogTotalJobCount: Int {
        if let catalogTotal = recruitmentCatalogTotalCount, catalogTotal > 0 {
            return catalogTotal
        }
        let kcnSum = recruitmentServerIndustrialParks.reduce(0) { $0 + max(0, $1.jobCount) }
        if kcnSum > 0 {
            return kcnSum
        }
        if let total = recruitmentTotalCount, total > 0 {
            return total
        }
        return recruitmentPosts.count
    }

    public var recruitmentHeaderBadgeText: String? {
        let totalCatalogJobs = recruitmentCatalogTotalJobCount
        guard !recruitmentPosts.isEmpty || totalCatalogJobs > 0 else {
            return nil
        }
        if hasActiveRecruitmentPostFilter {
            let filteredTotal: Int
            if let serverTotal = recruitmentTotalCount, hasServerRecruitmentFacets {
                filteredTotal = serverTotal
            } else {
                filteredTotal = filteredRecruitmentPosts.count
            }
            return "\(filteredTotal)/\(max(totalCatalogJobs, filteredTotal))"
        }
        return "\(max(totalCatalogJobs, recruitmentPosts.count))"
    }

    private func syncProjectedRecruitmentTotalCountForActiveFilter() {
        guard hasServerRecruitmentFacets else { return }
        let kcnId = selectedRecruitmentIndustrialParkId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let laborKey = selectedRecruitmentLaborTypeKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if kcnId.isEmpty && laborKey.isEmpty {
            if let catalogTotal = recruitmentCatalogTotalCount {
                recruitmentTotalCount = catalogTotal
            }
        } else if !kcnId.isEmpty && laborKey.isEmpty {
            if let matchedKcn = availableRecruitmentIndustrialParkFilters.first(where: {
                $0.industrialParkId.caseInsensitiveCompare(kcnId) == .orderedSame
                    || $0.displayName.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(kcnId) == .orderedSame
            }) {
                recruitmentTotalCount = matchedKcn.jobCount
            }
        } else if kcnId.isEmpty && !laborKey.isEmpty {
            if let matchedLabor = availableRecruitmentLaborTypeFilters.first(where: {
                $0.laborTypeKey == laborKey
            }) {
                recruitmentTotalCount = matchedLabor.jobCount
            }
        }
    }

    public var availableRecruitmentIndustrialParkFilters: [RecruitmentPostIndustrialParkSummary] {
        var result: [RecruitmentPostIndustrialParkSummary] = []
        var indexById: [String: Int] = [:]
        var indexByName: [String: Int] = [:]

        let serverParksWithCounts = recruitmentServerIndustrialParks.filter { $0.jobCount >= 1 }
        if !serverParksWithCounts.isEmpty || hasServerRecruitmentFacets {
            for park in serverParksWithCounts {
                let cleanId = park.industrialParkId.trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanName = park.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanId.isEmpty || !cleanName.isEmpty else { continue }
                let idKey = cleanId.lowercased()
                let nameKey = cleanName.lowercased()
                if let existingIdx = (!idKey.isEmpty ? indexById[idKey] : nil) ?? (!nameKey.isEmpty ? indexByName[nameKey] : nil) {
                    result[existingIdx].jobCount = max(result[existingIdx].jobCount, park.jobCount)
                    continue
                }
                let newIdx = result.count
                result.append(
                    RecruitmentPostIndustrialParkSummary(
                        industrialParkId: cleanId.isEmpty ? cleanName : cleanId,
                        industrialParkCode: park.industrialParkCode.isEmpty ? cleanName : park.industrialParkCode,
                        displayName: cleanName.isEmpty ? cleanId : cleanName,
                        active: park.active,
                        jobCount: park.jobCount
                    )
                )
                if !idKey.isEmpty {
                    indexById[idKey] = newIdx
                }
                if !nameKey.isEmpty {
                    indexByName[nameKey] = newIdx
                }
            }
        } else {
            for item in recruitmentPosts {
                let park = item.industrialPark
                let cleanId = park.industrialParkId.trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanName = park.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanId.isEmpty || !cleanName.isEmpty else { continue }
                let idKey = cleanId.lowercased()
                let nameKey = cleanName.lowercased()
                if let existingIdx = (!idKey.isEmpty ? indexById[idKey] : nil) ?? (!nameKey.isEmpty ? indexByName[nameKey] : nil) {
                    result[existingIdx].jobCount += 1
                    continue
                }
                let newIdx = result.count
                result.append(
                    RecruitmentPostIndustrialParkSummary(
                        industrialParkId: cleanId.isEmpty ? cleanName : cleanId,
                        industrialParkCode: park.industrialParkCode.isEmpty ? cleanName : park.industrialParkCode,
                        displayName: cleanName.isEmpty ? cleanId : cleanName,
                        active: park.active,
                        jobCount: 1
                    )
                )
                if !idKey.isEmpty {
                    indexById[idKey] = newIdx
                }
                if !nameKey.isEmpty {
                    indexByName[nameKey] = newIdx
                }
            }
        }

        let viLocale = Locale(identifier: "vi_VN")
        return result
            .filter { $0.jobCount >= 1 }
            .sorted {
                $0.displayName.compare($1.displayName, options: [.caseInsensitive, .diacriticInsensitive], range: nil, locale: viLocale) == .orderedAscending
            }
    }

    public var availableRecruitmentLaborTypeFilters: [RecruitmentPostLaborTypeSummary] {
        var result: [RecruitmentPostLaborTypeSummary] = []
        var indexByKey: [String: Int] = [:]

        let serverLaborTypesWithCounts = recruitmentServerLaborTypes.filter { $0.jobCount >= 1 }
        if !serverLaborTypesWithCounts.isEmpty || hasServerRecruitmentFacets {
            for lt in serverLaborTypesWithCounts {
                let key = lt.laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty else { continue }
                if let existingIdx = indexByKey[key] {
                    result[existingIdx].jobCount = max(result[existingIdx].jobCount, lt.jobCount)
                } else {
                    indexByKey[key] = result.count
                    result.append(
                        RecruitmentPostLaborTypeSummary(
                            laborTypeKey: key,
                            displayName: lt.displayName,
                            jobCount: lt.jobCount
                        )
                    )
                }
            }
        } else {
            for item in recruitmentPosts {
                var seenInPost = Set<String>()
                for lt in item.general.laborTypes {
                    let key = lt.laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !key.isEmpty, seenInPost.insert(key).inserted else { continue }
                    if let existingIdx = indexByKey[key] {
                        result[existingIdx].jobCount += 1
                    } else {
                        indexByKey[key] = result.count
                        result.append(
                            RecruitmentPostLaborTypeSummary(
                                laborTypeKey: key,
                                displayName: lt.displayName,
                                jobCount: 1
                            )
                        )
                    }
                }
            }
        }

        let viLocale = Locale(identifier: "vi_VN")
        return result
            .filter { $0.jobCount >= 1 }
            .sorted {
                $0.displayName.compare($1.displayName, options: [.caseInsensitive, .diacriticInsensitive], range: nil, locale: viLocale) == .orderedAscending
            }
    }

    public var filteredRecruitmentPosts: [RecruitmentPostItem] {
        recruitmentPosts.filter { item in
            if let kcnFilter = selectedRecruitmentIndustrialParkId?.trimmingCharacters(in: .whitespacesAndNewlines),
               !kcnFilter.isEmpty {
                let matchesId = item.industrialPark.industrialParkId.caseInsensitiveCompare(kcnFilter) == .orderedSame
                let matchesName = item.industrialPark.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(kcnFilter) == .orderedSame
                if !matchesId && !matchesName {
                    return false
                }
            }
            if let laborKey = selectedRecruitmentLaborTypeKey?.trimmingCharacters(in: .whitespacesAndNewlines),
               !laborKey.isEmpty,
               !item.general.laborTypes.contains(where: { $0.laborTypeKey == laborKey }) {
                return false
            }
            return true
        }
    }

    public func selectRecruitmentIndustrialParkFilter(_ industrialParkId: String?) async {
        let clean = industrialParkId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let newValue: String? = clean.isEmpty ? nil : clean
        let changed = selectedRecruitmentIndustrialParkId != newValue
        selectedRecruitmentIndustrialParkId = newValue
        syncProjectedRecruitmentTotalCountForActiveFilter()
        if hasServerRecruitmentFacets {
            if changed {
                await loadRecruitmentPosts(reset: true)
            }
        } else if hasActiveRecruitmentPostFilter {
            await ensureAllRecruitmentPostsLoadedForFiltering()
        }
    }

    public func selectRecruitmentLaborTypeFilter(_ laborTypeKey: String?) async {
        let clean = laborTypeKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let newValue: String? = clean.isEmpty ? nil : clean
        let changed = selectedRecruitmentLaborTypeKey != newValue
        selectedRecruitmentLaborTypeKey = newValue
        syncProjectedRecruitmentTotalCountForActiveFilter()
        if hasServerRecruitmentFacets {
            if changed {
                await loadRecruitmentPosts(reset: true)
            }
        } else if hasActiveRecruitmentPostFilter {
            await ensureAllRecruitmentPostsLoadedForFiltering()
        }
    }

    public func clearRecruitmentPostFilters() {
        let wasFiltering = hasActiveRecruitmentPostFilter
        selectedRecruitmentIndustrialParkId = nil
        selectedRecruitmentLaborTypeKey = nil
        syncProjectedRecruitmentTotalCountForActiveFilter()
        if wasFiltering && hasServerRecruitmentFacets {
            Task { await loadRecruitmentPosts(reset: true) }
        }
    }

    public func ensureAllRecruitmentPostsLoaded(maxPages: Int = 50) async {
        let safeMaxPages = max(1, maxPages)
        while (recruitmentPostsLoading || recruitmentPostsLoadingMore) && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 25_000_000)
        }
        var loadedPages = 0
        while recruitmentPostsHasMore && loadedPages < safeMaxPages {
            while (recruitmentPostsLoading || recruitmentPostsLoadingMore) && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 25_000_000)
            }
            guard !Task.isCancelled,
                  recruitmentPostsHasMore,
                  !recruitmentPostsAccessDenied,
                  !recruitmentPostsFeatureUnavailable else {
                break
            }
            let prevCursor = recruitmentPostsNextCursor
            let prevSnapshot = recruitmentPostsSnapshotToken
            let prevCount = recruitmentPosts.count
            loadedPages += 1
            await loadMoreRecruitmentPosts()
            if recruitmentPostsError != nil ||
                (recruitmentPostsNextCursor == prevCursor
                 && recruitmentPostsSnapshotToken == prevSnapshot
                 && recruitmentPosts.count == prevCount) {
                break
            }
        }
    }

    public func ensureAllRecruitmentPostsLoadedForFiltering(maxPages: Int = 50) async {
        guard hasActiveRecruitmentPostFilter else { return }
        await ensureAllRecruitmentPostsLoaded(maxPages: maxPages)
    }

    public func resetRecruitmentPostsState() {
        cancelInFlightRecruitmentPostRequests()
        recruitmentPosts = []
        recruitmentTotalCount = nil
        recruitmentCatalogTotalCount = nil
        recruitmentServerIndustrialParks = []
        recruitmentServerLaborTypes = []
        selectedRecruitmentIndustrialParkId = nil
        selectedRecruitmentLaborTypeKey = nil
        recruitmentPostsError = nil
        recruitmentPostsErrorCode = nil
        recruitmentPostsHasMore = false
        recruitmentPostsNextCursor = nil
        recruitmentPostsSnapshotToken = nil
        recruitmentPostsAccessDenied = false
        recruitmentPostsFeatureUnavailable = false
        selectedRecruitmentPostDetail = nil
        recruitmentPostDetailError = nil
        recruitmentPostDetailBriefId = nil
        selectedRecruitmentPostsTab = .published
        recruitmentPostContext = nil
        recruitmentPostContextLoading = false
        myRecruitmentPosts = []
        myRecruitmentPostsLoading = false
        myRecruitmentPostsLoadingMore = false
        myRecruitmentPostsError = nil
        myRecruitmentPostsHasMore = false
        myRecruitmentPostsNextCursor = nil
        myRecruitmentPostsSnapshotToken = nil
        myRecruitmentPostsFetchGeneration &+= 1
        closeRecruitmentPostEditor()
        recruitmentPostWithdrawingBriefId = nil
        recruitmentPostMutationIdempotencyKeys = [:]
    }

    public func loadRecruitmentPosts(reset: Bool = true) async {
        await loadRecruitmentPostsInternal(reset: reset, isSnapshotInvalidRetry: false)
        if reset && hasActiveRecruitmentPostFilter && !hasServerRecruitmentFacets {
            await ensureAllRecruitmentPostsLoadedForFiltering()
        }
    }

    public func loadMoreRecruitmentPosts() async {
        guard !recruitmentPostsLoading,
              !recruitmentPostsLoadingMore,
              recruitmentPostsHasMore,
              !recruitmentPostsAccessDenied,
              !recruitmentPostsFeatureUnavailable else {
            return
        }
        let cursor = recruitmentPostsNextCursor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let snapshot = recruitmentPostsSnapshotToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cursor.isEmpty, !snapshot.isEmpty else {
            return
        }
        await loadRecruitmentPostsInternal(reset: false, isSnapshotInvalidRetry: false)
    }

    private func loadRecruitmentPostsInternal(
        reset: Bool,
        isSnapshotInvalidRetry: Bool
    ) async {
        guard currentUser?.isPartner != true, let token = captureSessionToken() else {
            resetRecruitmentPostsState()
            return
        }
        if !reset && (recruitmentPostsLoading || recruitmentPostsLoadingMore) {
            return
        }

        let expectedCursor: String? = reset
            ? nil
            : recruitmentPostsNextCursor?.trimmingCharacters(in: .whitespacesAndNewlines)
        let expectedSnapshot: String? = reset
            ? nil
            : recruitmentPostsSnapshotToken?.trimmingCharacters(in: .whitespacesAndNewlines)

        if !reset && ((expectedCursor?.isEmpty ?? true) || (expectedSnapshot?.isEmpty ?? true)) {
            return
        }

        if reset {
            cancelInFlightTasksWithPrefix("recruitment_posts:")
            recruitmentPostsFetchGeneration &+= 1
            recruitmentPostsLoading = true
            recruitmentPostsLoadingMore = false
            recruitmentPostsError = nil
            recruitmentPostsErrorCode = nil
            recruitmentPostsAccessDenied = false
            recruitmentPostsFeatureUnavailable = false
            recruitmentPostsNextCursor = nil
            recruitmentPostsSnapshotToken = nil
            recruitmentPostsHasMore = false
        } else {
            recruitmentPostsFetchGeneration &+= 1
            recruitmentPostsLoadingMore = true
            recruitmentPostsError = nil
            recruitmentPostsErrorCode = nil
        }

        let expectedFetchGen = recruitmentPostsFetchGeneration
        let activeIndustrialParkId = selectedRecruitmentIndustrialParkId
        let activeLaborTypeKey = selectedRecruitmentLaborTypeKey
        let res = await recruitmentPostService.listRecruitmentPosts(
            pageSize: RecruitmentPostContract.defaultPageSize,
            cursor: expectedCursor,
            snapshotToken: expectedSnapshot,
            industrialParkId: activeIndustrialParkId,
            laborTypeKey: activeLaborTypeKey,
            includeFacets: true
        )
        guard !Task.isCancelled,
              isSessionValid(token),
              recruitmentPostsFetchGeneration == expectedFetchGen else {
            if recruitmentPostsFetchGeneration == expectedFetchGen {
                recruitmentPostsLoading = false
                recruitmentPostsLoadingMore = false
            }
            return
        }

        switch res {
        case .success(let page, _):
            if !reset {
                guard recruitmentPostsNextCursor == expectedCursor,
                      recruitmentPostsSnapshotToken == expectedSnapshot else {
                    recruitmentPostsLoading = false
                    recruitmentPostsLoadingMore = false
                    return
                }
                recruitmentPosts = RecruitmentPostContract.mergeUniqueItems(
                    current: recruitmentPosts,
                    incoming: page.items
                )
                recruitmentPostsSnapshotToken = expectedSnapshot
            } else {
                recruitmentPosts = RecruitmentPostContract.mergeUniqueItems(
                    current: [],
                    incoming: page.items
                )
                recruitmentPostsSnapshotToken = page.snapshotToken
            }

            if let pageTotal = page.totalCount {
                recruitmentTotalCount = pageTotal
                if !hasActiveRecruitmentPostFilter || recruitmentCatalogTotalCount == nil {
                    recruitmentCatalogTotalCount = pageTotal
                }
            } else if reset && !hasActiveRecruitmentPostFilter {
                recruitmentTotalCount = nil
                recruitmentCatalogTotalCount = nil
            }

            if !page.industrialParks.isEmpty {
                if !hasActiveRecruitmentPostFilter
                    || recruitmentServerIndustrialParks.isEmpty
                    || page.industrialParks.count >= recruitmentServerIndustrialParks.count {
                    recruitmentServerIndustrialParks = page.industrialParks
                }
            } else if reset && !hasActiveRecruitmentPostFilter {
                recruitmentServerIndustrialParks = []
            }

            if !page.laborTypes.isEmpty {
                if !hasActiveRecruitmentPostFilter
                    || recruitmentServerLaborTypes.isEmpty
                    || page.laborTypes.count >= recruitmentServerLaborTypes.count {
                    recruitmentServerLaborTypes = page.laborTypes
                }
            } else if reset && !hasActiveRecruitmentPostFilter {
                recruitmentServerLaborTypes = []
            }

            recruitmentPostsHasMore = page.hasMore
            recruitmentPostsNextCursor = page.nextCursor
            recruitmentPostsError = nil
            recruitmentPostsErrorCode = nil
            recruitmentPostsAccessDenied = false
            recruitmentPostsFeatureUnavailable = false
            recruitmentPostsLoading = false
            recruitmentPostsLoadingMore = false

        case .failure(let message, let httpStatus, let errorCode, _):
            if res.isCancelledRequest {
                recruitmentPostsLoading = false
                recruitmentPostsLoadingMore = false
                return
            }
            let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 401 || code == "UNAUTHENTICATED" {
                resetRecruitmentPostsState()
                return
            }
            if httpStatus == 403 || code == "ACTOR_NOT_AVAILABLE" || code == "RECRUITMENT_POST_ACCESS_DENIED" {
                let deniedCode = code ?? "RECRUITMENT_POST_ACCESS_DENIED"
                resetRecruitmentPostsState()
                recruitmentPostsAccessDenied = true
                recruitmentPostsErrorCode = deniedCode
                recruitmentPostsError = RecruitmentPostContract.errorMessageForCode(deniedCode)
                return
            }
            if code == "RECRUITMENT_POST_SNAPSHOT_INVALID" || code == "SNAPSHOT_EXPIRED" || code == "INVALID_CURSOR" {
                if !isSnapshotInvalidRetry {
                    recruitmentPostsLoading = false
                    recruitmentPostsLoadingMore = false
                    await loadRecruitmentPostsInternal(reset: true, isSnapshotInvalidRetry: true)
                    return
                }
                recruitmentPostsLoading = false
                recruitmentPostsLoadingMore = false
                recruitmentPostsErrorCode = "RECRUITMENT_POST_SNAPSHOT_INVALID"
                recruitmentPostsError = RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_UNAVAILABLE")
                return
            }
            if httpStatus == 404 {
                recruitmentPosts = []
                recruitmentPostsHasMore = false
                recruitmentPostsNextCursor = nil
                recruitmentPostsSnapshotToken = nil
                recruitmentPostsFeatureUnavailable = true
                recruitmentPostsErrorCode = code ?? "NOT_FOUND"
                recruitmentPostsError = "Tính năng Tin tuyển dụng hiện tạm thời không khả dụng."
                recruitmentPostsLoading = false
                recruitmentPostsLoadingMore = false
                return
            }
            recruitmentPostsErrorCode = code ?? "RECRUITMENT_POST_UNAVAILABLE"
            recruitmentPostsError = message.isEmpty
                ? RecruitmentPostContract.errorMessageForCode(code)
                : message
            recruitmentPostsLoading = false
            recruitmentPostsLoadingMore = false
        }
    }

    public func openRecruitmentPostDetail(briefId: String) async {
        guard currentUser?.isPartner != true, let token = captureSessionToken() else {
            return
        }
        let cleanBriefId = briefId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBriefId.isEmpty else { return }

        recruitmentPostDetailFetchGeneration &+= 1
        let expectedDetailGen = recruitmentPostDetailFetchGeneration
        recruitmentPostDetailBriefId = cleanBriefId
        selectedRecruitmentPostDetail = nil
        recruitmentPostDetailError = nil
        recruitmentPostDetailLoading = true

        let res = await recruitmentPostService.getRecruitmentPostDetail(briefId: cleanBriefId)
        guard !Task.isCancelled,
              isSessionValid(token),
              recruitmentPostDetailFetchGeneration == expectedDetailGen,
              recruitmentPostDetailBriefId == cleanBriefId else {
            return
        }

        switch res {
        case .success(let item, _):
            selectedRecruitmentPostDetail = item
            recruitmentPostDetailError = nil
            recruitmentPostDetailLoading = false
            syncRecruitmentPostItemInLists(item)

        case .failure(let message, let httpStatus, let errorCode, _):
            if res.isCancelledRequest {
                recruitmentPostDetailLoading = false
                return
            }
            let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 401 || code == "UNAUTHENTICATED" {
                resetRecruitmentPostsState()
                return
            }
            if httpStatus == 403 || code == "ACTOR_NOT_AVAILABLE" || code == "RECRUITMENT_POST_ACCESS_DENIED" {
                let deniedCode = code ?? "RECRUITMENT_POST_ACCESS_DENIED"
                resetRecruitmentPostsState()
                recruitmentPostsAccessDenied = true
                recruitmentPostsErrorCode = deniedCode
                recruitmentPostsError = RecruitmentPostContract.errorMessageForCode(deniedCode)
                return
            }
            if httpStatus == 404 || code == "RECRUITMENT_POST_NOT_FOUND" {
                closeRecruitmentPostDetail()
                recruitmentPosts.removeAll(where: { $0.briefId == cleanBriefId })
                showBanner("Tin tuyển dụng không còn hiệu lực.", isError: true)
                return
            }
            recruitmentPostDetailLoading = false
            recruitmentPostDetailError = message.isEmpty
                ? RecruitmentPostContract.errorMessageForCode(code)
                : message
        }
    }

    public func closeRecruitmentPostDetail() {
        recruitmentPostDetailFetchGeneration &+= 1
        recruitmentPostDetailLoading = false
        recruitmentPostDetailError = nil
        selectedRecruitmentPostDetail = nil
        recruitmentPostDetailBriefId = nil
    }

    // MARK: - My Recruitment Posts ("Tin của tôi" — Context / Mine / Create / Edit / Withdraw / Repost)

    public var canCreateRecruitmentPost: Bool {
        recruitmentPostContext?.canCreate == true
            && !(recruitmentPostContext?.managedProjects.isEmpty ?? true)
    }

    public func canRepostRecruitmentPost(_ item: RecruitmentPostItem) -> Bool {
        guard item.status == "WITHDRAWN", canCreateRecruitmentPost else { return false }
        return recruitmentPostContext?.managedProjects.contains(where: { $0.projectId == item.project.projectId }) == true
    }

    public func resolveRecruitmentMutationIdempotencyKey(
        operation: String,
        payloadObject: [String: Any]
    ) -> String {
        let fingerprint: String = {
            if let data = try? JSONSerialization.data(withJSONObject: payloadObject, options: [.sortedKeys]),
               let str = String(data: data, encoding: .utf8) {
                return str
            }
            return UUID().uuidString
        }()
        if let existing = recruitmentPostMutationIdempotencyKeys[operation],
           existing.fingerprint == fingerprint {
            return existing.key
        }
        let freshKey = UUID().uuidString.lowercased()
        recruitmentPostMutationIdempotencyKeys[operation] = (fingerprint: fingerprint, key: freshKey)
        return freshKey
    }

    private func syncRecruitmentPostItemInLists(_ item: RecruitmentPostItem) {
        if item.status == "WITHDRAWN" {
            recruitmentPosts.removeAll(where: { $0.briefId == item.briefId })
        } else if let idx = recruitmentPosts.firstIndex(where: { $0.briefId == item.briefId }) {
            recruitmentPosts[idx] = item
        }
        if let myIdx = myRecruitmentPosts.firstIndex(where: { $0.briefId == item.briefId }) {
            myRecruitmentPosts[myIdx] = item
        }
        if selectedRecruitmentPostDetail?.briefId == item.briefId {
            selectedRecruitmentPostDetail = item
        }
    }

    public func loadRecruitmentPostContext(force: Bool = false) async {
        guard currentUser?.isPartner != true, let token = captureSessionToken() else {
            recruitmentPostContext = nil
            return
        }
        if recruitmentPostContextLoading && !force { return }
        if recruitmentPostContext != nil && !force { return }

        recruitmentPostContextLoading = true
        defer { recruitmentPostContextLoading = false }

        let res = await recruitmentPostService.getContext()
        guard !Task.isCancelled, isSessionValid(token) else { return }

        switch res {
        case .success(let ctx, _):
            recruitmentPostContext = ctx
        case .failure(_, let httpStatus, let errorCode, _):
            let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED" {
                expireSessionAndReturnToLogin()
            } else if httpStatus == 403 || code == "ACTOR_NOT_AVAILABLE" || code == "RECRUITMENT_POST_ACCESS_DENIED" {
                recruitmentPostContext = nil
            }
        }
    }

    public func selectRecruitmentPostsTab(_ tab: RecruitmentPostsTab) {
        selectedRecruitmentPostsTab = tab
        if tab == .mine && myRecruitmentPosts.isEmpty && !myRecruitmentPostsLoading {
            Task { await loadMyRecruitmentPosts(reset: true) }
        }
    }

    public func loadMyRecruitmentPosts(reset: Bool = true) async {
        await loadMyRecruitmentPostsInternal(reset: reset, isSnapshotInvalidRetry: false)
    }

    public func loadMoreMyRecruitmentPosts() async {
        guard !myRecruitmentPostsLoading,
              !myRecruitmentPostsLoadingMore,
              myRecruitmentPostsHasMore,
              !recruitmentPostsAccessDenied,
              !recruitmentPostsFeatureUnavailable else {
            return
        }
        let cursor = myRecruitmentPostsNextCursor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let snapshot = myRecruitmentPostsSnapshotToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cursor.isEmpty, !snapshot.isEmpty else { return }
        await loadMyRecruitmentPostsInternal(reset: false, isSnapshotInvalidRetry: false)
    }

    private func loadMyRecruitmentPostsInternal(
        reset: Bool,
        isSnapshotInvalidRetry: Bool
    ) async {
        guard currentUser?.isPartner != true, let token = captureSessionToken() else {
            resetRecruitmentPostsState()
            return
        }
        if !reset && (myRecruitmentPostsLoading || myRecruitmentPostsLoadingMore) {
            return
        }

        let expectedCursor: String? = reset
            ? nil
            : myRecruitmentPostsNextCursor?.trimmingCharacters(in: .whitespacesAndNewlines)
        let expectedSnapshot: String? = reset
            ? nil
            : myRecruitmentPostsSnapshotToken?.trimmingCharacters(in: .whitespacesAndNewlines)

        if !reset && ((expectedCursor?.isEmpty ?? true) || (expectedSnapshot?.isEmpty ?? true)) {
            return
        }

        if reset {
            myRecruitmentPostsFetchGeneration &+= 1
            myRecruitmentPostsLoading = true
            myRecruitmentPostsLoadingMore = false
            myRecruitmentPostsError = nil
            myRecruitmentPostsNextCursor = nil
            myRecruitmentPostsSnapshotToken = nil
            myRecruitmentPostsHasMore = false
        } else {
            myRecruitmentPostsFetchGeneration &+= 1
            myRecruitmentPostsLoadingMore = true
            myRecruitmentPostsError = nil
        }

        let expectedGen = myRecruitmentPostsFetchGeneration
        let res = await recruitmentPostService.listMyRecruitmentPosts(
            pageSize: RecruitmentPostContract.defaultPageSize,
            cursor: expectedCursor,
            snapshotToken: expectedSnapshot
        )
        guard !Task.isCancelled,
              isSessionValid(token),
              myRecruitmentPostsFetchGeneration == expectedGen else {
            if myRecruitmentPostsFetchGeneration == expectedGen {
                myRecruitmentPostsLoading = false
                myRecruitmentPostsLoadingMore = false
            }
            return
        }

        switch res {
        case .success(let page, _):
            if !reset {
                guard myRecruitmentPostsNextCursor == expectedCursor,
                      myRecruitmentPostsSnapshotToken == expectedSnapshot else {
                    myRecruitmentPostsLoading = false
                    myRecruitmentPostsLoadingMore = false
                    return
                }
                myRecruitmentPosts = RecruitmentPostContract.mergeUniqueItems(
                    current: myRecruitmentPosts,
                    incoming: page.items
                )
                myRecruitmentPostsSnapshotToken = expectedSnapshot
            } else {
                myRecruitmentPosts = RecruitmentPostContract.mergeUniqueItems(
                    current: [],
                    incoming: page.items
                )
                myRecruitmentPostsSnapshotToken = page.snapshotToken
            }
            myRecruitmentPostsHasMore = page.hasMore
            myRecruitmentPostsNextCursor = page.nextCursor
            myRecruitmentPostsError = nil
            myRecruitmentPostsLoading = false
            myRecruitmentPostsLoadingMore = false

        case .failure(let message, let httpStatus, let errorCode, _):
            if res.isCancelledRequest {
                myRecruitmentPostsLoading = false
                myRecruitmentPostsLoadingMore = false
                return
            }
            let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED" {
                expireSessionAndReturnToLogin()
                return
            }
            if httpStatus == 403 || code == "ACTOR_NOT_AVAILABLE" || code == "RECRUITMENT_POST_ACCESS_DENIED" {
                myRecruitmentPosts = []
                myRecruitmentPostsHasMore = false
                myRecruitmentPostsNextCursor = nil
                myRecruitmentPostsSnapshotToken = nil
                myRecruitmentPostsLoading = false
                myRecruitmentPostsLoadingMore = false
                myRecruitmentPostsError = RecruitmentPostContract.errorMessageForCode(code)
                return
            }
            if code == "RECRUITMENT_POST_SNAPSHOT_INVALID" || code == "SNAPSHOT_EXPIRED" || code == "INVALID_CURSOR" {
                if !isSnapshotInvalidRetry {
                    myRecruitmentPostsLoading = false
                    myRecruitmentPostsLoadingMore = false
                    await loadMyRecruitmentPostsInternal(reset: true, isSnapshotInvalidRetry: true)
                    return
                }
                myRecruitmentPostsLoading = false
                myRecruitmentPostsLoadingMore = false
                myRecruitmentPostsError = RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_UNAVAILABLE")
                return
            }
            myRecruitmentPostsLoading = false
            myRecruitmentPostsLoadingMore = false
            myRecruitmentPostsError = message.isEmpty
                ? RecruitmentPostContract.errorMessageForCode(code)
                : message
        }
    }

    private func resolveManagedRecruitmentActorPhone(from ctx: RecruitmentPostContext) -> String {
        let trimmed = ctx.actorPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? RecruitmentPostContract.defaultSupportHotline : trimmed
    }

    private func resolveManagedRecruitmentProjectDisplayName(projectId: String, context: RecruitmentPostContext?) -> String {
        let cleanId = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        if let matched = context?.managedProjects.first(where: { $0.projectId == cleanId })?.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
           !matched.isEmpty {
            return matched
        }
        return cleanId
    }

    public func selectRecruitmentPostEditorProject(_ newProjectId: String) {
        let oldProjectName = resolveManagedRecruitmentProjectDisplayName(
            projectId: recruitmentPostEditorProjectId,
            context: recruitmentPostContext
        )
        recruitmentPostEditorProjectId = newProjectId
        let newProjectName = resolveManagedRecruitmentProjectDisplayName(
            projectId: newProjectId,
            context: recruitmentPostContext
        )
        let currentCustomer = recruitmentPostEditorDraft.customerName.trimmingCharacters(in: .whitespacesAndNewlines)
        switch recruitmentPostEditorMode {
        case .create:
            if currentCustomer.isEmpty || currentCustomer.caseInsensitiveCompare(oldProjectName) == .orderedSame {
                recruitmentPostEditorDraft.customerName = newProjectName
            }
        case .repost:
            if currentCustomer.isEmpty || currentCustomer.caseInsensitiveCompare(oldProjectName) == .orderedSame {
                recruitmentPostEditorDraft.customerName = newProjectName
            }
        case .edit:
            break
        }
    }

    public func openCreateRecruitmentPostEditor() {
        guard canCreateRecruitmentPost, let ctx = recruitmentPostContext else {
            showBanner("Tài khoản chưa được cấp quyền đăng tin tuyển dụng.", isError: true)
            return
        }
        recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "create")
        recruitmentPostEditorMode = .create
        recruitmentPostEditorProjectId = ctx.managedProjects.first?.projectId ?? ""
        let activeParks = ctx.industrialParks.filter(\.active)
        let preferredPark = activeParks.first ?? ctx.industrialParks.first
        let activeProvinces = ctx.provinces.filter(\.active)
        let preferredProvinceId = preferredPark?.provinceId
            ?? activeProvinces.first?.provinceId
            ?? ctx.provinces.first?.provinceId
            ?? ""
        recruitmentPostEditorProvinceId = preferredProvinceId
        recruitmentPostEditorIndustrialParkId = preferredPark?.industrialParkId ?? ""
        let defaultLaborKey = ctx.laborTypes.first(where: \.active)?.laborTypeKey
            ?? ctx.laborTypes.first?.laborTypeKey
        recruitmentPostEditorDraft = RecruitmentPostContentDraft.empty(
            defaultManagerName: currentUser?.fullName ?? "",
            defaultLaborTypeKey: defaultLaborKey
        )
        recruitmentPostEditorDraft.customerName = resolveManagedRecruitmentProjectDisplayName(
            projectId: recruitmentPostEditorProjectId,
            context: ctx
        )
        if ctx.hasActorPhoneField {
            recruitmentPostEditorDraft.managerPhone = resolveManagedRecruitmentActorPhone(from: ctx)
        }
        recruitmentPostEditorError = nil
        recruitmentPostEditorLoading = false
        recruitmentPostEditorSubmitting = false
        isRecruitmentPostEditorPresented = true
    }

    public func openEditRecruitmentPostEditor(briefId: String) async {
        guard currentUser?.isPartner != true, let token = captureSessionToken() else { return }
        let cleanBriefId = briefId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBriefId.isEmpty else { return }

        recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "edit:\(cleanBriefId)")
        recruitmentPostEditorError = nil
        recruitmentPostEditorLoading = true

        let res = await recruitmentPostService.getRecruitmentPostDetail(briefId: cleanBriefId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        recruitmentPostEditorLoading = false

        switch res {
        case .success(let item, _):
            syncRecruitmentPostItemInLists(item)
            guard item.status == "PUBLISHED" && item.allowedActions.canEdit else {
                showBanner("Tin này hiện không còn quyền chỉnh sửa.", isError: true)
                return
            }
            recruitmentPostEditorMode = .edit(
                briefId: item.briefId,
                expectedVersion: item.version,
                projectName: item.project.displayName,
                industrialParkName: "\(item.industrialPark.displayName) · \(item.province.displayName)"
            )
            recruitmentPostEditorProjectId = item.project.projectId
            recruitmentPostEditorProvinceId = item.province.provinceId
            recruitmentPostEditorIndustrialParkId = item.industrialPark.industrialParkId
            recruitmentPostEditorDraft = RecruitmentPostContentDraft.fromItem(item)
            recruitmentPostEditorSubmitting = false
            closeRecruitmentPostDetail()
            isRecruitmentPostEditorPresented = true
        case .failure(let message, let httpStatus, let errorCode, _):
            let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED" {
                expireSessionAndReturnToLogin()
                return
            }
            if httpStatus == 403 || code == "RECRUITMENT_POST_ACCESS_DENIED" {
                await loadRecruitmentPostContext(force: true)
            }
            closeRecruitmentPostDetail()
            showBanner(message.isEmpty ? RecruitmentPostContract.errorMessageForCode(code) : message, isError: true)
        }
    }

    public func openRepostRecruitmentPostEditor(from item: RecruitmentPostItem) async {
        guard canRepostRecruitmentPost(item) else {
            showBanner("Không thể đăng lại tin thuộc dự án không còn quản lý.", isError: true)
            return
        }
        guard let token = captureSessionToken() else { return }
        recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "create")
        recruitmentPostEditorLoading = true
        let detailRes = await recruitmentPostService.getRecruitmentPostDetail(briefId: item.briefId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        recruitmentPostEditorLoading = false

        let sourceItem: RecruitmentPostItem
        switch detailRes {
        case .success(let fresh, _):
            syncRecruitmentPostItemInLists(fresh)
            guard canRepostRecruitmentPost(fresh) else {
                showBanner("Tin này hiện không đủ điều kiện đăng lại.", isError: true)
                return
            }
            sourceItem = fresh
        case .failure(_, let httpStatus, let errorCode, _):
            let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED" {
                expireSessionAndReturnToLogin()
                return
            }
            if httpStatus == 403 || code == "RECRUITMENT_POST_ACCESS_DENIED" {
                await loadRecruitmentPostContext(force: true)
                closeRecruitmentPostDetail()
                showBanner(RecruitmentPostContract.errorMessageForCode(code), isError: true)
                return
            }
            sourceItem = item
        }

        recruitmentPostEditorMode = .repost(sourceBriefId: sourceItem.briefId)
        recruitmentPostEditorProjectId = sourceItem.project.projectId
        recruitmentPostEditorProvinceId = sourceItem.province.provinceId
        recruitmentPostEditorIndustrialParkId = sourceItem.industrialPark.industrialParkId
        recruitmentPostEditorDraft = RecruitmentPostContentDraft.fromItem(sourceItem)
        if recruitmentPostEditorDraft.customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let fallbackProjName = resolveManagedRecruitmentProjectDisplayName(
                projectId: recruitmentPostEditorProjectId,
                context: recruitmentPostContext
            )
            recruitmentPostEditorDraft.customerName = fallbackProjName.isEmpty ? sourceItem.project.displayName : fallbackProjName
        }
        if let ctx = recruitmentPostContext, ctx.hasActorPhoneField {
            recruitmentPostEditorDraft.managerPhone = resolveManagedRecruitmentActorPhone(from: ctx)
        }
        recruitmentPostEditorError = nil
        recruitmentPostEditorSubmitting = false
        closeRecruitmentPostDetail()
        isRecruitmentPostEditorPresented = true
    }

    public func closeRecruitmentPostEditor() {
        isRecruitmentPostEditorPresented = false
        recruitmentPostEditorError = nil
        recruitmentPostEditorLoading = false
        recruitmentPostEditorSubmitting = false
        recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "create")
        if case .edit(let briefId, _, _, _) = recruitmentPostEditorMode {
            recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "edit:\(briefId)")
        }
    }

    @discardableResult
    public func submitRecruitmentPostEditor() async -> Bool {
        guard !recruitmentPostEditorSubmitting, let token = captureSessionToken() else {
            return false
        }
        recruitmentPostEditorError = nil
        switch recruitmentPostEditorMode {
        case .create, .repost:
            if let ctx = recruitmentPostContext, ctx.hasActorPhoneField {
                recruitmentPostEditorDraft.managerPhone = resolveManagedRecruitmentActorPhone(from: ctx)
            }
            if recruitmentPostEditorDraft.customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                recruitmentPostEditorDraft.customerName = resolveManagedRecruitmentProjectDisplayName(
                    projectId: recruitmentPostEditorProjectId,
                    context: recruitmentPostContext
                )
            }
        case .edit(_, _, let projectName, _):
            if recruitmentPostEditorDraft.customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                recruitmentPostEditorDraft.customerName = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        if let validationError = recruitmentPostEditorDraft.validateLocal() {
            recruitmentPostEditorError = validationError
            return false
        }

        recruitmentPostEditorSubmitting = true
        defer { recruitmentPostEditorSubmitting = false }

        switch recruitmentPostEditorMode {
        case .create, .repost:
            let cleanProjectId = recruitmentPostEditorProjectId.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanParkId = recruitmentPostEditorIndustrialParkId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanProjectId.isEmpty, !cleanParkId.isEmpty else {
                recruitmentPostEditorError = "Vui lòng chọn dự án và khu công nghiệp."
                return false
            }
            let payloadBody = RecruitmentPostContract.buildCreateBody(
                projectId: cleanProjectId,
                industrialParkId: cleanParkId,
                content: recruitmentPostEditorDraft
            )
            let idempotencyKey = resolveRecruitmentMutationIdempotencyKey(
                operation: "create",
                payloadObject: payloadBody
            )
            let res = await recruitmentPostService.createRecruitmentPost(
                projectId: cleanProjectId,
                industrialParkId: cleanParkId,
                content: recruitmentPostEditorDraft,
                idempotencyKey: idempotencyKey
            )
            guard !Task.isCancelled, isSessionValid(token) else { return false }

            switch res {
            case .success(let result, _):
                recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "create")
                syncRecruitmentPostItemInLists(result.post)
                closeRecruitmentPostEditor()
                selectedRecruitmentPostsTab = .mine
                await loadMyRecruitmentPosts(reset: true)
                await loadRecruitmentPosts(reset: true)
                showBanner("Đã đăng tin tuyển dụng mới.")
                return true

            case .failure(let message, let httpStatus, let errorCode, _):
                let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if httpStatus == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED" {
                    expireSessionAndReturnToLogin()
                    return false
                }
                if httpStatus == 403 || code == "RECRUITMENT_POST_ACCESS_DENIED" || code == "ACTOR_NOT_AVAILABLE" {
                    recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "create")
                    await loadRecruitmentPostContext(force: true)
                    recruitmentPostEditorError = RecruitmentPostContract.errorMessageForCode(code)
                    return false
                }
                if httpStatus == 400 || httpStatus == 422 || code == "RECRUITMENT_POST_ACTOR_PHONE_REQUIRED" {
                    recruitmentPostMutationIdempotencyKeys.removeValue(forKey: "create")
                }
                if code == "RECRUITMENT_POST_ACTOR_PHONE_REQUIRED" {
                    recruitmentPostEditorError = RecruitmentPostContract.errorMessageForCode(code)
                } else {
                    recruitmentPostEditorError = message.isEmpty
                        ? RecruitmentPostContract.errorMessageForCode(code)
                        : message
                }
                return false
            }

        case .edit(let briefId, let expectedVersion, _, _):
            let opKey = "edit:\(briefId)"
            let payloadBody = RecruitmentPostContract.buildUpdateBody(
                expectedVersion: expectedVersion,
                content: recruitmentPostEditorDraft
            )
            let idempotencyKey = resolveRecruitmentMutationIdempotencyKey(
                operation: opKey,
                payloadObject: payloadBody
            )
            let res = await recruitmentPostService.updateRecruitmentPost(
                briefId: briefId,
                expectedVersion: expectedVersion,
                content: recruitmentPostEditorDraft,
                idempotencyKey: idempotencyKey
            )
            guard !Task.isCancelled, isSessionValid(token) else { return false }

            switch res {
            case .success(let result, _):
                recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                syncRecruitmentPostItemInLists(result.post)
                closeRecruitmentPostEditor()
                await loadMyRecruitmentPosts(reset: true)
                await loadRecruitmentPosts(reset: true)
                showBanner(result.changed ? "Đã cập nhật tin tuyển dụng." : "Không có thay đổi mới trên tin tuyển dụng.")
                return true

            case .failure(let message, let httpStatus, let errorCode, _):
                let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if httpStatus == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED" {
                    expireSessionAndReturnToLogin()
                    return false
                }
                if code == "RECRUITMENT_POST_STALE" {
                    recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                    let reloadRes = await recruitmentPostService.getRecruitmentPostDetail(briefId: briefId)
                    guard !Task.isCancelled, isSessionValid(token) else { return false }
                    if case .success(let latest, _) = reloadRes {
                        syncRecruitmentPostItemInLists(latest)
                        if latest.status == "WITHDRAWN" {
                            closeRecruitmentPostEditor()
                            showBanner(RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_ALREADY_WITHDRAWN"), isError: true)
                            return false
                        }
                        recruitmentPostEditorMode = .edit(
                            briefId: latest.briefId,
                            expectedVersion: latest.version,
                            projectName: latest.project.displayName,
                            industrialParkName: "\(latest.industrialPark.displayName) · \(latest.province.displayName)"
                        )
                        recruitmentPostEditorDraft = RecruitmentPostContentDraft.fromItem(latest)
                        recruitmentPostEditorError = "Tin đã được cập nhật ở phiên bản v\(latest.version). Đã tải lại nội dung mới nhất — vui lòng kiểm tra trước khi lưu lại."
                    } else {
                        recruitmentPostEditorError = RecruitmentPostContract.errorMessageForCode(code)
                    }
                    return false
                }
                if code == "RECRUITMENT_POST_ALREADY_WITHDRAWN" {
                    recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                    let reloadRes = await recruitmentPostService.getRecruitmentPostDetail(briefId: briefId)
                    if case .success(let latest, _) = reloadRes {
                        syncRecruitmentPostItemInLists(latest)
                    } else {
                        recruitmentPosts.removeAll(where: { $0.briefId == briefId })
                    }
                    closeRecruitmentPostEditor()
                    showBanner(RecruitmentPostContract.errorMessageForCode(code), isError: true)
                    return false
                }
                if httpStatus == 403 || code == "RECRUITMENT_POST_ACCESS_DENIED" || code == "ACTOR_NOT_AVAILABLE" {
                    recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                    await loadRecruitmentPostContext(force: true)
                    recruitmentPostEditorError = RecruitmentPostContract.errorMessageForCode(code)
                    return false
                }
                if httpStatus == 400 || httpStatus == 422 {
                    recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                }
                recruitmentPostEditorError = message.isEmpty
                    ? RecruitmentPostContract.errorMessageForCode(code)
                    : message
                return false
            }
        }
    }

    @discardableResult
    public func withdrawRecruitmentPost(_ item: RecruitmentPostItem) async -> Bool {
        guard item.status == "PUBLISHED",
              item.allowedActions.canWithdraw,
              recruitmentPostWithdrawingBriefId == nil,
              let token = captureSessionToken() else {
            return false
        }

        let opKey = "withdraw:\(item.briefId)"
        let idempotencyKey = resolveRecruitmentMutationIdempotencyKey(
            operation: opKey,
            payloadObject: RecruitmentPostContract.buildWithdrawBody(expectedVersion: item.version)
        )
        recruitmentPostWithdrawingBriefId = item.briefId
        defer {
            if recruitmentPostWithdrawingBriefId == item.briefId {
                recruitmentPostWithdrawingBriefId = nil
            }
        }

        let res = await recruitmentPostService.withdrawRecruitmentPost(
            briefId: item.briefId,
            expectedVersion: item.version,
            idempotencyKey: idempotencyKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }

        switch res {
        case .success(let result, _):
            recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
            syncRecruitmentPostItemInLists(result.post)
            await loadRecruitmentPosts(reset: true)
            showBanner("Đã rút tin tuyển dụng.")
            return true

        case .failure(let message, let httpStatus, let errorCode, _):
            let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED" {
                expireSessionAndReturnToLogin()
                return false
            }
            if code == "RECRUITMENT_POST_STALE" {
                recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                let reloadRes = await recruitmentPostService.getRecruitmentPostDetail(briefId: item.briefId)
                if case .success(let latest, _) = reloadRes {
                    syncRecruitmentPostItemInLists(latest)
                }
                showBanner("Tin đã được cập nhật phiên bản mới, vừa tải lại dữ liệu mới nhất.", isError: true)
                return false
            }
            if code == "RECRUITMENT_POST_ALREADY_WITHDRAWN" {
                recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                let reloadRes = await recruitmentPostService.getRecruitmentPostDetail(briefId: item.briefId)
                if case .success(let latest, _) = reloadRes {
                    syncRecruitmentPostItemInLists(latest)
                } else {
                    recruitmentPosts.removeAll(where: { $0.briefId == item.briefId })
                }
                showBanner(RecruitmentPostContract.errorMessageForCode(code), isError: true)
                return false
            }
            if httpStatus == 403 || code == "RECRUITMENT_POST_ACCESS_DENIED" || code == "ACTOR_NOT_AVAILABLE" {
                recruitmentPostMutationIdempotencyKeys.removeValue(forKey: opKey)
                await loadRecruitmentPostContext(force: true)
                showBanner(RecruitmentPostContract.errorMessageForCode(code), isError: true)
                return false
            }
            showBanner(message.isEmpty ? RecruitmentPostContract.errorMessageForCode(code) : message, isError: true)
            return false
        }
    }

    // MARK: - Public Jobs Portal & Quick Apply (`https://vieclammienbac.com.vn` — PR #63)

    public func loadPublicJobs(reset: Bool = true) async {
        let targetPage: Int
        if reset {
            targetPage = 1
            publicJobsFetchGeneration &+= 1
            publicJobsQuery.page = 1
            isLoadingPublicJobs = true
            isLoadingMorePublicJobs = false
            publicJobsError = nil
        } else {
            guard !isLoadingPublicJobs,
                  !isLoadingMorePublicJobs,
                  let currentPagination = publicJobsPagination,
                  currentPagination.hasMore else {
                return
            }
            targetPage = max(1, currentPagination.page + 1)
            publicJobsFetchGeneration &+= 1
            isLoadingMorePublicJobs = true
            publicJobsError = nil
        }

        let expectedGen = publicJobsFetchGeneration
        var requestQuery = publicJobsQuery
        requestQuery.page = targetPage

        do {
            let result = try await publicJobsService.fetchJobs(query: requestQuery)
            guard !Task.isCancelled, publicJobsFetchGeneration == expectedGen else {
                return
            }
            if reset {
                publicJobs = Self.mergeUniquePublicJobs(current: [], incoming: result.items)
            } else {
                publicJobs = Self.mergeUniquePublicJobs(current: publicJobs, incoming: result.items)
            }
            publicJobsPagination = result.pagination
            publicJobsFacets = result.facets
            publicJobsQuery.page = result.pagination.page
            publicJobsError = nil
            isLoadingPublicJobs = false
            isLoadingMorePublicJobs = false
        } catch {
            let isCancelled = (error is CancellationError) || ((error as? URLError)?.code == .cancelled)
            guard publicJobsFetchGeneration == expectedGen else { return }
            isLoadingPublicJobs = false
            isLoadingMorePublicJobs = false
            if !isCancelled {
                publicJobsError = (error as? PublicQuickApplyError)?.messageVi
                    ?? "Không thể tải danh sách việc làm lúc này. Vui lòng thử lại."
            }
        }
    }

    public func loadMorePublicJobs() async {
        await loadPublicJobs(reset: false)
    }

    public func clearPublicJobsFilters() async {
        let preservedPageSize = publicJobsQuery.pageSize
        publicJobsQuery = PublicJobsQuery(pageSize: preservedPageSize)
        await loadPublicJobs(reset: true)
    }

    public func openPublicJobDetail(slug: String) async {
        let cleanSlug = slug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSlug.isEmpty else { return }

        publicJobDetailFetchGeneration &+= 1
        let expectedGen = publicJobDetailFetchGeneration
        selectedPublicJobSlug = cleanSlug
        selectedPublicJobDetail = nil
        publicJobDetailError = nil
        isLoadingPublicJobDetail = true

        do {
            let detail = try await publicJobsService.fetchJobDetail(slug: cleanSlug)
            guard !Task.isCancelled,
                  publicJobDetailFetchGeneration == expectedGen,
                  selectedPublicJobSlug == cleanSlug else {
                return
            }
            selectedPublicJobDetail = detail
            selectedPublicJobSlug = detail.canonicalSlug
            publicJobDetailError = nil
            isLoadingPublicJobDetail = false
        } catch {
            let isCancelled = (error is CancellationError) || ((error as? URLError)?.code == .cancelled)
            guard publicJobDetailFetchGeneration == expectedGen else { return }
            isLoadingPublicJobDetail = false
            if !isCancelled {
                publicJobDetailError = (error as? PublicQuickApplyError)?.messageVi
                    ?? "Không thể tải chi tiết tin tuyển dụng lúc này. Vui lòng thử lại."
            }
        }
    }

    public func closePublicJobDetail() {
        publicJobDetailFetchGeneration &+= 1
        selectedPublicJobSlug = nil
        selectedPublicJobDetail = nil
        isLoadingPublicJobDetail = false
        publicJobDetailError = nil
    }

    public func openQuickApply(for job: PublicJobItem) {
        quickApplySubmitGeneration &+= 1
        quickApplyIdempotencyTracker.resetForNewSession()
        quickApplyTargetJob = job
        isSubmittingQuickApply = false
        quickApplyErrorMessage = nil
        quickApplyFieldError = nil
        quickApplyResult = nil
    }

    public func closeQuickApply() {
        quickApplySubmitGeneration &+= 1
        quickApplyTargetJob = nil
        isSubmittingQuickApply = false
        quickApplyErrorMessage = nil
        quickApplyFieldError = nil
        quickApplyResult = nil
        quickApplyIdempotencyTracker.resetForNewSession()
    }

    public func resolvedQuickApplyIdempotencyKeyForCurrentDraft() -> String {
        let targetSlug = quickApplyTargetJob?.publicSlug ?? selectedPublicJobSlug ?? ""
        return quickApplyIdempotencyTracker.resolveKey(
            forSlug: targetSlug,
            name: quickApplyApplicantName,
            phone: quickApplyApplicantPhone
        )
    }

    public func submitQuickApply() async {
        guard let targetJob = quickApplyTargetJob, !isSubmittingQuickApply else {
            return
        }

        quickApplyErrorMessage = nil
        quickApplyFieldError = nil

        guard let normalizedName = PublicQuickApplyContract.normalizeApplicantName(quickApplyApplicantName) else {
            quickApplyFieldError = "applicant_name"
            quickApplyErrorMessage = "Vui lòng nhập họ và tên hợp lệ (từ 2 đến 120 ký tự)."
            return
        }
        guard let normalizedPhone = PublicQuickApplyContract.normalizeVietnamPhone(quickApplyApplicantPhone) else {
            quickApplyFieldError = "applicant_phone"
            quickApplyErrorMessage = "Số điện thoại Việt Nam chưa hợp lệ (hỗ trợ đầu số 0 hoặc +84)."
            return
        }

        let idempotencyKey = resolvedQuickApplyIdempotencyKeyForCurrentDraft()
        quickApplySubmitGeneration &+= 1
        let expectedGen = quickApplySubmitGeneration
        let targetSlug = targetJob.publicSlug

        isSubmittingQuickApply = true
        quickApplyResult = nil

        do {
            let response = try await publicJobsService.submitQuickApply(
                slug: targetSlug,
                applicantName: normalizedName,
                applicantPhone: normalizedPhone,
                idempotencyKey: idempotencyKey
            )
            guard !Task.isCancelled,
                  quickApplySubmitGeneration == expectedGen,
                  quickApplyTargetJob?.publicSlug == targetSlug else {
                return
            }
            quickApplyResult = response
            quickApplyErrorMessage = nil
            quickApplyFieldError = nil
            isSubmittingQuickApply = false
        } catch {
            let isCancelled = (error is CancellationError) || ((error as? URLError)?.code == .cancelled)
            guard quickApplySubmitGeneration == expectedGen else { return }
            isSubmittingQuickApply = false
            if !isCancelled {
                if let applyError = error as? PublicQuickApplyError {
                    quickApplyFieldError = applyError.field
                    quickApplyErrorMessage = applyError.messageVi
                } else {
                    quickApplyFieldError = nil
                    quickApplyErrorMessage = "Không thể gửi hồ sơ ứng tuyển lúc này. Vui lòng thử lại."
                }
            }
        }
    }

    private static func mergeUniquePublicJobs(
        current: [PublicJobItem],
        incoming: [PublicJobItem]
    ) -> [PublicJobItem] {
        var result: [PublicJobItem] = []
        var indexBySlug: [String: Int] = [:]
        for item in current {
            indexBySlug[item.publicSlug] = result.count
            result.append(item)
        }
        for item in incoming {
            if let existingIdx = indexBySlug[item.publicSlug] {
                result[existingIdx] = item
            } else {
                indexBySlug[item.publicSlug] = result.count
                result.append(item)
            }
        }
        return result
    }

    // MARK: - Partner Vendor Finance Ledger ("Sổ công nợ" — BI PR #65)

    private func cancelAllPartnerFinanceTasks() {
        partnerFinanceOverviewTask?.cancel()
        partnerFinanceOverviewTask = nil
        partnerFinanceOverviewGeneration &+= 1
        isLoadingPartnerFinanceOverview = false

        partnerFinanceTransactionsTask?.cancel()
        partnerFinanceTransactionsTask = nil
        partnerFinanceTransactionsGeneration &+= 1
        isLoadingPartnerFinanceTransactions = false

        partnerFinanceMonthlyTask?.cancel()
        partnerFinanceMonthlyTask = nil
        partnerFinanceMonthlyGeneration &+= 1
        isLoadingPartnerFinanceMonthly = false
    }

    public func resetPartnerFinanceState() {
        cancelAllPartnerFinanceTasks()
        selectedPartnerFinanceSubTab = .overview
        partnerFinanceProjectId = nil
        partnerFinanceContractType = .all
        partnerFinanceTransactionMonth = nil
        partnerFinanceTransactionCategory = .all
        partnerFinanceTransactionPage = 1
        partnerFinanceTransactionPageSize = PartnerFinanceContract.defaultPageSize
        partnerFinanceMonthlyMonth = PartnerFinanceContract.currentHcmYearMonth()
        partnerFinanceAvailableProjects = []

        partnerFinanceOverview = nil
        isLoadingPartnerFinanceOverview = false
        partnerFinanceOverviewError = nil
        partnerFinanceOverviewErrorKind = nil
        hasLoadedPartnerFinanceOverview = false

        partnerFinanceTransactionsPage = nil
        isLoadingPartnerFinanceTransactions = false
        partnerFinanceTransactionsError = nil
        partnerFinanceTransactionsErrorKind = nil
        hasLoadedPartnerFinanceTransactions = false

        partnerFinanceMonthlyReport = nil
        isLoadingPartnerFinanceMonthly = false
        partnerFinanceMonthlyError = nil
        partnerFinanceMonthlyErrorKind = nil
        hasLoadedPartnerFinanceMonthly = false
    }

    public func selectPartnerFinanceSubTab(_ tab: PartnerFinanceSubTab) {
        selectedPartnerFinanceSubTab = tab
        guard canAccessPartnerFinance else { return }
        Task { @MainActor [weak self] in
            await self?.loadActivePartnerFinanceSubTabIfNeeded(force: false)
        }
    }

    public func loadActivePartnerFinanceSubTabIfNeeded(force: Bool = false) async {
        guard canAccessPartnerFinance else { return }
        switch selectedPartnerFinanceSubTab {
        case .overview:
            await loadPartnerFinanceOverview(force: force)
        case .transactions:
            await loadPartnerFinanceTransactions(page: nil, force: force)
        case .monthly:
            await loadPartnerFinanceMonthlyReport(force: force)
        }
    }

    public func loadPartnerFinanceOverview(force: Bool = false) async {
        guard canAccessPartnerFinance, let token = captureSessionToken() else {
            return
        }
        if !force {
            if isLoadingPartnerFinanceOverview, let existing = partnerFinanceOverviewTask {
                await existing.value
                return
            }
            if hasLoadedPartnerFinanceOverview && partnerFinanceOverview != nil && partnerFinanceOverviewError == nil {
                return
            }
        }

        partnerFinanceOverviewTask?.cancel()
        partnerFinanceOverviewGeneration &+= 1
        let expectedGen = partnerFinanceOverviewGeneration
        let reqProjectId = partnerFinanceProjectId
        let reqContractType = partnerFinanceContractType

        isLoadingPartnerFinanceOverview = true
        partnerFinanceOverviewError = nil
        partnerFinanceOverviewErrorKind = nil

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await self.partnerFinanceService.fetchOverview(
                projectId: reqProjectId,
                contractType: reqContractType
            )
            guard !Task.isCancelled,
                  self.partnerFinanceOverviewGeneration == expectedGen,
                  self.isSessionValid(token),
                  self.canAccessPartnerFinance else {
                return
            }

            self.isLoadingPartnerFinanceOverview = false

            switch result {
            case .success(let overview, _):
                self.partnerFinanceOverview = overview
                self.partnerFinanceAvailableProjects = overview.availableProjects
                self.partnerFinanceOverviewError = nil
                self.partnerFinanceOverviewErrorKind = nil
                self.hasLoadedPartnerFinanceOverview = true
            case .failure(let message, let httpStatus, let errorCode, _):
                if result.isCancelledRequest { return }
                let classified = PartnerFinanceContract.classifyError(
                    statusCode: httpStatus,
                    errorCode: errorCode,
                    fallbackMessage: message
                )
                if classified.kind == .unauthorized {
                    self.handlePartnerFinanceUnauthorized()
                    return
                }
                self.partnerFinanceOverview = nil
                self.partnerFinanceOverviewError = classified.message
                self.partnerFinanceOverviewErrorKind = classified.kind
                self.hasLoadedPartnerFinanceOverview = false
            }
        }
        partnerFinanceOverviewTask = task
        await task.value
        if partnerFinanceOverviewGeneration == expectedGen {
            partnerFinanceOverviewTask = nil
        }
    }

    public func loadPartnerFinanceTransactions(page: Int? = nil, force: Bool = false) async {
        guard canAccessPartnerFinance, let token = captureSessionToken() else {
            return
        }
        var shouldForce = force
        if let requestedPage = page {
            let safePage = max(1, requestedPage)
            if safePage != partnerFinanceTransactionPage {
                partnerFinanceTransactionPage = safePage
                shouldForce = true
            }
        }
        if !shouldForce {
            if isLoadingPartnerFinanceTransactions, let existing = partnerFinanceTransactionsTask {
                await existing.value
                return
            }
            if hasLoadedPartnerFinanceTransactions
                && partnerFinanceTransactionsPage != nil
                && partnerFinanceTransactionsError == nil {
                return
            }
        }

        partnerFinanceTransactionsTask?.cancel()
        partnerFinanceTransactionsGeneration &+= 1
        let expectedGen = partnerFinanceTransactionsGeneration
        let reqProjectId = partnerFinanceProjectId
        let reqContractType = partnerFinanceContractType
        let reqMonth = partnerFinanceTransactionMonth
        let reqCategory = partnerFinanceTransactionCategory
        let reqPage = max(1, partnerFinanceTransactionPage)
        let reqPageSize = min(max(partnerFinanceTransactionPageSize, 1), PartnerFinanceContract.maxPageSize)

        isLoadingPartnerFinanceTransactions = true
        partnerFinanceTransactionsError = nil
        partnerFinanceTransactionsErrorKind = nil

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await self.partnerFinanceService.fetchTransactions(
                projectId: reqProjectId,
                contractType: reqContractType,
                month: reqMonth,
                category: reqCategory,
                page: reqPage,
                pageSize: reqPageSize
            )
            guard !Task.isCancelled,
                  self.partnerFinanceTransactionsGeneration == expectedGen,
                  self.isSessionValid(token),
                  self.canAccessPartnerFinance else {
                return
            }

            self.isLoadingPartnerFinanceTransactions = false

            switch result {
            case .success(let pageResult, _):
                self.partnerFinanceTransactionsPage = pageResult
                self.partnerFinanceTransactionPage = max(1, pageResult.pagination.page)
                self.partnerFinanceTransactionsError = nil
                self.partnerFinanceTransactionsErrorKind = nil
                self.hasLoadedPartnerFinanceTransactions = true
            case .failure(let message, let httpStatus, let errorCode, _):
                if result.isCancelledRequest { return }
                let classified = PartnerFinanceContract.classifyError(
                    statusCode: httpStatus,
                    errorCode: errorCode,
                    fallbackMessage: message
                )
                if classified.kind == .unauthorized {
                    self.handlePartnerFinanceUnauthorized()
                    return
                }
                self.partnerFinanceTransactionsPage = nil
                self.partnerFinanceTransactionsError = classified.message
                self.partnerFinanceTransactionsErrorKind = classified.kind
                self.hasLoadedPartnerFinanceTransactions = false
            }
        }
        partnerFinanceTransactionsTask = task
        await task.value
        if partnerFinanceTransactionsGeneration == expectedGen {
            partnerFinanceTransactionsTask = nil
        }
    }

    public func loadPartnerFinanceMonthlyReport(force: Bool = false) async {
        guard canAccessPartnerFinance, let token = captureSessionToken() else {
            return
        }
        if !force {
            if isLoadingPartnerFinanceMonthly, let existing = partnerFinanceMonthlyTask {
                await existing.value
                return
            }
            if hasLoadedPartnerFinanceMonthly
                && partnerFinanceMonthlyReport != nil
                && partnerFinanceMonthlyError == nil {
                return
            }
        }

        partnerFinanceMonthlyTask?.cancel()
        partnerFinanceMonthlyGeneration &+= 1
        let expectedGen = partnerFinanceMonthlyGeneration
        let reqMonth = PartnerFinanceContract.isValidYearMonth(partnerFinanceMonthlyMonth)
            ? partnerFinanceMonthlyMonth
            : PartnerFinanceContract.currentHcmYearMonth()
        let reqProjectId = partnerFinanceProjectId
        let reqContractType = partnerFinanceContractType

        isLoadingPartnerFinanceMonthly = true
        partnerFinanceMonthlyError = nil
        partnerFinanceMonthlyErrorKind = nil

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await self.partnerFinanceService.fetchMonthlyReport(
                month: reqMonth,
                projectId: reqProjectId,
                contractType: reqContractType
            )
            guard !Task.isCancelled,
                  self.partnerFinanceMonthlyGeneration == expectedGen,
                  self.isSessionValid(token),
                  self.canAccessPartnerFinance else {
                return
            }

            self.isLoadingPartnerFinanceMonthly = false

            switch result {
            case .success(let report, _):
                self.partnerFinanceMonthlyReport = report
                self.partnerFinanceMonthlyError = nil
                self.partnerFinanceMonthlyErrorKind = nil
                self.hasLoadedPartnerFinanceMonthly = true
            case .failure(let message, let httpStatus, let errorCode, _):
                if result.isCancelledRequest { return }
                let classified = PartnerFinanceContract.classifyError(
                    statusCode: httpStatus,
                    errorCode: errorCode,
                    fallbackMessage: message
                )
                if classified.kind == .unauthorized {
                    self.handlePartnerFinanceUnauthorized()
                    return
                }
                self.partnerFinanceMonthlyReport = nil
                self.partnerFinanceMonthlyError = classified.message
                self.partnerFinanceMonthlyErrorKind = classified.kind
                self.hasLoadedPartnerFinanceMonthly = false
            }
        }
        partnerFinanceMonthlyTask = task
        await task.value
        if partnerFinanceMonthlyGeneration == expectedGen {
            partnerFinanceMonthlyTask = nil
        }
    }

    public func setPartnerFinanceProjectFilter(_ projectId: String?) async {
        let trimmed = projectId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty == false) ? trimmed : nil
        cancelAllPartnerFinanceTasks()
        partnerFinanceProjectId = normalized
        partnerFinanceTransactionPage = 1
        hasLoadedPartnerFinanceOverview = false
        hasLoadedPartnerFinanceTransactions = false
        hasLoadedPartnerFinanceMonthly = false
        await loadActivePartnerFinanceSubTabIfNeeded(force: true)
    }

    public func setPartnerFinanceContractTypeFilter(_ contractType: PartnerFinanceContractTypeFilter) async {
        cancelAllPartnerFinanceTasks()
        partnerFinanceContractType = contractType
        partnerFinanceTransactionPage = 1
        hasLoadedPartnerFinanceOverview = false
        hasLoadedPartnerFinanceTransactions = false
        hasLoadedPartnerFinanceMonthly = false
        await loadActivePartnerFinanceSubTabIfNeeded(force: true)
    }

    public func setPartnerFinanceTransactionMonth(_ month: String?) async {
        let trimmed = month?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let normalized: String? = PartnerFinanceContract.isValidYearMonth(trimmed) ? trimmed : nil
        partnerFinanceTransactionsTask?.cancel()
        partnerFinanceTransactionsTask = nil
        partnerFinanceTransactionsGeneration &+= 1
        isLoadingPartnerFinanceTransactions = false
        partnerFinanceTransactionMonth = normalized
        partnerFinanceTransactionPage = 1
        hasLoadedPartnerFinanceTransactions = false
        if selectedPartnerFinanceSubTab == .transactions {
            await loadPartnerFinanceTransactions(page: 1, force: true)
        }
    }

    public func setPartnerFinanceTransactionCategory(_ category: PartnerFinanceTransactionCategoryFilter) async {
        partnerFinanceTransactionsTask?.cancel()
        partnerFinanceTransactionsTask = nil
        partnerFinanceTransactionsGeneration &+= 1
        isLoadingPartnerFinanceTransactions = false
        partnerFinanceTransactionCategory = category
        partnerFinanceTransactionPage = 1
        hasLoadedPartnerFinanceTransactions = false
        if selectedPartnerFinanceSubTab == .transactions {
            await loadPartnerFinanceTransactions(page: 1, force: true)
        }
    }

    public func setPartnerFinanceMonthlyMonth(_ month: String) async {
        let trimmed = month.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = PartnerFinanceContract.isValidYearMonth(trimmed)
            ? trimmed
            : PartnerFinanceContract.currentHcmYearMonth()
        partnerFinanceMonthlyTask?.cancel()
        partnerFinanceMonthlyTask = nil
        partnerFinanceMonthlyGeneration &+= 1
        isLoadingPartnerFinanceMonthly = false
        partnerFinanceMonthlyMonth = resolved
        partnerFinanceTransactionPage = 1
        hasLoadedPartnerFinanceMonthly = false
        if selectedPartnerFinanceSubTab == .monthly {
            await loadPartnerFinanceMonthlyReport(force: true)
        }
    }

    public static func validateChangePasswordInputs(
        currentPassword: String,
        newPassword: String,
        confirmPassword: String
    ) -> String? {
        if currentPassword.isEmpty {
            return "Vui lòng nhập mật khẩu hiện tại."
        }
        if newPassword.count < 8 {
            return "Mật khẩu mới phải có ít nhất 8 ký tự."
        }
        if newPassword == currentPassword {
            return "Mật khẩu mới phải khác mật khẩu hiện tại."
        }
        if newPassword != confirmPassword {
            return "Xác nhận mật khẩu mới không khớp."
        }
        return nil
    }

    @MainActor
    public func submitChangePassword(
        currentPassword: String,
        newPassword: String,
        confirmPassword: String
    ) async -> ChangePasswordOutcome {
        guard !isChangingPassword else {
            return .failure("Đang xử lý đổi mật khẩu.", code: "IN_FLIGHT")
        }
        if let validationMsg = Self.validateChangePasswordInputs(
            currentPassword: currentPassword,
            newPassword: newPassword,
            confirmPassword: confirmPassword
        ) {
            return .validationError(validationMsg)
        }

        isChangingPassword = true
        defer { isChangingPassword = false }

        let body: [String: Any] = [
            "currentPassword": currentPassword,
            "newPassword": newPassword,
            "confirmPassword": confirmPassword
        ]
        let response = await repository.httpClient.request(
            method: "POST",
            path: "/api/auth/change-password",
            jsonBody: body
        )

        if response.isSuccess {
            let refreshed = await repository.fetchCurrentUser()
            if case .success(let updatedUser, _) = refreshed {
                if updatedUser.isPartner {
                    await rejectPartnerAccountAndClearSession()
                    return .sessionExpired
                }
                currentUser = updatedUser
            }
            return .success
        }

        let code = response.errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if handlePartnerClosureForbiddenIfNeeded(httpStatus: response.statusCode, errorCode: code) {
            return .sessionExpired
        }
        if response.statusCode == 401 {
            if code == "AUTH_INVALID_CURRENT_PASSWORD" {
                return .invalidCurrentPassword("Mật khẩu hiện tại không đúng.")
            }
            expireSessionAndReturnToLogin()
            return .sessionExpired
        }

        switch code {
        case "AUTH_PASSWORD_TOO_WEAK":
            return .failure("Mật khẩu mới chưa đủ mạnh hoặc không được phép sử dụng.", code: code)
        case "CSRF_REJECTED":
            return .failure("Yêu cầu không hợp lệ từ nguồn hiện tại.", code: code)
        default:
            let msg = (response.errorMessage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return .failure(msg.isEmpty ? "Đổi mật khẩu thất bại. Vui lòng thử lại." : msg, code: code)
        }
    }

    private func handlePartnerFinanceUnauthorized() {
        expireSessionAndReturnToLogin()
    }

    private func expireSessionAndReturnToLogin() {
        serverCrmUnreadBadgeCount = nil
        isUnfilteredFullCrmInboxLoaded = false
        lastPushUnregisterTask = pushNotificationManager.prepareAndFireUnregisterBeforeCredentialReset(clearBadge: true)
        sessionGeneration &+= 1
        cancelAllSessionTasks()
        resetPartnerFinanceState()
        repository.httpClient.cookieStore.clearAll()
        partnerFinanceService.httpClient.cookieStore.clearAll()
        notificationService.stopSseStream()
        attendanceOutboxService.stopNetworkAutoFlush()
        isAuthenticated = false
        currentUser = nil
        hasExplicitDestinationOverride = false
        currentDestination = .attendance
        selectedPartnerTab = .recruitment
        selectedPartnerAccountSubSection = nil
        selectedPartnerPublicJobId = nil
        isHrpChangePasswordSheetPresented = false
        loginErrorMessage = "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại."
        resetSessionScopedState(clearDraftRows: false)
        syncBulletinAppBadge()
    }

    // MARK: - Home, Card 0 Personal Profile, Smart Quick-Launch & Temporary Loan Decisions (v1.1.7)

    public func setOverviewDisplayMode(_ mode: OverviewDisplayMode) {
        overviewDisplayMode = mode
        if mode == .deepReporting {
            if isAuthenticated && !hasLoadedDashboardInSession && !isLoadingDashboard {
                isLoadingDashboard = true
                Task { await loadDashboardData(includeCccdTabs: false) }
            }
        } else if mode == .mySpace {
            if isAuthenticated && homeSummary == nil && !homeLoading && !isHomeSummaryUnavailable {
                Task { await loadHomeSummary() }
            }
        }
    }

    public func loadHomeSummary(fresh: Bool = false) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else {
            return
        }
        await runDeduplicatedSessionTask(key: "home_summary:\(fresh)") { [weak self] innerToken in
            guard let self, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            self.homeLoading = true
            self.homeError = nil
            defer {
                if self.isSessionValid(innerToken) {
                    self.homeLoading = false
                }
            }
            let res = await self.homeService.fetchHomeSummary(fresh: fresh)
            guard !Task.isCancelled, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            switch res {
            case .success(let payload, _):
                self.isHomeSummaryUnavailable = false
                self.homeSummary = payload
                self.homeError = nil
                if !payload.actor.displayName.isEmpty {
                    self.applyResolvedCurrentUserFullNameIfNeeded(payload.actor.displayName)
                }
                self.refreshHomeQuickLaunch()
            case .failure(let message, let httpStatus, let errorCode, _):
                guard !res.isCancelledRequest else { return }
                if self.handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                    return
                }
                if httpStatus == 401 {
                    self.expireSessionAndReturnToLogin()
                    return
                }
                let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let isNotFound = self.homeService.homeSummaryUnavailableForHost
                    || (httpStatus == 404 && (codeUpper.isEmpty || codeUpper == "NOT_FOUND"))
                if isNotFound {
                    self.isHomeSummaryUnavailable = true
                    self.homeError = nil
                    self.overviewDisplayMode = .deepReporting
                    if self.currentDestination == .dashboard
                        && !self.hasLoadedDashboardInSession
                        && !self.isLoadingDashboard {
                        self.isLoadingDashboard = true
                        await self.loadDashboardData(includeCccdTabs: false)
                    }
                    return
                }
                self.homeError = message
            }
        }
    }

    public func openHrpProfileSheet(startInEditMode: Bool = false) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else {
            return
        }
        hrpProfileStartInEditMode = startInEditMode
        hrpProfileSaveError = nil
        isHrpProfileSheetPresented = true
        hrpProfileLoading = true
        hrpProfileError = nil
        let res = await homeService.fetchMyHrpProfileWithBannerFallback(
            banner: homeSummary?.profileBanner,
            actor: homeSummary?.actor,
            user: currentUser
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        hrpProfileLoading = false
        switch res {
        case .success(let profile, _):
            hrpProfile = profile
            hrpProfileError = nil
            if !profile.displayName.isEmpty {
                applyResolvedCurrentUserFullNameIfNeeded(profile.displayName)
            }
        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            if httpStatus == 401 {
                expireSessionAndReturnToLogin()
                return
            }
            hrpProfileError = message
        }
    }

    public func closeHrpProfileSheet() {
        isHrpProfileSheetPresented = false
        hrpProfileStartInEditMode = false
        hrpProfileSaveError = nil
    }

    @discardableResult
    public func saveHrpProfileSelfEdit(
        phone: String?,
        contactEmail: String?,
        address: String?,
        jobTitle: String?,
        reason: String? = nil
    ) async -> Bool {
        guard !hrpProfileSaving else { return false }
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else {
            return false
        }
        guard let currentProfile = hrpProfile,
              currentProfile.canEditFields,
              !currentProfile.readOnly,
              let person = currentProfile.person,
              !person.personId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            hrpProfileSaveError = "Tài khoản hiện tại chỉ có quyền xem hồ sơ."
            return false
        }
        if let validationErr = HomeService.validateHrpProfileSelfEditInput(
            phone: phone,
            contactEmail: contactEmail,
            address: address,
            jobTitle: jobTitle
        ) {
            hrpProfileSaveError = validationErr
            return false
        }

        let cleanPhone = (phone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = (contactEmail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAddress = (address ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanJobTitle = (jobTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReason = (reason ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanReason = trimmedReason.isEmpty ? HomeService.defaultSelfEditReason : trimmedReason

        let fingerprint = [
            person.personId,
            String(person.version),
            cleanPhone,
            cleanEmail,
            cleanAddress,
            cleanJobTitle,
            cleanReason
        ].joined(separator: "|")
        if hrpProfileSelfEditFingerprint != fingerprint || hrpProfileSelfEditIdempotencyKey == nil {
            hrpProfileSelfEditFingerprint = fingerprint
            hrpProfileSelfEditIdempotencyKey = UUID().uuidString.lowercased()
        }
        let idempotencyKey = hrpProfileSelfEditIdempotencyKey ?? UUID().uuidString.lowercased()

        hrpProfileSaving = true
        hrpProfileSaveError = nil
        defer {
            if isSessionValid(token) {
                hrpProfileSaving = false
            }
        }

        let res = await homeService.patchHrpProfileFields(
            personId: person.personId,
            expectedVersion: person.version,
            phone: cleanPhone.isEmpty ? nil : cleanPhone,
            contactEmail: cleanEmail.isEmpty ? nil : cleanEmail,
            address: cleanAddress.isEmpty ? nil : cleanAddress,
            jobTitle: cleanJobTitle.isEmpty ? nil : cleanJobTitle,
            reason: cleanReason,
            idempotencyKey: idempotencyKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }

        switch res {
        case .success(let result, _):
            hrpProfileSelfEditIdempotencyKey = nil
            hrpProfileSelfEditFingerprint = nil
            let updatedProfile = (hrpProfile ?? currentProfile).applyingPatch(result)
            hrpProfile = updatedProfile
            homeSummary = homeSummary?.updatingProfileBanner(
                jobTitle: result.jobTitle,
                missingFields: updatedProfile.missingFields
            )
            hrpProfileStartInEditMode = false
            hrpProfileSaveError = nil
            showBanner("Đã cập nhật thông tin cá nhân.")
            return true

        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return false }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return false
            }
            if httpStatus == 401 {
                expireSessionAndReturnToLogin()
                return false
            }
            let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 409 || codeUpper == "VERSION_CONFLICT" {
                hrpProfileSelfEditIdempotencyKey = nil
                hrpProfileSelfEditFingerprint = nil
                hrpProfileSaveError = message
                let refreshRes = await homeService.fetchMyHrpProfileWithBannerFallback(
                    banner: homeSummary?.profileBanner,
                    actor: homeSummary?.actor,
                    user: currentUser
                )
                guard !Task.isCancelled, isSessionValid(token) else { return false }
                if case .success(let refreshed, _) = refreshRes {
                    hrpProfile = refreshed
                    homeSummary = homeSummary?.updatingProfileBanner(
                        jobTitle: refreshed.person?.jobTitle,
                        missingFields: refreshed.missingFields
                    )
                }
                return false
            }
            hrpProfileSaveError = message
            return false
        }
    }

    private func makeHomeQuickLaunchStore() -> HomeQuickLaunchStore? {
        guard let userId = currentUser?.id.trimmingCharacters(in: .whitespacesAndNewlines),
              !userId.isEmpty,
              currentUser?.isPartner != true else {
            return nil
        }
        return HomeQuickLaunchStore(appUserId: userId, userDefaults: draftStoreDefaults)
    }

    public func refreshHomeQuickLaunch() {
        guard let store = makeHomeQuickLaunchStore(), let summary = homeSummary else {
            homeQuickLaunchSlots = []
            homePinnedQuickLaunchIds = []
            return
        }
        let allowedIds = Set(
            HomeQuickLaunchStore.filterZeroLeakEntries(capabilities: summary.capabilities).map(\.entryId)
        )
        homeQuickLaunchSlots = store.resolvedSlots(
            capabilities: summary.capabilities,
            activeCardIds: summary.activeQuickLaunchCardIds()
        )
        homePinnedQuickLaunchIds = Set(store.pinnedIds(allowedIds: allowedIds))
    }

    @discardableResult
    public func toggleHomeQuickLaunchPin(_ entryId: String) -> Bool {
        guard let store = makeHomeQuickLaunchStore(), let summary = homeSummary else {
            return false
        }
        let allowedIds = Set(
            HomeQuickLaunchStore.filterZeroLeakEntries(capabilities: summary.capabilities).map(\.entryId)
        )
        let wasPinned = homePinnedQuickLaunchIds.contains(entryId)
        let changed = store.togglePin(id: entryId, allowedIds: allowedIds)
        refreshHomeQuickLaunch()
        if !changed && !wasPinned && homePinnedQuickLaunchIds.count >= HomeQuickLaunchStore.maxPinnedItems {
            showBanner("Chỉ có thể ghim tối đa \(HomeQuickLaunchStore.maxPinnedItems) lối tắt.", isError: false)
        }
        return changed
    }

    public func executeHomeQuickLaunch(_ slot: HomeQuickLaunchSlot) {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        if let store = makeHomeQuickLaunchStore() {
            store.recordLaunch(id: slot.entryId)
            refreshHomeQuickLaunch()
        }
        switch slot.routeKind {
        case .bulletinSheet:
            isBulletinSheetPresented = true
        case .myAssetsSheet:
            Task { await openMyAssetsSheet() }
        case .web(let relativePath):
            openWebPath(relativePath)
        case .native(let destination, let subTab):
            switch destination {
            case .dashboard:
                if subTab == "reporting" {
                    overviewDisplayMode = .deepReporting
                }
                navigateTo(.dashboard)
            case .crm:
                if subTab == "disputes" || subTab == "manage" {
                    crmSelectedSubTab = .manage
                    navigateTo(.crm)
                } else if subTab == "inbox" {
                    openNativeCrmInbox()
                } else {
                    crmSelectedSubTab = .profiles
                    navigateTo(.crm)
                }
            case .workers:
                if subTab == "cccd_review" {
                    overviewDisplayMode = .deepReporting
                    navigateTo(.dashboard)
                    Task { await loadCccdReviewItems() }
                } else if subTab == "salary_advances" {
                    if !visibleWorkerTabs.isEmpty {
                        navigateTo(.workers)
                    }
                    Task { await openSalaryAdvanceSheet() }
                } else {
                    navigateTo(.workers)
                }
            case .attendance:
                navigateTo(.attendance)
                switch subTab {
                case "leave":
                    selectAttendanceTab(.leaveRequest)
                case "leave_approvals":
                    selectAttendanceTab(.leaveApproval)
                case "explanations":
                    selectAttendanceTab(.explanation)
                default:
                    break
                }
            case .workReports:
                navigateTo(.workReports)
                if subTab == "reviews" {
                    selectedWorkReportsSubTab = .reviewQueue
                } else if subTab == "mine" {
                    selectedWorkReportsSubTab = .actionable
                }
            default:
                navigateTo(destination)
            }
        }
    }

    public func openWebPath(_ relativePath: String) {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        let trimmed = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = URLComponents(string: trimmed)
        let lowerPath = (parsed?.path ?? trimmed).lowercased()
        if lowerPath == "/assets" || lowerPath.hasPrefix("/assets/") {
            Task { await openMyAssetsSheet() }
            return
        }
        if lowerPath == "/salary-advances" || lowerPath.hasPrefix("/salary-advances/") {
            Task { await openSalaryAdvanceSheet() }
            return
        }
        if lowerPath == "/crm/inbox" || lowerPath.hasPrefix("/crm/inbox/") {
            func queryValue(_ names: String...) -> String? {
                parsed?.queryItems?.first(where: { item in
                    names.contains { item.name.caseInsensitiveCompare($0) == .orderedSame }
                })?.value
            }
            var convId = queryValue("conversation_id", "conversationId")
            if convId == nil, lowerPath.hasPrefix("/crm/inbox/") {
                let suffix = String(lowerPath.dropFirst("/crm/inbox/".count))
                    .split(separator: "/")
                    .first
                    .map(String.init)
                convId = suffix
            }
            let cycleId = queryValue("care_cycle_id", "careCycleId")
            let contactId = queryValue("contact_id", "contactId")
            openNativeCrmInbox(
                conversationId: convId,
                careCycleId: cycleId,
                contactId: contactId
            )
            return
        }
        guard let url = homeService.buildWebUrl(relativePath: relativePath),
              HrpSafariSheet.isSupportedWebURL(url) else {
            showBanner("Liên kết web chưa hợp lệ.", isError: true)
            return
        }
        activeSafariWebUrl = url
    }

    /// Routes Home Card 3 pending items safely: TEMPORARY_LOAN strictly opens `TemporaryLoanDecisionSheet` (NEVER WorkerDetail/Offboarding).
    public func handleHomeRecruitPendingItemTap(_ item: HomeRecruitOpsPendingItem) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else {
            return
        }
        if item.isTemporaryLoanNotification {
            if let notifId = item.notificationId?.trimmingCharacters(in: .whitespacesAndNewlines), !notifId.isEmpty {
                await markTransferNotificationRead(notificationId: notifId)
                guard !Task.isCancelled, isSessionValid(token) else { return }
            }
            let rawTarget = item.targetEntryId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let resolvedTargetId = rawTarget.isEmpty ? item.entryId.trimmingCharacters(in: .whitespacesAndNewlines) : rawTarget
            guard !resolvedTargetId.isEmpty else {
                showBanner("Không tìm thấy mã hồ sơ mượn tạm cần xác nhận.", isError: true)
                return
            }
            temporaryLoanDecisionError = nil
            activeTemporaryLoanDecisionContext = TemporaryLoanDecisionContext(
                targetEntryId: resolvedTargetId,
                workerName: item.workerName.isEmpty ? "Người lao động" : item.workerName,
                homeProjectName: item.sourceProjectName ?? item.projectName,
                targetProjectName: item.targetProjectName,
                notificationId: item.notificationId
            )
            return
        }

        if item.isTransferNotification {
            let synthetic = WorkerTransferNotificationItem(
                notificationId: item.notificationId ?? "",
                workerDisplayName: item.workerName,
                sourceEntryId: item.entryId,
                sourceProjectId: item.projectId,
                sourceProjectName: item.sourceProjectName ?? item.projectName ?? "",
                targetEntryId: item.targetEntryId ?? "",
                targetProjectId: item.targetProjectId ?? "",
                deepLinkPath: item.deepLinkPath ?? "",
                notificationKind: item.notificationKind
            )
            await handleTransferNotificationTap(synthetic)
            return
        }

        guard !visibleWorkerTabs.isEmpty else { return }
        navigateTo(.workers)
        let cleanEntryId = item.entryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEntryId.isEmpty else { return }
        let detailRes = await repository.fetchWorkerDetail(maNld: cleanEntryId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success(let detail, _) = detailRes {
            selectedWorkerDetail = detail
        }
    }

    @discardableResult
    public func submitTemporaryLoanDecision(decision: String, note: String? = nil) async -> Bool {
        guard !temporaryLoanDecisionSubmitting,
              let context = activeTemporaryLoanDecisionContext,
              let token = captureSessionToken(),
              isAuthenticated,
              currentUser?.isPartner != true else {
            return false
        }
        let normalizedDecision = decision.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let intentKey = "loan|\(context.targetEntryId)|\(normalizedDecision)|\(trimmedNote)"
        let idemKey: String
        if let existing = temporaryLoanDecisionIdempotencyByIntent[intentKey] {
            idemKey = existing
        } else {
            let fresh = UUID().uuidString.lowercased()
            temporaryLoanDecisionIdempotencyByIntent[intentKey] = fresh
            idemKey = fresh
        }

        temporaryLoanDecisionSubmitting = true
        temporaryLoanDecisionError = nil
        defer {
            if isSessionValid(token) {
                temporaryLoanDecisionSubmitting = false
            }
        }

        let res = await directEntryService.submitTemporaryLoanDecision(
            targetEntryId: context.targetEntryId,
            decision: normalizedDecision,
            note: trimmedNote.isEmpty ? nil : trimmedNote,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }

        switch res {
        case .success(let result, _):
            temporaryLoanDecisionIdempotencyByIntent.removeValue(forKey: intentKey)
            activeTemporaryLoanDecisionContext = nil
            temporaryLoanDecisionError = nil
            let successMessage: String = {
                if result.alreadyConfirmed == true {
                    return "Yêu cầu mượn tạm này đã được xác nhận trước đó."
                }
                if result.alreadyRejected == true {
                    return "Yêu cầu mượn tạm này đã bị từ chối trước đó."
                }
                return normalizedDecision == "APPROVE"
                    ? "Đã xác nhận đồng ý mượn tạm NLĐ."
                    : "Đã từ chối yêu cầu mượn tạm NLĐ."
            }()
            showBanner(successMessage)
            await refreshTransferNotifications()
            await loadHomeSummary(fresh: true)
            if currentDestination == .workers {
                await loadWorkers(resetPage: false, force: true)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return false
            }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" {
                temporaryLoanDecisionIdempotencyByIntent.removeValue(forKey: intentKey)
            }
            temporaryLoanDecisionError = message
            return false
        }
    }

    // MARK: - CRM PR #99 Actions, Post-Call Auto Quick-Log & CRM Notifications

    private func resolveCrmIdempotencyKey(intent: String) -> String {
        if let existing = crmIdempotencyKeysByIntent[intent] {
            return existing
        }
        let fresh = CrmContract.newIdempotencyKey()
        crmIdempotencyKeysByIntent[intent] = fresh
        return fresh
    }

    private func clearCrmIdempotencyKey(intent: String) {
        crmIdempotencyKeysByIntent.removeValue(forKey: intent)
    }

    public func setCrmViewMode(_ mode: CrmLeadsViewMode) {
        crmViewMode = mode
        draftStoreDefaults.set(mode.rawValue, forKey: Self.crmViewModeDefaultsKey)
    }

    public func startCrmPhoneCall(lead: CrmCareCycleItem, phone: String) {
        guard isAuthenticated, currentUser?.isPartner != true, !crmAccess.isPureBodViewer else { return }
        let trimmed = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !HrpMaskedPhone.isMasked(trimmed, phoneMaskedFlag: lead.phoneMasked) else {
            return
        }
        let digitsOnly = trimmed.filter { $0.isASCII && ($0.isNumber || $0 == "+") }
        guard !digitsOnly.isEmpty else { return }
        crmPendingDialSession = PendingCrmDialSession(
            careCycleId: lead.careCycleId,
            leadName: lead.fullName,
            phoneNumber: trimmed
        )
        #if canImport(UIKit)
        if let telUrl = URL(string: "tel://\(digitsOnly)") {
            UIApplication.shared.open(telUrl)
        }
        #endif
    }

    public func loadCrmAccess() async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else {
            return
        }
        await runDeduplicatedSessionTask(key: "crm_access") { [weak self] innerToken in
            guard let self, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            let res = await self.crmService.fetchAccess()
            guard !Task.isCancelled, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            switch res {
            case .success(let access, _):
                self.isCrmUnavailable = false
                self.crmAccess = access
                self.crmAccessLoaded = true
                self.reconcileCrmInboxQueryForCurrentRole()
                if !access.canOperateLeads && (access.isPureBodViewer || access.hasDisputeResolverAccess || access.canManageCrm) {
                    self.crmSelectedSubTab = .manage
                }
                self.syncPushNotificationRegistration(requestPermission: true)
                self.consumePendingPushDeepLinkIfNeeded()
            case .failure(_, let httpStatus, let errorCode, _):
                guard !res.isCancelledRequest else { return }
                if self.handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                    return
                }
                if httpStatus == 401 {
                    self.expireSessionAndReturnToLogin()
                    return
                }
                let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if self.crmService.crmUnavailableForHost
                    || (httpStatus == 404 && (codeUpper.isEmpty || codeUpper == "NOT_FOUND")) {
                    self.isCrmUnavailable = true
                    self.crmAccess = .denied
                    self.crmAccessLoaded = true
                    self.syncPushNotificationRegistration(requestPermission: true)
                    self.consumePendingPushDeepLinkIfNeeded()
                } else if httpStatus == 403 {
                    self.crmAccess = .denied
                    self.crmAccessLoaded = true
                    self.syncPushNotificationRegistration(requestPermission: true)
                    self.consumePendingPushDeepLinkIfNeeded()
                }
            }
        }
    }

    public func loadCrmCatalogs() async {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              !isCrmUnavailable,
              crmAccess.canAccess,
              let token = captureSessionToken() else {
            return
        }
        await runDeduplicatedSessionTask(key: "crm_catalogs") { [weak self] innerToken in
            guard let self, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            let res = await self.crmService.fetchCatalogs()
            guard !Task.isCancelled, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            switch res {
            case .success(let catalogs, _):
                self.crmCatalogs = catalogs
            case .failure(_, let httpStatus, let errorCode, _):
                _ = self.handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode)
            }
        }
    }

    public func loadCrmLeads(reset: Bool = true) async {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              !isCrmUnavailable,
              crmAccess.canOperateLeads,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return
        }
        var effectiveQuery = crmQuery
        effectiveQuery.page = reset ? 1 : max(1, crmQuery.page + 1)
        if crmAccess.isAgentOnly {
            effectiveQuery.poolView = .mine
        }

        crmLeadsLoading = true
        if reset {
            crmLeadsError = nil
        }
        let res = await crmService.fetchLeads(query: effectiveQuery, isAgentOnly: crmAccess.isAgentOnly)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        crmLeadsLoading = false

        switch res {
        case .success(let page, _):
            crmQuery.page = page.pagination.page
            if reset {
                crmLeads = page.items
            } else {
                var seen = Set(crmLeads.map(\.careCycleId))
                for item in page.items where seen.insert(item.careCycleId).inserted {
                    crmLeads.append(item)
                }
            }
            crmLeadsTotal = page.pagination.totalCount
            crmLeadsHasMore = page.pagination.page < page.pagination.totalPages
            crmLeadsError = nil
        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            if httpStatus == 401 {
                expireSessionAndReturnToLogin()
                return
            }
            crmLeadsError = message
        }
    }

    public func loadMoreCrmLeads() async {
        guard !crmLeadsLoading, crmLeadsHasMore else { return }
        await loadCrmLeads(reset: false)
    }

    public func loadCrmLeadDetail(careCycleId: String) async {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              !isCrmUnavailable,
              crmAccess.canOperateLeads,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return
        }
        if let existingId = crmSelectedLeadDetail?.cycle.careCycleId,
           existingId.caseInsensitiveCompare(careCycleId) != .orderedSame {
            crmSelectedLeadDetail = nil
        }
        crmLeadDetailLoading = true
        crmLeadDetailError = nil
        let res = await crmService.fetchLeadDetail(
            careCycleId: careCycleId,
            isAgentOnly: crmAccess.isAgentOnly
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        crmLeadDetailLoading = false
        switch res {
        case .success(let detail, _):
            crmSelectedLeadDetail = detail
            crmLeadDetailError = nil
        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            crmLeadDetailError = message
        }
    }

    public func checkCrmPhone(_ phone: String) async -> MiniBiApiResult<CrmPhoneCheckResult> {
        guard isAuthenticated, currentUser?.isPartner != true, !crmAccess.isPureBodViewer else {
            return .failure(message: "Không có quyền kiểm tra số điện thoại CRM.", httpStatus: 403, errorCode: "CRM_FORBIDDEN")
        }
        let res = await crmService.checkPhone(phone: phone)
        if case .failure(_, let httpStatus, let errorCode, _) = res {
            _ = handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode)
        }
        return res
    }

    @discardableResult
    public func createCrmLead(_ input: CrmCreateLeadInput) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "create_lead|\(input.fullName.trimmingCharacters(in: .whitespacesAndNewlines))|\(input.phone.trimmingCharacters(in: .whitespacesAndNewlines))|\(input.sourceChannel.rawValue)"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.createLead(input, idempotencyKey: idemKey)
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success(let created, _):
            clearCrmIdempotencyKey(intent: intent)
            showBanner(created.deduped ? "Hồ sơ ứng viên đã tồn tại và được cập nhật." : "Đã tạo hồ sơ CRM mới.")
            await loadCrmLeads(reset: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func logCrmAttempt(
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
        dncReason: String? = nil
    ) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "attempt|\(careCycleId)|v\(expectedVersion)|\(channel.rawValue)|\(outcome.rawValue)|\(nextStage?.rawValue ?? "")|\(nextFollowUpAt ?? "")|\(note ?? "")"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.logAttempt(
            careCycleId: careCycleId,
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
            isAgentOnly: crmAccess.isAgentOnly,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            if crmQuickLogTarget?.careCycleId == careCycleId {
                crmQuickLogTarget = nil
            }
            showBanner("Đã ghi nhận tương tác CRM.")
            await loadCrmLeads(reset: true)
            if crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func convertCrmLeadTier1(
        careCycleId: String,
        targetProjectId: String,
        useLinkedWorkerCccd: Bool = false,
        cccd: String? = nil,
        displayName: String? = nil,
        dateOfBirth: String? = nil,
        gender: String? = nil,
        phone: String? = nil,
        address: String? = nil,
        note: String? = nil
    ) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let c1: String = cccd ?? ""
        let c2: String = displayName ?? ""
        let c3: String = dateOfBirth ?? ""
        let c4: String = gender ?? ""
        let c5: String = phone ?? ""
        let c6: String = address ?? ""
        let c7: String = note ?? ""
        let intentParts: [String] = [
            "convert",
            careCycleId,
            targetProjectId,
            useLinkedWorkerCccd ? "true" : "false",
            c1, c2, c3, c4, c5, c6, c7
        ]
        let intent = intentParts.joined(separator: "|")
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.convertTier1(
            careCycleId: careCycleId,
            targetProjectId: targetProjectId,
            useLinkedWorkerCccd: useLinkedWorkerCccd,
            cccd: cccd,
            displayName: displayName,
            dateOfBirth: dateOfBirth,
            gender: gender,
            phone: phone,
            address: address,
            note: note,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            if crmConvertTarget?.careCycleId == careCycleId {
                crmConvertTarget = nil
            }
            showBanner("Đã chuyển giao ứng viên sang dự án tiếp nhận.")
            await loadCrmLeads(reset: true)
            if crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func saveCrmAppointment(
        careCycleId: String,
        appointmentId: String? = nil,
        expectedVersion: Int? = nil,
        appointmentKind: CrmAppointmentKind = .interview,
        scheduledAt: String,
        projectId: String? = nil,
        industrialParkId: String? = nil,
        handoffPhone: String? = nil,
        note: String? = nil,
        status: CrmAppointmentStatus = .scheduled
    ) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "appt|\(careCycleId)|\(appointmentId ?? "new")|\(appointmentKind.rawValue)|\(scheduledAt)|\(status.rawValue)"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.saveAppointment(
            careCycleId: careCycleId,
            appointmentId: appointmentId,
            expectedVersion: expectedVersion,
            appointmentKind: appointmentKind,
            scheduledAt: scheduledAt,
            projectId: projectId,
            industrialParkId: industrialParkId,
            handoffPhone: handoffPhone,
            note: note,
            status: status,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner("Đã lưu lịch hẹn CRM.")
            await loadCrmLeads(reset: true)
            if crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func updateCrmLeadTags(
        careCycleId: String,
        mode: CrmTagMode = .set,
        tagIds: [String]
    ) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "tags|\(careCycleId)|\(mode.rawValue)|\(tagIds.sorted().joined(separator: ","))"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.updateLeadTags(
            careCycleId: careCycleId,
            mode: mode,
            tagIds: tagIds,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner("Đã cập nhật nhãn hồ sơ CRM.")
            await loadCrmLeads(reset: true)
            if crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func submitCrmStopCare(
        careCycleId: String,
        action: CrmStopCareAction,
        reason: CrmStopCareReasonCode? = nil,
        note: String? = nil
    ) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "stop_care|\(careCycleId)|\(action.rawValue)|\(reason?.rawValue ?? "")|\(note ?? "")"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.submitStopCare(
            careCycleId: careCycleId,
            action: action,
            reason: reason,
            note: note,
            isAgentOnly: crmAccess.isAgentOnly,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner("Đã cập nhật trạng thái dừng chăm sóc.")
            await loadCrmLeads(reset: true)
            if crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func acknowledgeCrmMismatch(careCycleId: String, note: String? = nil) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "ack_mismatch|\(careCycleId)|\(note ?? "")"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.acknowledgeMismatch(
            careCycleId: careCycleId,
            note: note,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner("Đã xác nhận sai lệch ghi nhận.")
            await loadCrmLeads(reset: true)
            if crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func createCrmDispute(entryId: String, reason: String, careCycleId: String? = nil) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              crmAccess.canOperateLeads,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "create_dispute|\(entryId)|\(careCycleId ?? "")|\(reason.trimmingCharacters(in: .whitespacesAndNewlines))"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.createDispute(
            entryId: entryId,
            reason: reason,
            careCycleId: careCycleId,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner("Đã gửi khiếu nại ghi công.")
            if let careCycleId, crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            await loadCrmLeads(reset: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func recheckCrmDispute(careCycleId: String) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "recheck_dispute|\(careCycleId)"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.recheckDispute(careCycleId: careCycleId, idempotencyKey: idemKey)
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success(let outcome, _):
            clearCrmIdempotencyKey(intent: intent)
            showBanner(CrmLabels.recheckDisputeOutcomeLabel(outcome.outcome))
            await loadCrmLeads(reset: true)
            if crmSelectedLeadDetail?.cycle.careCycleId == careCycleId {
                await loadCrmLeadDetail(careCycleId: careCycleId)
            }
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    public func loadCrmHandoffs(projectId: String? = nil) async {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              !isCrmUnavailable,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return
        }
        crmHandoffsLoading = true
        let res = await crmService.fetchHandoffs(projectId: projectId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        crmHandoffsLoading = false
        switch res {
        case .success(let payload, _):
            crmHandoffs = payload
        case .failure(_, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return }
            if crmService.crmUnavailableForHost {
                isCrmUnavailable = true
            }
        }
    }

    public func acceptCrmHandoffToDirectEntry(_ item: CrmPendingHandoffItem) {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        var draft = NewWorkerEntryDraft()
        let cleanWorkerId = item.workerId.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.workerId = cleanWorkerId.isEmpty ? nil : cleanWorkerId
        draft.workerCode = item.workerCode.isEmpty ? nil : item.workerCode
        draft.projectId = item.targetProjectId
        draft.duAn = item.targetProjectName
        draft.soCccd = item.nationalId ?? ""
        draft.hoTen = item.fullName
        let isPhoneMasked = HrpMaskedPhone.isMasked(item.phone)
        draft.phoneMasked = isPhoneMasked
        draft.maskedPhoneDisplay = isPhoneMasked ? item.phone : nil
        draft.sdt = isPhoneMasked ? "" : (item.phone ?? "")
        draft.providerType = "hrp"
        draft.sourceMode = .hrpDirect
        draft.recruiterId = item.advisorRecruiterId ?? ""
        draft.nguoiTuyen = item.advisorDisplayName
        draft.ghiChu = item.handoffNote ?? ""
        if !cleanWorkerId.isEmpty {
            draft.lookupStatus = .existing
        }

        if newWorkerDraftRows.count == 1 && !hasMeaningfulDraftContent(newWorkerDraftRows[0]) {
            newWorkerDraftRows = [draft]
        } else {
            newWorkerDraftRows.insert(draft, at: 0)
        }
        persistDraftRowsIfAuthenticated()
        isCrmHandoffsSheetPresented = false
        navigateTo(.newEntry)
        if let cccd = DirectEntryContract.normalizeCccd12(draft.soCccd), !cccd.isEmpty {
            let targetRowId = draft.rowId
            Task { await lookupDirectEntryDraftCccd(rowId: targetRowId, force: true) }
        }
    }

    public func acceptHomeCrmHandoffToDirectEntry(_ item: HomeCrmPendingHandoffItem) {
        acceptCrmHandoffToDirectEntry(
            CrmPendingHandoffItem(
                conversionId: item.conversionId,
                careCycleId: item.careCycleId,
                workerId: item.workerId,
                workerCode: item.workerCode,
                fullName: item.fullName,
                nationalId: nil,
                nationalIdMasked: nil,
                phone: item.phone,
                targetProjectId: item.targetProjectId,
                targetProjectName: item.targetProjectName,
                advisorAppUserId: item.advisorAppUserId,
                advisorDisplayName: item.advisorDisplayName,
                advisorRecruiterId: item.advisorRecruiterId,
                handoffNote: item.handoffNote,
                createdAt: item.createdAt
            )
        )
    }

    @discardableResult
    public func rejectCrmHandoff(conversionId: String, reason: String) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "reject_handoff|\(conversionId)|\(reason.trimmingCharacters(in: .whitespacesAndNewlines))"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.rejectHandoff(
            conversionId: conversionId,
            reason: reason,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner("Đã từ chối phiếu bàn giao ứng viên.")
            await loadCrmHandoffs()
            await loadHomeSummary(fresh: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    public func loadCrmDisputes(
        page: Int = 1,
        status: CrmDisputeStatusFilter? = nil,
        projectId: String? = nil
    ) async {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              !isCrmUnavailable,
              crmAccess.canOperateLeads || crmAccess.hasDisputeResolverAccess,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return
        }
        crmDisputesLoading = true
        crmDisputesError = nil
        let res = await crmService.fetchDisputes(
            page: page,
            pageSize: 20,
            status: status,
            projectId: projectId
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        crmDisputesLoading = false
        switch res {
        case .success(let result, _):
            if page <= 1 {
                crmDisputes = result.items
            } else {
                var seen = Set(crmDisputes.map(\.disputeId))
                for item in result.items where seen.insert(item.disputeId).inserted {
                    crmDisputes.append(item)
                }
            }
            crmDisputesTotal = result.total
            crmDisputesError = nil
        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return }
            crmDisputesError = message
        }
    }

    public func lookupCrmDisputes(
        phoneOrCccd: String,
        careCycleId: String? = nil
    ) async -> MiniBiApiResult<[CrmDisputeLookupItem]> {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              crmAccess.canOperateLeads,
              !crmAccess.isPureBodViewer else {
            return .failure(message: "Không có quyền tra cứu khiếu nại CRM.", httpStatus: 403, errorCode: "CRM_FORBIDDEN")
        }
        let res = await crmService.lookupDisputes(phoneOrCccd: phoneOrCccd, careCycleId: careCycleId)
        if case .failure(_, let httpStatus, let errorCode, _) = res {
            _ = handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode)
        }
        return res
    }

    @discardableResult
    public func qldaRespondCrmDispute(
        disputeId: String,
        decision: CrmQldaDisputeDecision,
        note: String? = nil
    ) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "qlda_dispute|\(disputeId)|\(decision.rawValue)|\(note ?? "")"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.qldaRespondDispute(
            disputeId: disputeId,
            decision: decision,
            note: note,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner("Đã gửi phản hồi QLDA cho khiếu nại ghi công.")
            await loadCrmHandoffs()
            await loadCrmDisputes(page: 1)
            await loadHomeSummary(fresh: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func resolveCrmDispute(
        disputeId: String,
        expectedVersion: Int,
        decision: CrmDisputeResolveDecision,
        note: String? = nil
    ) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              crmAccess.hasDisputeResolverAccess,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let intent = "resolve_dispute|\(disputeId)|v\(expectedVersion)|\(decision.rawValue)|\(cleanNote)"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.resolveDispute(
            disputeId: disputeId,
            expectedVersion: expectedVersion,
            decision: decision,
            note: cleanNote,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            showBanner(
                decision == .approveClaimant
                    ? "Đã chấp thuận khiếu nại ghi công."
                    : "Đã từ chối khiếu nại ghi công."
            )
            await loadCrmDisputes(page: 1)
            await loadHomeSummary(fresh: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    public func loadCrmPolicyAndPresets() async {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              !isCrmUnavailable,
              crmAccess.canOperateLeads,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return
        }
        let res = await crmService.fetchPolicyAndPresets()
        guard !Task.isCancelled, isSessionValid(token) else { return }
        switch res {
        case .success(let payload, _):
            crmPolicy = payload.policy
            crmPresets = payload.presets
        case .failure(_, let httpStatus, let errorCode, _):
            _ = handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode)
        }
    }

    @discardableResult
    public func saveCrmPreset(name: String, filters: [String: CrmJsonValue]) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              crmAccess.canAccess,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "save_preset|\(name.trimmingCharacters(in: .whitespacesAndNewlines))"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.savePreset(
            name: name,
            filters: filters,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success(let preset, _):
            clearCrmIdempotencyKey(intent: intent)
            if let idx = crmPresets.firstIndex(where: { $0.presetId == preset.presetId }) {
                crmPresets[idx] = preset
            } else {
                crmPresets.insert(preset, at: 0)
            }
            showBanner("Đã lưu bộ lọc CRM.")
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    @discardableResult
    public func deleteCrmPreset(presetId: String, expectedVersion: Int) async -> Bool {
        guard !crmMutationBusy,
              isAuthenticated,
              currentUser?.isPartner != true,
              crmAccess.canAccess,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            return false
        }
        let intent = "delete_preset|\(presetId)|v\(expectedVersion)"
        let idemKey = resolveCrmIdempotencyKey(intent: intent)
        crmMutationBusy = true
        crmMutationError = nil
        defer { if isSessionValid(token) { crmMutationBusy = false } }

        let res = await crmService.deletePreset(
            presetId: presetId,
            expectedVersion: expectedVersion,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        switch res {
        case .success:
            clearCrmIdempotencyKey(intent: intent)
            crmPresets.removeAll { $0.presetId == presetId }
            showBanner("Đã xóa bộ lọc đã lưu.")
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) { return false }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" { clearCrmIdempotencyKey(intent: intent) }
            crmMutationError = message
            return false
        }
    }

    // MARK: - CRM Notifications (Polled for ALL HRP staff including QLDA; zero PII for Pure BoD)

    public func refreshCrmNotifications(limit: Int = 30) async {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              !crmAccess.isPureBodViewer,
              let token = captureSessionToken() else {
            crmNotifications = []
            unreadCrmNotificationCount = 0
            return
        }
        if isCrmUnavailable || crmService.crmUnavailableForHost {
            isCrmUnavailable = true
            crmNotifications = []
            unreadCrmNotificationCount = 0
            return
        }

        await runDeduplicatedSessionTask(key: "crm_notifications:\(limit)") { [weak self] innerToken in
            guard let self, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            let res = await self.crmService.fetchNotifications(limit: limit)
            guard !Task.isCancelled, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            switch res {
            case .success(let payload, _):
                self.isCrmUnavailable = false
                self.crmNotifications = payload.items
                self.unreadCrmNotificationCount = max(0, payload.unreadCount)
            case .failure(_, let httpStatus, let errorCode, _):
                guard !res.isCancelledRequest else { return }
                if self.handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                    return
                }
                let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if self.crmService.crmUnavailableForHost
                    || (httpStatus == 404 && (codeUpper.isEmpty || codeUpper == "NOT_FOUND")) {
                    self.isCrmUnavailable = true
                    self.crmNotifications = []
                    self.unreadCrmNotificationCount = 0
                } else if httpStatus == 403 {
                    self.crmNotifications = []
                    self.unreadCrmNotificationCount = 0
                }
            }
        }
    }

    public func markCrmNotificationRead(notificationId: String) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else { return }
        let cleanId = notificationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        let res = await crmService.markNotificationsRead(notificationIds: [cleanId])
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success(let result, _) = res {
            let nowIso = ISO8601DateFormatter().string(from: Date())
            crmNotifications = crmNotifications.map { item in
                guard item.notificationId == cleanId, !item.isRead else { return item }
                return CrmNotificationItem(
                    notificationId: item.notificationId,
                    kind: item.kind,
                    careCycleId: item.careCycleId,
                    appointmentId: item.appointmentId,
                    disputeId: item.disputeId,
                    projectId: item.projectId,
                    title: item.title,
                    body: item.body,
                    deepLinkPath: item.deepLinkPath,
                    isRead: true,
                    readAt: nowIso,
                    createdAt: item.createdAt
                )
            }
            unreadCrmNotificationCount = max(0, result.unreadCount)
        }
    }

    public func markAllCrmNotificationsRead() async {
        guard isAuthenticated, currentUser?.isPartner != true, !isCrmUnavailable, let token = captureSessionToken() else {
            return
        }
        let res = await crmService.markAllNotificationsRead()
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .success = res {
            let nowIso = ISO8601DateFormatter().string(from: Date())
            crmNotifications = crmNotifications.map { item in
                guard !item.isRead else { return item }
                return CrmNotificationItem(
                    notificationId: item.notificationId,
                    kind: item.kind,
                    careCycleId: item.careCycleId,
                    appointmentId: item.appointmentId,
                    disputeId: item.disputeId,
                    projectId: item.projectId,
                    title: item.title,
                    body: item.body,
                    deepLinkPath: item.deepLinkPath,
                    isRead: true,
                    readAt: nowIso,
                    createdAt: item.createdAt
                )
            }
            unreadCrmNotificationCount = 0
        }
    }

    /// Deep-links all 6 CRM notification types, including BOTH QLDA handoff path prefixes
    /// (`/workforce/workers?tab=crm-handoff` and `/direct-entry/workers?tab=crm-handoff`).
    public func handleCrmNotificationTap(_ item: CrmNotificationItem) async {
        guard isAuthenticated, currentUser?.isPartner != true, let token = captureSessionToken() else { return }
        if !item.isRead {
            await markCrmNotificationRead(notificationId: item.notificationId)
            guard !Task.isCancelled, isSessionValid(token) else { return }
        }
        isNotificationSheetPresented = false

        switch item.resolvedDeepLink {
        case .handoffInbox(let projectId):
            isCrmHandoffsSheetPresented = true
            await loadCrmHandoffs(projectId: projectId ?? item.projectId)

        case .leadDetail(let careCycleId):
            if crmAccess.canAccess && !crmAccess.isPureBodViewer {
                crmSelectedSubTab = .profiles
                navigateTo(.crm)
                await loadCrmLeadDetail(careCycleId: careCycleId)
            } else {
                isCrmHandoffsSheetPresented = true
                await loadCrmHandoffs(projectId: item.projectId)
            }

        case .inbox(let conversationId, let careCycleId, let contactId):
            if canOperateCrmInbox {
                openNativeCrmInbox(
                    conversationId: conversationId,
                    careCycleId: careCycleId ?? item.careCycleId,
                    contactId: contactId
                )
            } else if crmAccess.canAccess && !crmAccess.isPureBodViewer {
                navigateTo(.crm)
            }

        case .dispute:
            if crmAccess.canAccess && !crmAccess.isPureBodViewer {
                if crmAccess.hasDisputeResolverAccess {
                    crmSelectedSubTab = .manage
                    navigateTo(.crm)
                    await loadCrmDisputes(page: 1)
                } else if let cycleId = item.careCycleId, !cycleId.isEmpty {
                    crmSelectedSubTab = .profiles
                    navigateTo(.crm)
                    await loadCrmLeadDetail(careCycleId: cycleId)
                } else {
                    isCrmHandoffsSheetPresented = true
                    await loadCrmHandoffs(projectId: item.projectId)
                }
            } else {
                isCrmHandoffsSheetPresented = true
                await loadCrmHandoffs(projectId: item.projectId)
            }

        case .appointment(let careCycleId, _):
            if crmAccess.canAccess && !crmAccess.isPureBodViewer {
                crmSelectedSubTab = .profiles
                navigateTo(.crm)
                if let cycleId = careCycleId ?? item.careCycleId, !cycleId.isEmpty {
                    await loadCrmLeadDetail(careCycleId: cycleId)
                }
            } else {
                overviewDisplayMode = .mySpace
                navigateTo(.dashboard)
                await loadHomeSummary(fresh: true)
            }

        case .crmHome:
            if crmAccess.canAccess {
                navigateTo(.crm)
            }

        case .unknown:
            switch item.kind {
            case .projectHandoff:
                isCrmHandoffsSheetPresented = true
                await loadCrmHandoffs(projectId: item.projectId)
            case .projectHandoffRejected:
                if crmAccess.canAccess && !crmAccess.isPureBodViewer,
                   let cycleId = item.careCycleId, !cycleId.isEmpty {
                    crmSelectedSubTab = .profiles
                    navigateTo(.crm)
                    await loadCrmLeadDetail(careCycleId: cycleId)
                } else {
                    isCrmHandoffsSheetPresented = true
                    await loadCrmHandoffs(projectId: item.projectId)
                }
            case .projectAppointment:
                if crmAccess.canAccess && !crmAccess.isPureBodViewer {
                    crmSelectedSubTab = .profiles
                    navigateTo(.crm)
                    if let cycleId = item.careCycleId, !cycleId.isEmpty {
                        await loadCrmLeadDetail(careCycleId: cycleId)
                    }
                } else {
                    overviewDisplayMode = .mySpace
                    navigateTo(.dashboard)
                    await loadHomeSummary(fresh: true)
                }
            case .intakeMismatchAlert:
                if crmAccess.canAccess && !crmAccess.isPureBodViewer,
                   let cycleId = item.careCycleId, !cycleId.isEmpty {
                    crmSelectedSubTab = .profiles
                    navigateTo(.crm)
                    await loadCrmLeadDetail(careCycleId: cycleId)
                }
            case .attributionDisputeOpened, .attributionDisputeResolved:
                if crmAccess.canAccess && crmAccess.hasDisputeResolverAccess {
                    crmSelectedSubTab = .manage
                    navigateTo(.crm)
                    await loadCrmDisputes(page: 1)
                } else if crmAccess.canAccess && !crmAccess.isPureBodViewer,
                          let cycleId = item.careCycleId, !cycleId.isEmpty {
                    crmSelectedSubTab = .profiles
                    navigateTo(.crm)
                    await loadCrmLeadDetail(careCycleId: cycleId)
                } else {
                    isCrmHandoffsSheetPresented = true
                    await loadCrmHandoffs(projectId: item.projectId)
                }
            }
        }
    }

    // MARK: - CRM Mobile Đợt 2 — Omnichannel Inbox Actions, Sticky Idempotency & Foreground Polling

    private func resolveCrmInboxIdempotencyKey(intent: String, fingerprint: String) -> String {
        if let existing = crmInboxIdempotencyByIntent[intent], existing.fingerprint == fingerprint {
            return existing.key
        }
        let fresh = CrmInboxContract.newIdempotencyKey()
        crmInboxIdempotencyByIntent[intent] = (fingerprint: fingerprint, key: fresh)
        return fresh
    }

    private func clearCrmInboxIdempotencyKey(intent: String) {
        crmInboxIdempotencyByIntent.removeValue(forKey: intent)
    }

    public func reconcileCrmInboxQueryForCurrentRole() {
        let isManager = crmAccess.isManagerOrAdmin
        let allowedBuckets = CrmInboxContract.getInboxTabsForRole(canManageCrm: isManager).map(\.bucket)
        if !isManager {
            crmInboxQuery.bucket = .myAssigned
            crmInboxQuery.assignedAppUserId = nil
        } else if !allowedBuckets.contains(crmInboxQuery.bucket), let firstAllowed = allowedBuckets.first {
            crmInboxQuery.bucket = firstAllowed
        }
    }

    /// Deep-links directly into Native CRM Tab `Hộp thư` (never `HrpSafariSheet`), opening `conversationId` directly
    /// or resolving `careCycleId` / `contactId` via `GET /api/crm/inbox/thread` (falling back to 360° Lead detail if `conversation == nil`).
    public func openNativeCrmInbox(
        conversationId: String? = nil,
        careCycleId: String? = nil,
        contactId: String? = nil,
        preferredBucket: CrmInboxBucket? = nil
    ) {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        if crmAccessLoaded && (!(crmAccess.canOperateLeads || crmAccess.isManagerOrAdmin) || crmAccess.isPureBodViewer) {
            return
        }
        activeSafariWebUrl = nil
        crmSelectedSubTab = .inbox
        if let preferredBucket, (!crmAccessLoaded || crmAccess.isManagerOrAdmin) {
            crmInboxQuery.bucket = preferredBucket
        } else if crmAccessLoaded {
            reconcileCrmInboxQueryForCurrentRole()
        }
        let normalizedConvId = CrmContract.normalizeUuid(conversationId)
        let normalizedCycleId = CrmContract.normalizeUuid(careCycleId)
        let normalizedContactId = CrmContract.normalizeUuid(contactId)

        if let normalizedConvId {
            stopCrmInboxListPolling()
            crmInboxThreadFetchGeneration &+= 1
            crmInboxSelectedConversationId = normalizedConvId
            crmInboxThreadError = nil
            crmInboxThreadMutationError = nil
            crmInboxLastSendErrorCode = nil
            crmInboxProtectedOwnerBanner = nil
            markKnownCrmInboxConversationReadOnOpen(conversationId: normalizedConvId)
        }
        navigateTo(.crm)

        Task { [weak self] in
            guard let self else { return }
            if !self.crmAccessLoaded && !self.isCrmUnavailable {
                await self.loadCrmAccess()
            }
            guard self.canOperateCrmInbox else {
                self.crmInboxSelectedConversationId = nil
                self.crmInboxActiveThread = nil
                return
            }
            if let preferredBucket, self.crmAccess.isManagerOrAdmin {
                self.crmInboxQuery.bucket = preferredBucket
            } else {
                self.reconcileCrmInboxQueryForCurrentRole()
            }
            await self.loadCrmInboxConversations(reset: true)
            if let normalizedConvId {
                if self.crmInboxSelectedConversationId == normalizedConvId {
                    await self.loadCrmInboxThread(conversationId: normalizedConvId)
                }
            } else if normalizedCycleId != nil || normalizedContactId != nil {
                let lookupRes = await self.crmInboxService.fetchThreadByLookup(
                    careCycleId: normalizedCycleId,
                    contactId: normalizedContactId,
                    limit: 60
                )
                guard !Task.isCancelled else { return }
                if case .success(let resolvedThread, _) = lookupRes {
                    if let resolvedConvId = CrmContract.normalizeUuid(resolvedThread.conversation?.conversationId) {
                        self.stopCrmInboxListPolling()
                        self.crmInboxThreadFetchGeneration &+= 1
                        self.crmInboxSelectedConversationId = resolvedConvId
                        self.crmInboxActiveThread = resolvedThread
                        self.crmInboxThreadError = nil
                        let prevConvUnread = self.crmInboxConversations.first(where: {
                            $0.conversationId.caseInsensitiveCompare(resolvedConvId) == .orderedSame
                        }).map { self.effectiveCrmInboxUnreadCount(for: $0) } ?? 0
                        self.markCrmInboxThreadRead(resolvedThread, fallbackConversationId: resolvedConvId)
                        self.applyOptimisticBadgeAfterReadingConversation(previousUnread: prevConvUnread)
                        await self.pushNotificationManager.removeDeliveredNotificationsAsync(forConversationId: resolvedConvId)
                        await self.syncAppIconBadgeAsync()
                        if let token = self.captureSessionToken() {
                            await self.syncCrmInboxServerReadWatermarkBestEffort(
                                conversationId: resolvedConvId,
                                thread: resolvedThread,
                                token: token
                            )
                        }
                    } else if let targetCycleId = CrmContract.normalizeUuid(resolvedThread.resolvedCareCycleId) ?? normalizedCycleId {
                        self.closeCrmInboxThread()
                        self.crmSelectedSubTab = .profiles
                        await self.loadCrmLeadDetail(careCycleId: targetCycleId)
                    }
                } else if let fallbackCycleId = normalizedCycleId {
                    self.closeCrmInboxThread()
                    self.crmSelectedSubTab = .profiles
                    await self.loadCrmLeadDetail(careCycleId: fallbackCycleId)
                }
            }
        }
    }

    /// Refuses `tel://` dialing when `phone_masked == true` or phone contains `*`, and records `PendingCrmDialSession` when callable.
    public func startCrmInboxPhoneCall(thread: CrmInboxThreadDetail) {
        guard canOperateCrmInbox,
              let cleanPhone = thread.dialableUnmaskedPrimaryPhone else {
            return
        }
        if let cycleId = thread.resolvedCareCycleId, !cycleId.isEmpty {
            let lead = CrmCareCycleItem(
                careCycleId: cycleId,
                contactId: thread.resolvedContactId ?? "",
                fullName: thread.resolvedDisplayTitle,
                primaryPhone: cleanPhone,
                phoneMasked: thread.phoneMasked,
                doNotContact: thread.contact?.doNotContact ?? false,
                queueState: thread.cycle?.queueState ?? .assigned,
                stage: thread.cycle?.stage ?? .contacting,
                targetProjectId: thread.cycle?.targetProjectId,
                targetProjectName: thread.cycle?.targetProjectName,
                tags: thread.cycle?.tags ?? [],
                version: thread.cycle?.version ?? 1
            )
            startCrmPhoneCall(lead: lead, phone: cleanPhone)
            return
        }
        #if canImport(UIKit)
        if let telUrl = URL(string: "tel://\(cleanPhone)") {
            UIApplication.shared.open(telUrl)
        }
        #endif
    }

    // MARK: PA 2B — Local Read Watermark & Effective Unread Helpers

    @discardableResult
    private func syncCrmInboxReadStoreScopeIfNeeded() -> Bool {
        guard isAuthenticated,
              currentUser?.isPartner != true,
              let userId = currentUser?.id.trimmingCharacters(in: .whitespacesAndNewlines),
              !userId.isEmpty else {
            crmInboxLocalReadStore.clearMemoryState()
            return false
        }
        let host = repository.httpClient.baseUrl
        crmInboxLocalReadStore.bindScope(serverHost: host, actorUserId: userId)
        return crmInboxLocalReadStore.currentScopeKey != nil
    }

    public func effectiveCrmInboxUnreadCount(for item: CrmInboxConversationSummary) -> Int {
        _ = crmInboxReadRevision
        guard syncCrmInboxReadStoreScopeIfNeeded() else {
            return max(0, item.unreadCount)
        }
        return crmInboxLocalReadStore.effectiveUnreadCount(for: item)
    }

    public func effectiveCrmInboxUnreadCount(
        conversationId: String,
        serverUnreadCount: Int,
        serverTimestamps: [String?]
    ) -> Int {
        _ = crmInboxReadRevision
        guard syncCrmInboxReadStoreScopeIfNeeded() else {
            return max(0, serverUnreadCount)
        }
        return crmInboxLocalReadStore.effectiveUnreadCount(
            conversationId: conversationId,
            serverUnreadCount: serverUnreadCount,
            serverTimestamps: serverTimestamps
        )
    }

    public var crmInboxEffectiveUnreadThreadCount: Int {
        _ = crmInboxReadRevision
        return crmInboxConversations.filter { effectiveCrmInboxUnreadCount(for: $0) > 0 }.count
    }

    private func markKnownCrmInboxConversationReadOnOpen(conversationId: String) {
        guard syncCrmInboxReadStoreScopeIfNeeded() else { return }
        var candidates: [String?] = []
        if let summary = crmInboxConversations.first(where: {
            $0.conversationId.caseInsensitiveCompare(conversationId) == .orderedSame
        }) {
            candidates.append(contentsOf: [summary.lastMessageAt, summary.lastInboundAt, summary.lastOutboundAt])
        }
        if let homeItem = homeSummary?.cardCrmOperate?.inboxItems.first(where: {
            $0.conversationId.caseInsensitiveCompare(conversationId) == .orderedSame
        }) {
            candidates.append(contentsOf: [homeItem.lastMessageAt, homeItem.waitingAgentReplySince])
        }
        let prev = crmInboxLocalReadStore.watermarkEpoch(for: conversationId)
        let next = crmInboxLocalReadStore.markRead(conversationId: conversationId, serverTimestamps: candidates)
        if next != prev {
            crmInboxReadRevision &+= 1
        }
    }

    private func markCrmInboxThreadRead(_ thread: CrmInboxThreadDetail, fallbackConversationId: String) {
        guard syncCrmInboxReadStoreScopeIfNeeded() else { return }
        let convId = thread.conversation?.conversationId ?? fallbackConversationId
        let prev = crmInboxLocalReadStore.watermarkEpoch(for: convId)
        let next = crmInboxLocalReadStore.markThreadRead(thread, fallbackConversationId: fallbackConversationId)
        if next != prev {
            crmInboxReadRevision &+= 1
        }
    }

    public func loadCrmInboxConversations(reset: Bool = true, silent: Bool = false) async {
        guard canOperateCrmInbox, let token = captureSessionToken() else {
            return
        }
        _ = syncCrmInboxReadStoreScopeIfNeeded()
        reconcileCrmInboxQueryForCurrentRole()
        var effectiveQuery = crmInboxQuery
        effectiveQuery.page = reset ? 1 : max(1, crmInboxQuery.page + 1)

        if !silent {
            crmInboxLoading = true
            if reset {
                crmInboxError = nil
            }
        }
        let res = await crmInboxService.fetchConversations(
            query: effectiveQuery,
            canManageCrm: crmAccess.isManagerOrAdmin
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if !silent {
            crmInboxLoading = false
        }

        switch res {
        case .success(let page, _):
            crmInboxQuery.page = page.pagination.page
            crmInboxBucketCounts = page.bucketCounts
            if reset {
                crmInboxConversations = page.items
            } else {
                var seen = Set(crmInboxConversations.map(\.conversationId))
                for item in page.items where seen.insert(item.conversationId).inserted {
                    crmInboxConversations.append(item)
                }
            }
            crmInboxTotal = page.pagination.totalCount
            crmInboxHasMore = page.pagination.page < page.pagination.totalPages
            crmInboxError = nil
            let isFullUnfilteredSnapshot = reset
                && effectiveQuery.page == 1
                && effectiveQuery.activeFilterCount(canManageCrm: crmAccess.isManagerOrAdmin) == 0
                && CrmInboxContract.sanitizeSearchQuery(effectiveQuery.search) == nil
                && !crmInboxHasMore
                && (!crmAccess.isManagerOrAdmin || effectiveQuery.bucket == .all)
            if isFullUnfilteredSnapshot {
                isUnfilteredFullCrmInboxLoaded = true
                serverCrmUnreadBadgeCount = crmInboxEffectiveUnreadTotalCount
                await syncAppIconBadgeAsync()
            } else {
                isUnfilteredFullCrmInboxLoaded = false
            }
        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            if httpStatus == 401 {
                expireSessionAndReturnToLogin()
                return
            }
            if !silent {
                crmInboxError = message
            }
        }
    }

    public func loadMoreCrmInboxConversations() async {
        guard !crmInboxLoading, crmInboxHasMore else { return }
        await loadCrmInboxConversations(reset: false, silent: false)
    }

    public func selectCrmInboxConversation(_ conversationId: String) async {
        guard canOperateCrmInbox, let cleanId = CrmContract.normalizeUuid(conversationId) else {
            return
        }
        stopCrmInboxListPolling()
        if crmInboxSelectedConversationId?.caseInsensitiveCompare(cleanId) != .orderedSame {
            crmInboxActiveThread = nil
        }
        crmInboxThreadFetchGeneration &+= 1
        crmInboxSelectedConversationId = cleanId
        crmInboxThreadError = nil
        crmInboxThreadMutationError = nil
        crmInboxLastSendErrorCode = nil
        crmInboxProtectedOwnerBanner = nil
        let prevConvUnread = crmInboxConversations.first(where: {
            $0.conversationId.caseInsensitiveCompare(cleanId) == .orderedSame
        }).map { effectiveCrmInboxUnreadCount(for: $0) } ?? 0
        markKnownCrmInboxConversationReadOnOpen(conversationId: cleanId)
        applyOptimisticBadgeAfterReadingConversation(previousUnread: prevConvUnread)
        await pushNotificationManager.removeDeliveredNotificationsAsync(forConversationId: cleanId)
        await syncAppIconBadgeAsync()
        await loadCrmInboxThread(conversationId: cleanId, silent: false)
    }

    public func closeCrmInboxThread() {
        stopCrmInboxThreadPolling()
        crmInboxThreadFetchGeneration &+= 1
        crmInboxSelectedConversationId = nil
        crmInboxActiveThread = nil
        crmInboxThreadLoading = false
        crmInboxThreadError = nil
        crmInboxThreadMutationError = nil
        crmInboxLastSendErrorCode = nil
        crmInboxProtectedOwnerBanner = nil
    }

    public func loadCrmInboxThread(conversationId: String, silent: Bool = false) async {
        guard canOperateCrmInbox,
              let cleanId = CrmContract.normalizeUuid(conversationId),
              let token = captureSessionToken() else {
            return
        }
        let expectedGen = crmInboxThreadFetchGeneration
        if !silent {
            crmInboxThreadLoading = true
            crmInboxThreadError = nil
        }
        let res = await crmInboxService.fetchConversationThread(conversationId: cleanId, limit: 60)
        guard !Task.isCancelled,
              isSessionValid(token),
              crmInboxThreadFetchGeneration == expectedGen,
              crmInboxSelectedConversationId?.caseInsensitiveCompare(cleanId) == .orderedSame else {
            return
        }
        if !silent {
            crmInboxThreadLoading = false
        }

        switch res {
        case .success(let thread, _):
            crmInboxActiveThread = thread
            crmInboxThreadError = nil
            let prevConvUnread = crmInboxConversations.first(where: {
                $0.conversationId.caseInsensitiveCompare(cleanId) == .orderedSame
            }).map { effectiveCrmInboxUnreadCount(for: $0) } ?? 0
            markCrmInboxThreadRead(thread, fallbackConversationId: cleanId)
            if let idx = crmInboxConversations.firstIndex(where: { $0.conversationId.caseInsensitiveCompare(cleanId) == .orderedSame }),
               let updatedSummary = thread.conversation {
                crmInboxConversations[idx] = updatedSummary
            }
            applyOptimisticBadgeAfterReadingConversation(previousUnread: prevConvUnread)
            await pushNotificationManager.removeDeliveredNotificationsAsync(forConversationId: cleanId)
            await syncAppIconBadgeAsync()
            await syncCrmInboxServerReadWatermarkBestEffort(
                conversationId: cleanId,
                thread: thread,
                token: token
            )
        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            if httpStatus == 401 {
                expireSessionAndReturnToLogin()
                return
            }
            if !silent {
                crmInboxThreadError = message
            }
        }
    }

    public func loadCrmLeadEmbeddedThread(careCycleId: String, limit: Int = 15) async {
        guard canOperateCrmInbox,
              let cleanCycleId = CrmContract.normalizeUuid(careCycleId),
              let token = captureSessionToken() else {
            return
        }
        if crmLeadEmbeddedThreadCycleId?.caseInsensitiveCompare(cleanCycleId) != .orderedSame {
            crmLeadEmbeddedThread = nil
        }
        crmLeadEmbeddedThreadCycleId = cleanCycleId
        crmLeadEmbeddedThreadLoading = true
        crmLeadEmbeddedThreadError = nil

        let res = await crmInboxService.fetchLeadEmbeddedThread(careCycleId: cleanCycleId, limit: limit)
        guard !Task.isCancelled,
              isSessionValid(token),
              crmLeadEmbeddedThreadCycleId?.caseInsensitiveCompare(cleanCycleId) == .orderedSame else {
            return
        }
        crmLeadEmbeddedThreadLoading = false

        switch res {
        case .success(let thread, _):
            crmLeadEmbeddedThread = thread
            crmLeadEmbeddedThreadError = nil
        case .failure(let message, let httpStatus, let errorCode, _):
            guard !res.isCancelledRequest else { return }
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            if httpStatus == 401 {
                expireSessionAndReturnToLogin()
                return
            }
            crmLeadEmbeddedThreadError = message
        }
    }

    public func loadCrmInboxQuickRepliesIfNeeded(force: Bool = false) async {
        guard canOperateCrmInbox, let token = captureSessionToken() else { return }
        if crmInboxQuickRepliesLoaded && !force { return }
        guard !crmInboxQuickRepliesLoading else { return }

        crmInboxQuickRepliesLoading = true
        let res = await crmInboxService.fetchQuickReplies()
        guard !Task.isCancelled, isSessionValid(token) else { return }
        crmInboxQuickRepliesLoading = false

        switch res {
        case .success(let snippets, _):
            crmInboxQuickReplies = snippets
            crmInboxQuickRepliesLoaded = true
        case .failure(_, let httpStatus, let errorCode, _):
            _ = handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode)
        }
    }

    @discardableResult
    public func sendCrmInboxMessage(conversationId: String, bodyText: String) async -> Bool {
        guard canOperateCrmInbox,
              !crmInboxSendingMessage,
              let cleanId = CrmContract.normalizeUuid(conversationId),
              let token = captureSessionToken() else {
            return false
        }
        let sanitizedText = CrmInboxContract.sanitizeMessageBody(bodyText)
        guard !sanitizedText.isEmpty else {
            crmInboxThreadMutationError = "Vui lòng nhập nội dung tin nhắn."
            return false
        }
        if let active = crmInboxActiveThread,
           active.conversation?.conversationId.caseInsensitiveCompare(cleanId) == .orderedSame,
           !active.isSec03Satisfied {
            crmInboxThreadMutationError = crmAccess.isManagerOrAdmin
                ? CrmInboxLabels.sec03HelperText
                : "Vui lòng nhận phụ trách hội thoại trước khi gửi tin nhắn."
            return false
        }

        let intent = "inbox_send_msg|\(cleanId)"
        let idemKey = resolveCrmInboxIdempotencyKey(intent: intent, fingerprint: sanitizedText)

        crmInboxSendingMessage = true
        crmInboxThreadMutationError = nil
        crmInboxLastSendErrorCode = nil
        defer {
            if isSessionValid(token) {
                crmInboxSendingMessage = false
            }
        }

        let res = await crmInboxService.sendMessage(
            conversationId: cleanId,
            bodyText: sanitizedText,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }

        switch res {
        case .success(let result, _):
            clearCrmInboxIdempotencyKey(intent: intent)
            crmInboxThreadMutationError = nil
            crmInboxLastSendErrorCode = nil
            if let sentMsg = result.message {
                if syncCrmInboxReadStoreScopeIfNeeded() {
                    let prev = crmInboxLocalReadStore.watermarkEpoch(for: cleanId)
                    let next = crmInboxLocalReadStore.markRead(
                        conversationId: cleanId,
                        serverTimestamps: [sentMsg.createdAt]
                    )
                    if next != prev {
                        crmInboxReadRevision &+= 1
                    }
                }
                if let active = crmInboxActiveThread,
                   active.conversation?.conversationId.caseInsensitiveCompare(cleanId) == .orderedSame {
                var nextMessages = active.messages
                if let existingIdx = nextMessages.firstIndex(where: { $0.messageId == sentMsg.messageId }) {
                    nextMessages[existingIdx] = sentMsg
                } else {
                    nextMessages.append(sentMsg)
                }
                    crmInboxActiveThread = CrmInboxThreadDetail(
                        conversation: active.conversation,
                        messages: nextMessages,
                        contact: active.contact,
                        linkedWorkerProfile: active.linkedWorkerProfile,
                        cycle: active.cycle,
                        freeWindowOpen: active.freeWindowOpen,
                        freeWindowExpiresAt: active.freeWindowExpiresAt,
                        apiWindowOpen: active.apiWindowOpen,
                        apiWindowExpiresAt: active.apiWindowExpiresAt,
                        humanActive: true,
                        humanActiveUntil: active.humanActiveUntil,
                        slaBreached: false,
                        phoneMasked: active.phoneMasked
                    )
                }
            }
            let prevConvUnread = crmInboxConversations.first(where: {
                $0.conversationId.caseInsensitiveCompare(cleanId) == .orderedSame
            }).map { effectiveCrmInboxUnreadCount(for: $0) } ?? 0
            applyOptimisticBadgeAfterReadingConversation(previousUnread: prevConvUnread)
            await pushNotificationManager.removeDeliveredNotificationsAsync(forConversationId: cleanId)
            await syncAppIconBadgeAsync()
            await loadCrmInboxThread(conversationId: cleanId, silent: true)
            await loadCrmInboxConversations(reset: true, silent: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return false
            }
            let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if codeUpper == "IDEMPOTENCY_CONFLICT" {
                clearCrmInboxIdempotencyKey(intent: intent)
            }
            crmInboxLastSendErrorCode = codeUpper.isEmpty ? nil : codeUpper
            crmInboxThreadMutationError = message
            return false
        }
    }

    @discardableResult
    public func assignCrmInboxConversation(
        conversationId: String,
        action: CrmInboxAssignAction,
        targetAppUserId: String? = nil
    ) async -> Bool {
        guard canOperateCrmInbox,
              crmAccess.isManagerOrAdmin,
              !crmInboxThreadMutating,
              let cleanId = CrmContract.normalizeUuid(conversationId),
              let token = captureSessionToken() else {
            return false
        }
        let cleanTarget = targetAppUserId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let intent = "inbox_assign|\(cleanId)"
        let fingerprint = "\(action.rawValue)|\(cleanTarget.lowercased())"
        let idemKey = resolveCrmInboxIdempotencyKey(intent: intent, fingerprint: fingerprint)

        crmInboxThreadMutating = true
        crmInboxThreadMutationError = nil
        defer {
            if isSessionValid(token) {
                crmInboxThreadMutating = false
            }
        }

        let res = await crmInboxService.assignConversation(
            conversationId: cleanId,
            action: action,
            targetAppUserId: cleanTarget.isEmpty ? nil : cleanTarget,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }

        switch res {
        case .success:
            clearCrmInboxIdempotencyKey(intent: intent)
            crmInboxThreadMutationError = nil
            let toast: String = {
                switch action {
                case .claim: return "Đã nhận tư vấn hội thoại."
                case .assign: return "Đã giao hội thoại cho nhân sự."
                case .reassign: return "Đã chuyển người phụ trách hội thoại."
                }
            }()
            showBanner(toast)
            if crmInboxSelectedConversationId?.caseInsensitiveCompare(cleanId) == .orderedSame {
                await loadCrmInboxThread(conversationId: cleanId, silent: false)
            }
            await loadCrmInboxConversations(reset: true, silent: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return false
            }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" {
                clearCrmInboxIdempotencyKey(intent: intent)
            }
            crmInboxThreadMutationError = message
            return false
        }
    }

    @discardableResult
    public func claimNextCrmInboxConversation() async -> String? {
        guard canOperateCrmInbox,
              crmAccess.isManagerOrAdmin,
              !crmInboxThreadMutating,
              let token = captureSessionToken() else {
            return nil
        }
        let intent = "inbox_claim_next"
        let idemKey = resolveCrmInboxIdempotencyKey(intent: intent, fingerprint: "CLAIM")

        crmInboxThreadMutating = true
        crmInboxError = nil
        defer {
            if isSessionValid(token) {
                crmInboxThreadMutating = false
            }
        }

        let res = await crmInboxService.claimNextConversation(idempotencyKey: idemKey)
        guard !Task.isCancelled, isSessionValid(token) else { return nil }

        switch res {
        case .success(let result, _):
            clearCrmInboxIdempotencyKey(intent: intent)
            await loadCrmInboxConversations(reset: true, silent: true)
            if result.claimed, let convId = result.conversationId, let cleanId = CrmContract.normalizeUuid(convId) {
                showBanner("Đã nhận tư vấn hội thoại.")
                await selectCrmInboxConversation(cleanId)
                return cleanId
            } else {
                showBanner("Hiện không còn hội thoại nào đang chờ nhận.")
                return nil
            }
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return nil
            }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" {
                clearCrmInboxIdempotencyKey(intent: intent)
            }
            showBanner(message, isError: true)
            return nil
        }
    }

    @discardableResult
    public func attachPhoneToCrmInboxConversation(
        conversationId: String,
        phone: String,
        isSharedPhone: Bool = false
    ) async -> CrmInboxAttachPhoneResult? {
        guard canOperateCrmInbox,
              !crmInboxThreadMutating,
              let cleanId = CrmContract.normalizeUuid(conversationId),
              let token = captureSessionToken() else {
            return nil
        }
        guard !phone.contains("*"), let cleanPhone = CrmContract.normalizePhone(phone) else {
            crmInboxThreadMutationError = "Số điện thoại chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0)."
            return nil
        }
        let intent = "inbox_attach_phone|\(cleanId)"
        let fingerprint = "\(cleanPhone)|\(isSharedPhone)"
        let idemKey = resolveCrmInboxIdempotencyKey(intent: intent, fingerprint: fingerprint)

        crmInboxThreadMutating = true
        crmInboxThreadMutationError = nil
        defer {
            if isSessionValid(token) {
                crmInboxThreadMutating = false
            }
        }

        let res = await crmInboxService.attachPhone(
            conversationId: cleanId,
            phone: cleanPhone,
            isSharedPhone: isSharedPhone,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return nil }

        switch res {
        case .success(let result, _):
            clearCrmInboxIdempotencyKey(intent: intent)
            crmInboxThreadMutationError = nil
            if result.reassignedToProtectedOwner {
                crmInboxProtectedOwnerBanner = CrmInboxLabels.protectedOwnerReassignedBanner
                showBanner(CrmInboxLabels.protectedOwnerReassignedBanner)
            } else {
                crmInboxProtectedOwnerBanner = nil
                showBanner("Đã gắn số điện thoại \(result.phoneNormalized) vào hội thoại.")
            }
            if crmInboxSelectedConversationId?.caseInsensitiveCompare(cleanId) == .orderedSame {
                await loadCrmInboxThread(conversationId: cleanId, silent: true)
            }
            await loadCrmInboxConversations(reset: true, silent: true)
            return result
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return nil
            }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" {
                clearCrmInboxIdempotencyKey(intent: intent)
            }
            crmInboxThreadMutationError = message
            return nil
        }
    }

    @discardableResult
    public func sendCrmInboxZnsInvite(
        careCycleId: String,
        contactId: String,
        channelAccountId: String?,
        phone: String
    ) async -> Bool {
        guard canOperateCrmInbox,
              !crmInboxThreadMutating,
              let token = captureSessionToken() else {
            return false
        }
        let cleanChannel = channelAccountId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanPhone = CrmContract.normalizePhone(phone) ?? phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let intent = "inbox_zns_invite|\(careCycleId.lowercased())"
        let fingerprint = "\(contactId.lowercased())|\(cleanChannel.lowercased())|\(cleanPhone)"
        let idemKey = resolveCrmInboxIdempotencyKey(intent: intent, fingerprint: fingerprint)

        crmInboxThreadMutating = true
        crmInboxThreadMutationError = nil
        defer {
            if isSessionValid(token) {
                crmInboxThreadMutating = false
            }
        }

        let res = await crmInboxService.sendZnsInvite(
            careCycleId: careCycleId,
            contactId: contactId,
            channelAccountId: cleanChannel.isEmpty ? nil : cleanChannel,
            phone: phone,
            idempotencyKey: idemKey
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }

        switch res {
        case .success(let result, _):
            clearCrmInboxIdempotencyKey(intent: intent)
            crmInboxThreadMutationError = nil
            crmInboxLastSendErrorCode = nil
            showBanner("Đã gửi lời mời ZNS thành công.")
            if let convId = result.conversationId ?? crmInboxSelectedConversationId,
               let cleanConvId = CrmContract.normalizeUuid(convId),
               crmInboxSelectedConversationId?.caseInsensitiveCompare(cleanConvId) == .orderedSame {
                await loadCrmInboxThread(conversationId: cleanConvId, silent: true)
            }
            if crmLeadEmbeddedThreadCycleId?.caseInsensitiveCompare(careCycleId) == .orderedSame {
                await loadCrmLeadEmbeddedThread(careCycleId: careCycleId)
            }
            await loadCrmInboxConversations(reset: true, silent: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return false
            }
            if (errorCode ?? "").uppercased() == "IDEMPOTENCY_CONFLICT" {
                clearCrmInboxIdempotencyKey(intent: intent)
            }
            crmInboxThreadMutationError = message
            return false
        }
    }

    // MARK: Lifecycle-Safe Foreground Polling (`6s` List / `4.5s` Active Thread — 0 Background Battery Drain)

    public func startCrmInboxListPolling(isSceneActive: Bool = true) {
        stopCrmInboxListPolling()
        guard isSceneActive, canOperateCrmInbox, crmInboxSelectedConversationId == nil else { return }
        let interval = max(20_000_000, crmInboxListPollIntervalNanoseconds)
        crmInboxListPollingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                guard !Task.isCancelled,
                      let self,
                      self.canOperateCrmInbox,
                      self.crmInboxSelectedConversationId == nil else {
                    break
                }
                await self.loadCrmInboxConversations(reset: true, silent: true)
            }
        }
    }

    public func stopCrmInboxListPolling() {
        crmInboxListPollingTask?.cancel()
        crmInboxListPollingTask = nil
    }

    public func startCrmInboxThreadPolling(conversationId: String, isSceneActive: Bool = true) {
        stopCrmInboxThreadPolling()
        guard isSceneActive,
              canOperateCrmInbox,
              let cleanId = CrmContract.normalizeUuid(conversationId),
              crmInboxSelectedConversationId?.caseInsensitiveCompare(cleanId) == .orderedSame else {
            return
        }
        let interval = max(20_000_000, crmInboxThreadPollIntervalNanoseconds)
        crmInboxThreadPollingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                guard !Task.isCancelled,
                      let self,
                      self.canOperateCrmInbox,
                      self.crmInboxSelectedConversationId?.caseInsensitiveCompare(cleanId) == .orderedSame else {
                    break
                }
                await self.loadCrmInboxThread(conversationId: cleanId, silent: true)
            }
        }
    }

    public func stopCrmInboxThreadPolling() {
        crmInboxThreadPollingTask?.cancel()
        crmInboxThreadPollingTask = nil
    }

    // MARK: - Direct APNs Push, Server Read Sync & Notification Deep-Links

    public func handleScenePhaseChanged(_ isActive: Bool) {
        isAppSceneActive = isActive
        syncPushActiveConversationContext()
    }

    private func syncPushActiveConversationContext() {
        let activeConvId: String? = (isAuthenticated
            && currentUser?.isPartner != true
            && currentDestination == .crm
            && crmSelectedSubTab == .inbox)
            ? crmInboxSelectedConversationId
            : nil
        pushNotificationManager.setActiveForegroundState(
            isAppActive: isAppSceneActive,
            conversationId: activeConvId
        )
    }

    private var isCurrentUserPushBodBlocked: Bool {
        crmAccess.isPureBodViewer
            || (crmAccess.roles.contains(.crmBodViewer)
                && !crmAccess.canOperateLeads
                && !crmAccess.canManageCrm
                && !crmAccess.canAdminCrm
                && !crmAccess.canResolveDisputes)
    }

    public func syncPushNotificationRegistration(requestPermission: Bool = false) {
        guard isAuthenticated, let user = currentUser else {
            pushNotificationManager.updateSessionContext(nil)
            return
        }
        let context = PushDeviceSessionContext(
            host: repository.httpClient.baseUrl,
            appUserId: user.id,
            isPartner: user.isPartner,
            isBodViewer: isCurrentUserPushBodBlocked,
            crmAccessLoaded: crmAccessLoaded
        )
        pushNotificationManager.updateSessionContext(context)
        guard context.isEligibleForPushRegistration else { return }
        if requestPermission {
            pushNotificationManager.requestAuthorizationAndRegisterIfEligible()
        }
        Task { [weak self] in
            _ = await self?.pushNotificationManager.registerDeviceIfEligible()
        }
    }

    public func handleIncomingPushDeepLink(_ target: CrmPushDeepLinkTarget) {
        if isAuthenticated && currentUser?.isPartner == true {
            pushNotificationManager.clearPendingDeepLink()
            return
        }
        guard isAuthenticated, crmAccessLoaded else {
            // Cold-start: leave queued in PushNotificationManager until auth + loadCrmAccess complete.
            return
        }
        pushNotificationManager.clearPendingDeepLink()
        guard canOperateCrmInbox else { return }
        openNativeCrmInbox(conversationId: target.conversationId, careCycleId: target.careCycleId)
    }

    public func consumePendingPushDeepLinkIfNeeded() {
        guard isAuthenticated, crmAccessLoaded else { return }
        guard let target = pushNotificationManager.consumePendingDeepLink() else { return }
        guard canOperateCrmInbox else { return }
        openNativeCrmInbox(conversationId: target.conversationId, careCycleId: target.careCycleId)
    }

    // MARK: - Asset Handover APNs Routing, "Tài sản của tôi" Sheet & BoD/Admin Episode Deletion (PR #142)

    public func handleIncomingAssetPushDeepLink(_ payload: AssetPushPayload) {
        if isAuthenticated && currentUser?.isPartner == true {
            pushNotificationManager.clearPendingAssetDeepLink()
            return
        }
        guard PushNotificationContract.matchesActiveServerHost(
            payloadServerHost: payload.serverHost,
            activeBaseUrl: repository.httpClient.baseUrl
        ) else {
            pushNotificationManager.clearPendingAssetDeepLink()
            return
        }
        guard isAuthenticated else {
            // Cold-start before bootstrap finishes: keep queued until `onAuthenticatedSessionEstablished`.
            return
        }
        pushNotificationManager.clearPendingAssetDeepLink()
        Task {
            await openMyAssetsSheet(
                highlightHoldingId: payload.holdingId,
                highlightAssetId: payload.assetId
            )
        }
    }

    public func consumePendingAssetPushDeepLinkIfNeeded() {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        guard let payload = pushNotificationManager.consumePendingAssetDeepLink() else { return }
        guard PushNotificationContract.matchesActiveServerHost(
            payloadServerHost: payload.serverHost,
            activeBaseUrl: repository.httpClient.baseUrl
        ) else {
            return
        }
        Task {
            await openMyAssetsSheet(
                highlightHoldingId: payload.holdingId,
                highlightAssetId: payload.assetId
            )
        }
    }

    private func handleForegroundAssetPush(_ payload: AssetPushPayload) async {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        guard PushNotificationContract.matchesActiveServerHost(
            payloadServerHost: payload.serverHost,
            activeBaseUrl: repository.httpClient.baseUrl
        ) else {
            return
        }
        if isMyAssetsSheetPresented {
            await refreshMyAssetsAll()
        }
        await loadHomeSummary(fresh: true)
    }

    public func openMyAssetsSheet(
        initialTab: String = "HOLDINGS",
        highlightHoldingId: String? = nil,
        highlightAssetId: String? = nil
    ) async {
        guard isAuthenticated, currentUser?.isPartner != true else { return }
        myAssetsSelectedTab = initialTab.uppercased() == "NOTIFICATIONS" ? "NOTIFICATIONS" : "HOLDINGS"
        myAssetsHighlightedHoldingId = highlightHoldingId
        myAssetsHighlightedAssetId = highlightAssetId
        myAssetsError = nil
        isMyAssetsSheetPresented = true
        await refreshMyAssetsAll()
    }

    public func refreshMyAssetsAll() async {
        guard let token = captureSessionToken(), isAuthenticated, currentUser?.isPartner != true else { return }
        myAssetsLoading = true
        myAssetsNotificationsLoading = true
        myAssetsError = nil

        async let holdingsRes = assetHoldingsService.fetchPersonHoldings()
        async let notifsRes = assetHoldingsService.fetchNotifications(limit: 30)
        let (holdingsOutcome, notifsOutcome) = await (holdingsRes, notifsRes)
        guard !Task.isCancelled, isSessionValid(token) else { return }

        myAssetsLoading = false
        myAssetsNotificationsLoading = false

        switch holdingsOutcome {
        case .success(let data, _):
            myAssetsHoldingsData = data
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return
            }
            if !holdingsOutcome.isCancelledRequest {
                myAssetsError = message
            }
        }

        switch notifsOutcome {
        case .success(let notifData, _):
            myAssetsNotifications = notifData.items
            myAssetsNotificationsUnreadCount = notifData.unreadCount
        case .failure:
            break
        }
    }

    public func acknowledgeAssetHolding(_ holding: AssetPersonHoldingItem) async -> Bool {
        guard let token = captureSessionToken(),
              isAuthenticated,
              currentUser?.isPartner != true,
              !myAssetsAcknowledgingHoldingIds.contains(holding.holdingId) else {
            return false
        }
        myAssetsAcknowledgingHoldingIds.insert(holding.holdingId)
        myAssetsError = nil
        let res = await assetHoldingsService.acknowledgeHolding(
            assetId: holding.assetId,
            holdingId: holding.holdingId,
            expectedVersion: holding.version
        )
        guard !Task.isCancelled, isSessionValid(token) else { return false }
        myAssetsAcknowledgingHoldingIds.remove(holding.holdingId)

        switch res {
        case .success:
            showBanner("Đã xác nhận nhận bàn giao tài sản \(holding.assetCode).")
            await refreshMyAssetsAll()
            await loadHomeSummary(fresh: true)
            return true
        case .failure(let message, let httpStatus, let errorCode, _):
            if handlePartnerClosureForbiddenIfNeeded(httpStatus: httpStatus, errorCode: errorCode) {
                return false
            }
            myAssetsError = message
            showBanner(message, isError: true)
            if httpStatus == 409 {
                await refreshMyAssetsAll()
                await loadHomeSummary(fresh: true)
            }
            return false
        }
    }

    public func markAssetNotificationRead(_ notificationId: String) async {
        guard let token = captureSessionToken(), isAuthenticated, currentUser?.isPartner != true else { return }
        let cleanId = notificationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        if let idx = myAssetsNotifications.firstIndex(where: { $0.notificationId == cleanId && !$0.isRead }) {
            let cur = myAssetsNotifications[idx]
            let nowIso = ISO8601DateFormatter().string(from: Date())
            myAssetsNotifications[idx] = AssetNotificationItem(
                notificationId: cur.notificationId,
                eventType: cur.eventType,
                title: cur.title,
                body: cur.body,
                assetId: cur.assetId,
                assetCode: cur.assetCode,
                assetDisplayName: cur.assetDisplayName,
                holdingId: cur.holdingId,
                deepLinkPath: cur.deepLinkPath,
                readAt: nowIso,
                isRead: true,
                createdAt: cur.createdAt
            )
            myAssetsNotificationsUnreadCount = max(0, myAssetsNotificationsUnreadCount - 1)
        }
        let res = await assetHoldingsService.markNotificationRead(notificationId: cleanId)
        guard !Task.isCancelled, isSessionValid(token) else { return }
        if case .failure = res {
            await refreshMyAssetsAll()
        }
    }

    public func markAllAssetNotificationsRead() async {
        guard let token = captureSessionToken(), isAuthenticated, currentUser?.isPartner != true else { return }
        let res = await assetHoldingsService.markAllNotificationsRead()
        guard !Task.isCancelled, isSessionValid(token) else { return }
        switch res {
        case .success:
            let nowIso = ISO8601DateFormatter().string(from: Date())
            myAssetsNotifications = myAssetsNotifications.map { cur in
                AssetNotificationItem(
                    notificationId: cur.notificationId,
                    eventType: cur.eventType,
                    title: cur.title,
                    body: cur.body,
                    assetId: cur.assetId,
                    assetCode: cur.assetCode,
                    assetDisplayName: cur.assetDisplayName,
                    holdingId: cur.holdingId,
                    deepLinkPath: cur.deepLinkPath,
                    readAt: cur.readAt ?? nowIso,
                    isRead: true,
                    createdAt: cur.createdAt
                )
            }
            myAssetsNotificationsUnreadCount = 0
            showBanner("Đã đánh dấu đã đọc tất cả thông báo tài sản.")
        case .failure(let message, _, _, _):
            showBanner(message, isError: true)
        }
    }

    public func refreshAssetNotifications(limit: Int = 30) async {
        guard let token = captureSessionToken(), isAuthenticated, currentUser?.isPartner != true else {
            myAssetsNotifications = []
            myAssetsNotificationsUnreadCount = 0
            myAssetsNotificationsLoading = false
            return
        }
        await runDeduplicatedSessionTask(key: "asset_notifications:\(limit)") { [weak self] innerToken in
            guard let self, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            let res = await self.assetHoldingsService.fetchNotifications(limit: limit)
            guard !Task.isCancelled, self.isSessionValid(innerToken), self.isSessionValid(token) else { return }
            if case .success(let notifData, _) = res {
                self.myAssetsNotifications = notifData.items
                self.myAssetsNotificationsUnreadCount = max(0, notifData.unreadCount)
            }
        }
    }

    public func adminDeleteWorkerEpisode(
        entryId: String,
        expectedVersion: Int,
        reason: String
    ) async -> (deleted: Bool, refreshedDetail: WorkerEntryDetail?, errorMessage: String?) {
        guard let token = captureSessionToken(), isAuthenticated, currentUser?.isPartner != true else {
            return (false, nil, "Phiên đăng nhập không hợp lệ.")
        }
        let openProfileWorkerId = selectedWorkerProfileDetail?.workerId ?? selectedWorkerDetail?.workerId
        let res = await directEntryService.adminDeleteWorkerEpisode(
            entryId: entryId,
            expectedVersion: expectedVersion,
            reason: reason
        )
        guard !Task.isCancelled, isSessionValid(token) else {
            return (false, nil, nil)
        }
        switch res {
        case .success:
            selectedWorkerDetail = nil
            showBanner("Đã xóa đợt làm việc thành công.")
            await loadWorkers(resetPage: true, force: true)
            if let wId = openProfileWorkerId?.trimmingCharacters(in: .whitespacesAndNewlines),
               !wId.isEmpty,
               selectedWorkerProfileDetail != nil {
                await loadWorkerProfileDetail(workerId: wId, includeRevisions: true)
            }
            return (true, nil, nil)
        case .failure(let message, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if httpStatus == 409 || codeUpper == "EPISODE_VERSION_CONFLICT" {
                var latest: WorkerEntryDetail? = nil
                let detailRes = await directEntryService.fetchWorkerEntryDetail(entryId: entryId)
                if case .success(let reloaded, _) = detailRes {
                    latest = reloaded
                }
                return (false, latest, message)
            }
            return (false, nil, message)
        }
    }

    private func applyOptimisticBadgeAfterReadingConversation(previousUnread: Int) {
        if isUnfilteredFullCrmInboxLoaded && canOperateCrmInbox {
            serverCrmUnreadBadgeCount = crmInboxEffectiveUnreadTotalCount
        } else if previousUnread > 0, let known = serverCrmUnreadBadgeCount {
            serverCrmUnreadBadgeCount = max(0, known - previousUnread)
        }
    }

    private func handleForegroundActiveConversationPush(_ payload: CrmPushPayload) async {
        if let unread = payload.unreadCount {
            serverCrmUnreadBadgeCount = max(0, unread)
        }
        guard canOperateCrmInbox,
              let convId = payload.conversationId,
              crmInboxSelectedConversationId?.caseInsensitiveCompare(convId) == .orderedSame else {
            return
        }
        await loadCrmInboxThread(conversationId: convId, silent: true)
    }

    private func handleForegroundBackgroundConversationPush(_ payload: CrmPushPayload) async {
        if let unread = payload.unreadCount {
            serverCrmUnreadBadgeCount = max(0, unread)
            await syncAppIconBadgeAsync()
        }
        guard canOperateCrmInbox else { return }
        await loadCrmInboxConversations(reset: true, silent: true)
    }

    private func handleSilentPushSync(_ payload: CrmPushPayload) async {
        if let unread = payload.unreadCount {
            serverCrmUnreadBadgeCount = max(0, unread)
        }
        guard canOperateCrmInbox else { return }
        if let convId = payload.conversationId, let readIso = payload.sentAt, syncCrmInboxReadStoreScopeIfNeeded() {
            let prev = crmInboxLocalReadStore.watermarkEpoch(for: convId)
            let next = crmInboxLocalReadStore.markRead(conversationId: convId, serverTimestamps: [readIso])
            if next != prev {
                crmInboxReadRevision &+= 1
            }
        }
        guard isAppSceneActive else { return }
        if let activeId = crmInboxSelectedConversationId {
            await loadCrmInboxThread(conversationId: activeId, silent: true)
        }
        await loadCrmInboxConversations(reset: true, silent: true)
    }

    private func handleQuickReplySucceeded(
        conversationId: String,
        result: CrmInboxSendMessageResult,
        payload: CrmPushPayload?
    ) async -> Bool {
        guard isAuthenticated, canOperateCrmInbox else {
            // Cold-launch / unbootstrapped background wake: let PushNotificationManager safely compute badge from payload.unreadCount.
            return false
        }
        let prevConvUnread = crmInboxConversations.first(where: {
            $0.conversationId.caseInsensitiveCompare(conversationId) == .orderedSame
        }).map { effectiveCrmInboxUnreadCount(for: $0) } ?? 0
        if syncCrmInboxReadStoreScopeIfNeeded() {
            let prev = crmInboxLocalReadStore.watermarkEpoch(for: conversationId)
            let next = crmInboxLocalReadStore.markRead(
                conversationId: conversationId,
                serverTimestamps: [result.message?.createdAt, payload?.sentAt]
            )
            if next != prev {
                crmInboxReadRevision &+= 1
            }
        }
        if crmInboxSelectedConversationId?.caseInsensitiveCompare(conversationId) == .orderedSame {
            await loadCrmInboxThread(conversationId: conversationId, silent: true)
        }
        if isUnfilteredFullCrmInboxLoaded {
            await loadCrmInboxConversations(reset: true, silent: true)
        } else {
            if let payloadUnread = payload?.unreadCount {
                serverCrmUnreadBadgeCount = max(0, payloadUnread - 1)
            } else if prevConvUnread > 0, let known = serverCrmUnreadBadgeCount {
                serverCrmUnreadBadgeCount = max(0, known - prevConvUnread)
            } else if let known = serverCrmUnreadBadgeCount {
                serverCrmUnreadBadgeCount = max(0, known - 1)
            } else {
                serverCrmUnreadBadgeCount = max(0, pushNotificationManager.lastSyncedBadgeCount - 1)
            }
            await syncAppIconBadgeAsync()
        }
        return true
    }

    private func syncCrmInboxServerReadWatermarkBestEffort(
        conversationId: String,
        thread: CrmInboxThreadDetail,
        token: SessionRequestToken
    ) async {
        guard canOperateCrmInbox,
              !Task.isCancelled,
              isSessionValid(token),
              let cleanId = CrmContract.normalizeUuid(conversationId) else {
            return
        }

        let readThroughIso: String
        if let latestServerIso = CrmInboxContract.latestServerIsoTimestamp(for: thread) {
            readThroughIso = latestServerIso
        } else if (thread.conversation?.unreadCount ?? 0) > 0 {
            readThroughIso = CrmInboxContract.formatIsoUtc(Date())
        } else {
            return
        }

        let scope = crmInboxLocalReadStore.currentScopeKey
            ?? CrmInboxLocalReadStore.normalizeServerHost(repository.httpClient.baseUrl)
        let dedupeKey = "\(scope)|\(cleanId.lowercased())"
        let incomingEpoch = CrmInboxContract.parseIsoEpoch(readThroughIso) ?? 0
        if let prevEpoch = crmInboxLastSyncedReadThroughByScopeConv[dedupeKey],
           incomingEpoch <= prevEpoch + 1e-7 {
            return
        }
        let inFlightKey = "\(dedupeKey)|\(readThroughIso)"
        guard crmInboxInFlightReadSyncKeys.insert(inFlightKey).inserted else {
            return
        }
        defer {
            crmInboxInFlightReadSyncKeys.remove(inFlightKey)
        }

        let readRes = await crmInboxService.markConversationRead(
            conversationId: cleanId,
            readThroughAt: readThroughIso
        )
        guard !Task.isCancelled, isSessionValid(token) else { return }

        switch readRes {
        case .success(let readResult, _):
            let existing = crmInboxLastSyncedReadThroughByScopeConv[dedupeKey] ?? 0
            if incomingEpoch > existing {
                crmInboxLastSyncedReadThroughByScopeConv[dedupeKey] = incomingEpoch
            }
            if let serverUnread = readResult.unreadCount {
                serverCrmUnreadBadgeCount = max(0, serverUnread)
                await syncAppIconBadgeAsync()
            }
        case .failure(_, let httpStatus, let errorCode, _):
            let codeUpper = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            // Suppress tight-loop retries only when the endpoint is absent (404 NOT_FOUND);
            // transient network/5xx errors remain uncommitted so the next open/poll retries cleanly.
            if httpStatus == 404 && (codeUpper.isEmpty || codeUpper == "NOT_FOUND") {
                let existing = crmInboxLastSyncedReadThroughByScopeConv[dedupeKey] ?? 0
                if incomingEpoch > existing {
                    crmInboxLastSyncedReadThroughByScopeConv[dedupeKey] = incomingEpoch
                }
            }
        }
    }
}
