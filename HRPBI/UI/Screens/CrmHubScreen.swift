import SwiftUI
import UIKit

// MARK: - CRM Hub Screen (Visual Calm — PR #99 Native iOS)

public struct CrmHubScreen: View {
    @ObservedObject public var viewModel: MiniBiViewModel

    @State private var searchText: String = ""
    @State private var isFilterSheetPresented: Bool = false
    @State private var isCreateLeadSheetPresented: Bool = false
    @State private var isHandoffsAndDisputesSheetPresented: Bool = false
    @State private var handoffsAndDisputesInitialTab: CrmHandoffDisputeTab = .handoffs
    @State private var isSavedPresetsSheetPresented: Bool = false
    @State private var isLeadDetailSheetPresented: Bool = false
    @State private var activeLeadDetailCycleId: String? = nil
    @State private var pendingLeadCycleIdAfterInboxDismiss: String? = nil
    @State private var didInitialLoad: Bool = false

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    private var theme: MiniBiThemePalette {
        viewModel.selectedTheme
    }

    private var visibleSubTabs: [CrmHubSubTab] {
        var tabs: [CrmHubSubTab] = []
        if viewModel.crmAccess.canOperateLeads || viewModel.crmAccess.isManagerOrAdmin {
            tabs.append(contentsOf: [.profiles, .inbox])
        }
        if viewModel.crmAccess.isManagerOrAdmin
            || viewModel.crmAccess.canViewBodAnalytics
            || viewModel.crmAccess.hasDisputeResolverAccess {
            tabs.append(.manage)
        }
        return tabs
    }

    private var effectiveSubTab: CrmHubSubTab {
        if visibleSubTabs.contains(viewModel.crmSelectedSubTab) {
            return viewModel.crmSelectedSubTab
        }
        return visibleSubTabs.first ?? .manage
    }

    private var subTabBinding: Binding<CrmHubSubTab> {
        Binding(
            get: { effectiveSubTab },
            set: { newTab in
                viewModel.crmSelectedSubTab = newTab
                if newTab == .inbox && viewModel.canOperateCrmInbox {
                    Task { await viewModel.loadCrmInboxConversations(reset: true) }
                } else if newTab == .manage && viewModel.crmAccess.hasDisputeResolverAccess && !viewModel.crmAccess.isPureBodViewer {
                    Task {
                        await viewModel.loadCrmDisputes(page: 1)
                        await viewModel.loadCrmHandoffs()
                    }
                }
            }
        )
    }

    private var rootQuickLogBinding: Binding<CrmCareCycleItem?> {
        Binding(
            get: {
                (isLeadDetailSheetPresented || viewModel.crmInboxSelectedConversationId != nil)
                    ? nil
                    : viewModel.crmQuickLogTarget
            },
            set: { newValue in
                if !isLeadDetailSheetPresented && viewModel.crmInboxSelectedConversationId == nil {
                    viewModel.crmQuickLogTarget = newValue
                }
            }
        )
    }

    private var rootInboxThreadBinding: Binding<CrmIdentifiableConversationTarget?> {
        Binding(
            get: {
                guard !isLeadDetailSheetPresented,
                      let convId = viewModel.crmInboxSelectedConversationId,
                      !convId.isEmpty else {
                    return nil
                }
                return CrmIdentifiableConversationTarget(conversationId: convId)
            },
            set: { newValue in
                if !isLeadDetailSheetPresented {
                    if let nextId = newValue?.conversationId {
                        viewModel.crmInboxSelectedConversationId = nextId
                    } else {
                        viewModel.closeCrmInboxThread()
                    }
                }
            }
        )
    }

    private var rootConvertBinding: Binding<CrmCareCycleItem?> {
        Binding(
            get: { isLeadDetailSheetPresented ? nil : viewModel.crmConvertTarget },
            set: { newValue in
                if !isLeadDetailSheetPresented {
                    viewModel.crmConvertTarget = newValue
                }
            }
        )
    }

    private var activeAdvancedFilterCount: Int {
        let q = viewModel.crmQuery
        var count = 0
        if q.stage != nil { count += 1 }
        if q.sourceChannel != nil { count += 1 }
        if q.targetProjectId != nil { count += 1 }
        if q.targetIndustrialParkId != nil { count += 1 }
        if q.campaignId != nil { count += 1 }
        if !q.tagIds.isEmpty { count += 1 }
        if !viewModel.crmAccess.isAgentOnly {
            if q.scheduleFilter != nil || q.onlyOverdue { count += 1 }
            if q.assignedAppUserId != nil { count += 1 }
            if q.onlyStopCareProposed { count += 1 }
            if q.stopCareReasonCode != nil { count += 1 }
        } else if let sched = q.scheduleFilter, sched != .overdue && sched != .today {
            count += 1
        }
        if q.onlyNewInbound { count += 1 }
        if q.onlyReappliedDnc { count += 1 }
        if q.onlyWithPhone != nil { count += 1 }
        if q.sourceBranchId != nil { count += 1 }
        if q.sourceChannelAccountId != nil { count += 1 }
        return count
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            SemanticColors.canvasCalm
                .ignoresSafeArea()

            contentBody

            if shouldShowCreateFab {
                HrpCompactFab(
                    title: "Thêm Lead",
                    systemImage: "plus",
                    backgroundColor: theme.primary,
                    accessibilityId: "crm_create_lead_fab"
                ) {
                    viewModel.crmMutationError = nil
                    isCreateLeadSheetPresented = true
                }
                .padding(.trailing, 16)
                .padding(.bottom, 16)
            }
        }
        .dismissKeyboardOnTapOutside()
        .task {
            await bootstrapCrmScreen()
        }
        .onAppear {
            searchText = viewModel.crmQuery.search ?? ""
            if viewModel.crmSelectedLeadDetail != nil {
                activeLeadDetailCycleId = viewModel.crmSelectedLeadDetail?.cycle.careCycleId
                isLeadDetailSheetPresented = true
            }
        }
        .onChange(of: viewModel.crmSelectedLeadDetail?.cycle.careCycleId) { newId in
            if let newId, !newId.isEmpty {
                activeLeadDetailCycleId = newId
                isLeadDetailSheetPresented = true
            }
        }
        .sheet(isPresented: $isFilterSheetPresented) {
            CrmFilterSheet(
                viewModel: viewModel,
                onOpenSavedPresets: {
                    isFilterSheetPresented = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        isSavedPresetsSheetPresented = true
                    }
                }
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: $isCreateLeadSheetPresented) {
            CrmCreateLeadSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(item: rootQuickLogBinding) { lead in
            CrmQuickLogSheet(viewModel: viewModel, lead: lead)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(item: rootConvertBinding) { lead in
            CrmConvertLeadSheet(viewModel: viewModel, lead: lead)
                .id(lead.careCycleId)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: $isLeadDetailSheetPresented, onDismiss: {
            activeLeadDetailCycleId = nil
            viewModel.crmSelectedLeadDetail = nil
            viewModel.crmLeadDetailError = nil
        }) {
            CrmLeadDetailSheet(
                viewModel: viewModel,
                careCycleId: activeLeadDetailCycleId ?? viewModel.crmSelectedLeadDetail?.cycle.careCycleId ?? "",
                onSwitchLeadDetail: { nextCycleId in
                    openLeadDetail(careCycleId: nextCycleId)
                }
            )
            .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: $isHandoffsAndDisputesSheetPresented) {
            CrmHandoffsAndDisputesSheet(
                viewModel: viewModel,
                initialTab: handoffsAndDisputesInitialTab
            )
            .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: $isSavedPresetsSheetPresented) {
            CrmSavedPresetsSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(item: rootInboxThreadBinding, onDismiss: {
            if let pendingCycleId = pendingLeadCycleIdAfterInboxDismiss {
                pendingLeadCycleIdAfterInboxDismiss = nil
                openLeadDetail(careCycleId: pendingCycleId)
            }
        }) { target in
            CrmInboxThreadSheet(
                viewModel: viewModel,
                conversationId: target.conversationId,
                onRequestOpenLeadDetail: { cycleId in
                    pendingLeadCycleIdAfterInboxDismiss = cycleId
                    viewModel.closeCrmInboxThread()
                }
            )
            .hrpSheetPresentation(detents: [.large])
        }
    }

    private var shouldShowCreateFab: Bool {
        !viewModel.isCrmUnavailable
            && viewModel.crmAccessLoaded
            && viewModel.crmAccess.canAccess
            && !viewModel.crmAccess.isPureBodViewer
            && viewModel.crmAccess.canOperateLeads
            && effectiveSubTab == .profiles
    }

    @ViewBuilder
    private var contentBody: some View {
        if viewModel.isCrmUnavailable {
            crmUnavailableView
        } else if !viewModel.crmAccessLoaded {
            crmLoadingAccessView
        } else if !viewModel.crmAccess.canAccess {
            crmNoAccessView
        } else if viewModel.crmAccess.isPureBodViewer {
            CrmBodExecutiveSummaryView(viewModel: viewModel)
        } else {
            VStack(spacing: 0) {
                if let branchBadge = viewModel.crmAccess.branchLeaderBadgeText {
                    HStack(spacing: 6) {
                        Image(systemName: "building.2.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(Color(hex: 0x1D4ED8))
                        Text(branchBadge)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(Color(hex: 0x1D4ED8))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color(hex: 0xEFF6FF))
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Color(hex: 0xBFDBFE))
                            .frame(height: 0.75)
                    }
                    .accessibilityIdentifier("crm_branch_leader_badge")
                }

                HrpUnderlineTabs(
                    items: visibleSubTabs,
                    selection: subTabBinding,
                    title: { $0.titleVi },
                    badgeCount: { tab in
                        if tab == .inbox {
                            if viewModel.crmAccess.isManagerOrAdmin {
                                let unassigned = viewModel.crmInboxBucketCounts.needsAssignment
                                return unassigned > 0 ? unassigned : nil
                            }
                            let unreadThreads = viewModel.crmInboxEffectiveUnreadThreadCount
                            return unreadThreads > 0 ? unreadThreads : nil
                        }
                        if tab == .manage {
                            let openCount = viewModel.crmDisputes.filter { $0.status == .open }.count
                            return openCount > 0 ? openCount : nil
                        }
                        return nil
                    },
                    accentColor: theme.primary,
                    scrollable: false,
                    accessibilityIdPrefix: "crm_subtab"
                )

                switch effectiveSubTab {
                case .profiles:
                    profilesTabBody
                case .inbox:
                    CrmInboxTabView(
                        viewModel: viewModel,
                        onOpenLeadDetail: { cycleId in
                            openLeadDetail(careCycleId: cycleId)
                        }
                    )
                case .manage:
                    manageBridgeTabBody
                }
            }
        }
    }

    // MARK: - Bootstrap

    private func bootstrapCrmScreen() async {
        if !viewModel.crmAccessLoaded && !viewModel.isCrmUnavailable {
            await viewModel.loadCrmAccess()
        }
        guard !viewModel.isCrmUnavailable,
              viewModel.crmAccess.canAccess,
              !viewModel.crmAccess.isPureBodViewer else {
            return
        }
        if viewModel.crmAccess.isAgentOnly {
            viewModel.crmQuery.poolView = .mine
        } else if viewModel.crmQuery.poolView == nil {
            viewModel.crmQuery.poolView = .mine
        }

        if !didInitialLoad {
            didInitialLoad = true
            async let catalogsTask: Void = viewModel.loadCrmCatalogs()
            async let handoffsTask: Void = viewModel.loadCrmHandoffs()
            _ = await (catalogsTask, handoffsTask)
            if viewModel.crmAccess.canOperateLeads {
                async let leadsTask: Void = viewModel.loadCrmLeads(reset: true)
                async let presetsTask: Void = viewModel.loadCrmPolicyAndPresets()
                async let inboxTask: Void = viewModel.loadCrmInboxConversations(reset: true, silent: true)
                _ = await (leadsTask, presetsTask, inboxTask)
            }
            if viewModel.crmAccess.canOperateLeads || viewModel.crmAccess.hasDisputeResolverAccess {
                await viewModel.loadCrmDisputes(page: 1)
            }
        }
    }

    // MARK: - Unavailable / Loading / Denied States

    private var crmUnavailableView: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "info.circle")
                    .font(.system(size: 38, weight: .regular))
                    .foregroundColor(SemanticColors.textMuted)
                Text("Phân hệ CRM chưa bật trên máy chủ này")
                    .font(.headline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Máy chủ hiện tại chưa kích hoạt tính năng chăm sóc ứng viên CRM. Các phân hệ khác vẫn hoạt động bình thường.")
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    HapticsManager.lightImpact()
                    Task {
                        viewModel.crmService.resetCapabilityCache()
                        viewModel.isCrmUnavailable = false
                        viewModel.crmAccessLoaded = false
                        await bootstrapCrmScreen()
                    }
                } label: {
                    Text("Kiểm tra lại")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(SemanticColors.chipIdleText)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 40)
                        .background(SemanticColors.chipIdleBg)
                        .clipShape(Capsule())
                }
                .buttonStyle(HrpPressableButtonStyle())
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .hrpCardSurface(
                cornerRadius: HrpDesignTokens.radiusCard,
                fill: .white,
                borderColor: SemanticColors.cardHairline,
                lineWidth: 0.5,
                showShadow: false
            )
            .padding(.horizontal, 16)
            .padding(.top, 24)
        }
    }

    private var crmLoadingAccessView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(theme.primary)
            Text("Đang kiểm tra quyền truy cập CRM...")
                .font(.subheadline)
                .foregroundColor(SemanticColors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var crmNoAccessView: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 34))
                    .foregroundColor(SemanticColors.textMuted)
                Text("Chưa được cấp quyền CRM")
                    .font(.headline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                Text("Tài khoản hiện tại chưa thuộc nhóm sử dụng phân hệ CRM. Nếu bạn là Quản lý dự án, vẫn có thể xem phiếu bàn giao chờ tiếp nhận.")
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    handoffsAndDisputesInitialTab = .handoffs
                    isHandoffsAndDisputesSheetPresented = true
                    Task { await viewModel.loadCrmHandoffs() }
                } label: {
                    Text("Xem hồ sơ chờ tiếp nhận")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(theme.primary)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 42)
                        .background(SemanticColors.chipSelectedBg)
                        .clipShape(Capsule())
                }
                .buttonStyle(HrpPressableButtonStyle())
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .hrpCardSurface(
                cornerRadius: HrpDesignTokens.radiusCard,
                fill: .white,
                borderColor: SemanticColors.cardHairline,
                lineWidth: 0.5,
                showShadow: false
            )
            .padding(16)
        }
    }

    // MARK: - Tab 1: Hồ sơ (Visual Calm Decluttered Layout)

    private var profilesTabBody: some View {
        VStack(spacing: 0) {
            searchAndToolbarRow
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Color.white)

            quickFilterChipStrip
                .padding(.bottom, 8)
                .background(Color.white)

            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)

            if viewModel.crmViewMode == .kanban {
                kanbanBoardView
            } else {
                leadsListView
            }
        }
    }

    private var searchAndToolbarRow: some View {
        HStack(spacing: 8) {
            // Single tonal search bar (#F1F3F7)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(SemanticColors.textMuted)
                TextField("Tìm tên, SĐT, mã NLĐ...", text: $searchText)
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textPrimary)
                    .submitLabel(.search)
                    .onSubmit {
                        applySearchQuery()
                    }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        applySearchQuery()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(SemanticColors.textMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Xóa từ khóa tìm kiếm")
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(SemanticColors.chipIdleBg)
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

            // Integrated Filter button with orange count badge
            Button {
                HapticsManager.selection()
                isFilterSheetPresented = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 15, weight: .semibold))
                    if activeAdvancedFilterCount > 0 {
                        Text("\(activeAdvancedFilterCount)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(theme.primary))
                    }
                }
                .foregroundColor(activeAdvancedFilterCount > 0 ? SemanticColors.chipSelectedText : SemanticColors.chipIdleText)
                .padding(.horizontal, 10)
                .frame(minWidth: 38, minHeight: 38)
                .background(activeAdvancedFilterCount > 0 ? SemanticColors.chipSelectedBg : SemanticColors.chipIdleBg)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityLabel("Bộ lọc CRM")
            .accessibilityIdentifier("crm_filter_button")

            // List / Kanban toggle
            Button {
                HapticsManager.selection()
                let next: CrmLeadsViewMode = (viewModel.crmViewMode == .list) ? .kanban : .list
                viewModel.setCrmViewMode(next)
            } label: {
                Image(systemName: viewModel.crmViewMode == .list ? "rectangle.split.3x1" : "list.bullet")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(SemanticColors.chipIdleText)
                    .frame(width: 38, height: 38)
                    .background(SemanticColors.chipIdleBg)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityLabel(viewModel.crmViewMode == .list ? "Chuyển bảng cột" : "Chuyển danh sách")
            .accessibilityIdentifier("crm_view_mode_toggle")

            // Overflow actions menu
            Menu {
                Button {
                    handoffsAndDisputesInitialTab = .disputes
                    isHandoffsAndDisputesSheetPresented = true
                    Task {
                        await viewModel.loadCrmDisputes(page: 1)
                        await viewModel.loadCrmHandoffs()
                    }
                } label: {
                    Label("Khiếu nại ghi công", systemImage: "exclamationmark.bubble")
                }

                Button {
                    handoffsAndDisputesInitialTab = .handoffs
                    isHandoffsAndDisputesSheetPresented = true
                    Task { await viewModel.loadCrmHandoffs() }
                } label: {
                    let count = viewModel.crmHandoffs?.actionableTotalCount ?? 0
                    Label(
                        count > 0 ? "Chờ tiếp nhận dự án (\(count))" : "Chờ tiếp nhận dự án",
                        systemImage: "tray.and.arrow.down"
                    )
                }

                Button {
                    isSavedPresetsSheetPresented = true
                    Task { await viewModel.loadCrmPolicyAndPresets() }
                } label: {
                    Label("Bộ lọc đã lưu", systemImage: "bookmark")
                }

                Divider()

                Button {
                    Task { await refreshAllProfilesData() }
                } label: {
                    Label("Tải lại", systemImage: "arrow.clockwise")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(SemanticColors.chipIdleText)
                    .frame(width: 38, height: 38)
                    .background(SemanticColors.chipIdleBg)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .accessibilityLabel("Tùy chọn CRM")
            .accessibilityIdentifier("crm_overflow_menu")
        }
    }

    private var quickFilterChipStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if viewModel.crmAccess.isAgentOnly {
                    // Agent-only: hard-locked to MINE pool, max 1 thin strip (Tất cả | Quá hạn | Hôm nay)
                    let activeSchedule = viewModel.crmQuery.scheduleFilter
                    HrpTonalChip(
                        title: "Tất cả",
                        isSelected: activeSchedule == nil && !viewModel.crmQuery.onlyOverdue,
                        accessibilityId: "crm_agent_chip_all"
                    ) {
                        viewModel.crmQuery.poolView = .mine
                        viewModel.crmQuery.scheduleFilter = nil
                        viewModel.crmQuery.onlyOverdue = false
                        Task { await viewModel.loadCrmLeads(reset: true) }
                    }

                    HrpTonalChip(
                        title: "Quá hạn",
                        isSelected: activeSchedule == .overdue || viewModel.crmQuery.onlyOverdue,
                        accessibilityId: "crm_agent_chip_overdue"
                    ) {
                        viewModel.crmQuery.poolView = .mine
                        viewModel.crmQuery.scheduleFilter = .overdue
                        viewModel.crmQuery.onlyOverdue = false
                        Task { await viewModel.loadCrmLeads(reset: true) }
                    }

                    HrpTonalChip(
                        title: "Hôm nay",
                        isSelected: activeSchedule == .today,
                        accessibilityId: "crm_agent_chip_today"
                    ) {
                        viewModel.crmQuery.poolView = .mine
                        viewModel.crmQuery.scheduleFilter = .today
                        viewModel.crmQuery.onlyOverdue = false
                        Task { await viewModel.loadCrmLeads(reset: true) }
                    }
                } else {
                    // Manager / Admin: 4 pool chips (Của tôi | Kho chung | Đã giao | Ngừng chăm sóc)
                    let currentPool = viewModel.crmQuery.poolView ?? .mine
                    let poolSpecs: [(pool: CrmPoolView, label: String, id: String)] = [
                        (.mine, "Của tôi", "crm_pool_mine"),
                        (.commonPool, "Kho chung", "crm_pool_common"),
                        (.assigned, "Đã giao", "crm_pool_assigned"),
                        (.stopCare, "Ngừng chăm sóc", "crm_pool_stop_care")
                    ]
                    ForEach(poolSpecs, id: \.pool) { spec in
                        HrpTonalChip(
                            title: spec.label,
                            isSelected: currentPool == spec.pool,
                            accessibilityId: spec.id
                        ) {
                            viewModel.crmQuery.poolView = spec.pool
                            Task { await viewModel.loadCrmLeads(reset: true) }
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private var leadsListView: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                // Subtle count & active filter summary line
                HStack(spacing: 8) {
                    Text(
                        viewModel.crmLeadsTotal > 0
                            ? "Đang hiển thị \(viewModel.crmLeads.count) / \(viewModel.crmLeadsTotal) hồ sơ"
                            : "Danh sách hồ sơ CRM"
                    )
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textMuted)

                    Spacer()

                    if activeAdvancedFilterCount > 0 {
                        Button("Xóa bộ lọc") {
                            resetAdvancedFilters()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.primary)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.top, 2)

                if let err = viewModel.crmLeadsError, !err.isEmpty {
                    crmInlineErrorCard(message: err) {
                        Task { await viewModel.loadCrmLeads(reset: true) }
                    }
                }

                if viewModel.crmLeadsLoading && viewModel.crmLeads.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView()
                            .tint(theme.primary)
                        Text("Đang tải danh sách hồ sơ...")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                } else if viewModel.crmLeads.isEmpty {
                    crmEmptyLeadsCard
                } else {
                    ForEach(viewModel.crmLeads) { lead in
                        CrmLeadCardView(
                            lead: lead,
                            isAgentOnly: viewModel.crmAccess.isAgentOnly,
                            onTapCard: { openLeadDetail(careCycleId: lead.careCycleId) },
                            onTapCall: { phone in
                                viewModel.startCrmPhoneCall(lead: lead, phone: phone)
                            },
                            onTapQuickLog: {
                                viewModel.crmMutationError = nil
                                viewModel.crmQuickLogTarget = lead
                            }
                        )
                    }

                    if viewModel.crmLeadsHasMore {
                        HrpLoadMoreButton(
                            title: "Tải thêm hồ sơ",
                            loadedCount: viewModel.crmLeads.count,
                            totalCount: viewModel.crmLeadsTotal,
                            isLoading: viewModel.crmLeadsLoading,
                            theme: theme
                        ) {
                            Task { await viewModel.loadMoreCrmLeads() }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 88)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await refreshAllProfilesData()
            }
        }
    }

    private var crmEmptyLeadsCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 30))
                .foregroundColor(SemanticColors.textMuted)
            Text("Chưa có hồ sơ phù hợp")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(SemanticColors.textPrimary)
            Text("Thử đổi từ khóa tìm kiếm, nới lỏng bộ lọc hoặc nhấn Thêm Lead để tạo hồ sơ mới.")
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    // MARK: - Kanban Mode (4 Columns, Column 4 = "Chờ dự án tiếp nhận")

    private var kanbanBoardView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(CrmStage.kanbanStages) { stage in
                    let columnLeads = viewModel.crmLeads.filter { $0.stage == stage }
                    CrmKanbanColumnView(
                        stage: stage,
                        leads: columnLeads,
                        isAgentOnly: viewModel.crmAccess.isAgentOnly,
                        canManageCrm: viewModel.crmAccess.canManageCrm,
                        isBusy: viewModel.crmMutationBusy,
                        onTapLead: { lead in openLeadDetail(careCycleId: lead.careCycleId) },
                        onTapCall: { lead, phone in viewModel.startCrmPhoneCall(lead: lead, phone: phone) },
                        onTapQuickLog: { lead in
                            viewModel.crmMutationError = nil
                            viewModel.crmQuickLogTarget = lead
                        },
                        onQuickMoveStage: { lead, targetStage in
                            Task {
                                await viewModel.logCrmAttempt(
                                    careCycleId: lead.careCycleId,
                                    expectedVersion: lead.version,
                                    channel: .other,
                                    outcome: .other,
                                    nextStage: targetStage,
                                    note: "Chuyển giai đoạn sang \(CrmLabels.stageLabel(targetStage))"
                                )
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 88)
        }
    }

    // MARK: - Tab 3: Quản lý (Web Bridge + Actionable In-App Disputes)

    private var manageBridgeTabBody: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Web-only CRM Manage bridge card
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(SemanticColors.chipIdleBg)
                                .frame(width: 44, height: 44)
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Quản trị & Cấu hình CRM")
                                .font(.headline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Text("Chính sách bảo hộ · Phân bổ tự động · Báo cáo quản trị")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                        Spacer()
                    }

                    Text("Các thiết lập chính sách CRM, đợt tuyển, quy tắc phân bổ và bảng tổng hợp chuyên sâu được quản lý đầy đủ trên giao diện Web.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        HapticsManager.lightImpact()
                        viewModel.openWebPath(CrmContract.managementWebBridgePath)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "safari")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Mở trên Web")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("crm_manage_open_web_button")
                }
                .padding(16)
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    fill: .white,
                    borderColor: SemanticColors.cardHairline,
                    lineWidth: 0.5,
                    showShadow: false
                )

                // Directly actionable in-app Disputes section for Managers & Dispute Resolvers
                if viewModel.crmAccess.hasDisputeResolverAccess {
                    inAppDisputesQuickSection
                }

                crmQuickOperationalLinksCard
            }
            .padding(14)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.loadCrmHandoffs()
                if viewModel.crmAccess.hasDisputeResolverAccess {
                    await viewModel.loadCrmDisputes(page: 1)
                }
            }
        }
    }

    private var inAppDisputesQuickSection: some View {
        let openDisputes = viewModel.crmDisputes.filter { $0.status == .open }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Khiếu nại ghi công")
                        .font(.headline.weight(.semibold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Text("Xử lý trực tiếp trong ứng dụng (\(viewModel.crmDisputesTotal) hồ sơ)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textSecondary)
                }
                Spacer()
                Button {
                    handoffsAndDisputesInitialTab = .disputes
                    isHandoffsAndDisputesSheetPresented = true
                    Task { await viewModel.loadCrmDisputes(page: 1) }
                } label: {
                    Text("Mở toàn bộ")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(SemanticColors.chipSelectedBg)
                        .clipShape(Capsule())
                }
                .buttonStyle(HrpPressableButtonStyle())
            }

            if viewModel.crmDisputesLoading && viewModel.crmDisputes.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.85)
                    Text("Đang tải danh sách khiếu nại...")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                }
            } else if openDisputes.isEmpty {
                Text("Hiện không có khiếu nại ghi công nào đang chờ duyệt.")
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textSecondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(openDisputes.prefix(3)) { dispute in
                        Button {
                            handoffsAndDisputesInitialTab = .disputes
                            isHandoffsAndDisputesSheetPresented = true
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dispute.workerName ?? dispute.employeeCode)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(SemanticColors.textPrimary)
                                        .lineLimit(1)
                                    Text("\(dispute.projectName) · Người gửi: \(dispute.claimantDisplayName)")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textSecondary)
                                        .lineLimit(1)
                                    if !dispute.reason.isEmpty {
                                        Text(dispute.reason)
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.textMuted)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer(minLength: 6)
                                CrmSoftPill(
                                    label: CrmLabels.disputeStatusLabel(dispute.status),
                                    textColor: SemanticColors.warningText,
                                    bgColor: SemanticColors.warningBg
                                )
                            }
                            .padding(12)
                            .background(SemanticColors.canvasCalm)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    private var crmQuickOperationalLinksCard: some View {
        let handoffCount = viewModel.crmHandoffs?.actionableTotalCount ?? 0
        return VStack(spacing: 0) {
            Button {
                handoffsAndDisputesInitialTab = .handoffs
                isHandoffsAndDisputesSheetPresented = true
                Task { await viewModel.loadCrmHandoffs() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(theme.primary)
                        .frame(width: 28)
                    Text("Chờ tiếp nhận dự án")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(SemanticColors.textPrimary)
                    Spacer()
                    if handoffCount > 0 {
                        CrmSoftPill(
                            label: "\(handoffCount)",
                            textColor: SemanticColors.chipSelectedText,
                            bgColor: SemanticColors.chipSelectedBg
                        )
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)
                .padding(.leading, 52)

            Button {
                handoffsAndDisputesInitialTab = .disputes
                isHandoffsAndDisputesSheetPresented = true
                Task { await viewModel.loadCrmDisputes(page: 1) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.bubble")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(SemanticColors.warningText)
                        .frame(width: 28)
                    Text("Khiếu nại ghi công")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(SemanticColors.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)
                .padding(.leading, 52)

            Button {
                isSavedPresetsSheetPresented = true
                Task { await viewModel.loadCrmPolicyAndPresets() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "bookmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(SemanticColors.infoText)
                        .frame(width: 28)
                    Text("Bộ lọc đã lưu (\(viewModel.crmPresets.count))")
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    // MARK: - Actions

    private func applySearchQuery() {
        KeyboardDismissal.dismiss()
        let clean = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        viewModel.crmQuery.search = clean.isEmpty ? nil : clean
        Task { await viewModel.loadCrmLeads(reset: true) }
    }

    private func resetAdvancedFilters() {
        let preservedPool: CrmPoolView = viewModel.crmAccess.isAgentOnly ? .mine : (viewModel.crmQuery.poolView ?? .mine)
        let preservedSearch = viewModel.crmQuery.search
        var fresh = CrmLeadsQuery()
        fresh.poolView = preservedPool
        fresh.search = preservedSearch
        viewModel.crmQuery = fresh
        Task { await viewModel.loadCrmLeads(reset: true) }
    }

    private func refreshAllProfilesData() async {
        await viewModel.loadCrmCatalogs()
        await viewModel.loadCrmLeads(reset: true)
        await viewModel.loadCrmHandoffs()
        await viewModel.loadCrmPolicyAndPresets()
    }

    private func openLeadDetail(careCycleId: String) {
        activeLeadDetailCycleId = careCycleId
        viewModel.crmLeadDetailError = nil
        if viewModel.crmSelectedLeadDetail?.cycle.careCycleId != careCycleId {
            viewModel.crmSelectedLeadDetail = nil
        }
        isLeadDetailSheetPresented = true
        Task {
            await viewModel.loadCrmLeadDetail(careCycleId: careCycleId)
        }
    }

    private func crmInlineErrorCard(message: String, onRetry: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(SemanticColors.dangerText)
            Text(message)
                .font(.caption)
                .foregroundColor(SemanticColors.dangerText)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Thử lại", action: onRetry)
                .font(.caption.weight(.bold))
                .foregroundColor(SemanticColors.dangerText)
        }
        .padding(12)
        .background(SemanticColors.dangerBg)
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
    }
}

// MARK: - Pure BoD Executive Summary View (Zero PII, Zero /leads* Calls)

private struct CrmBodExecutiveSummaryView: View {
    @ObservedObject var viewModel: MiniBiViewModel

    var body: some View {
        let theme = viewModel.selectedTheme
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(SemanticColors.chipSelectedBg)
                                .frame(width: 44, height: 44)
                            Image(systemName: "chart.bar.doc.horizontal.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(theme.primary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tổng quan điều hành CRM")
                                .font(.headline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Text("Chế độ xem dành riêng cho Ban Giám đốc")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                        Spacer()
                    }

                    Text(CrmLabels.bodReadOnlyBannerLabel)
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 8) {
                        bodSummaryBullet(
                            icon: "shield.checkered",
                            text: "Ẩn toàn bộ thông tin cá nhân ứng viên (không hiển thị họ tên, số điện thoại hay giấy tờ định danh)."
                        )
                        bodSummaryBullet(
                            icon: "chart.line.uptrend.xyaxis",
                            text: "Theo dõi phễu chuyển đổi, hiệu suất đội ngũ tư vấn và tiến độ bàn giao dự án theo thời gian thực trên bản Web."
                        )
                        bodSummaryBullet(
                            icon: "lock.fill",
                            text: "Chỉ xem số liệu tổng hợp, không phát sinh thao tác chỉnh sửa hồ sơ vận hành."
                        )
                    }
                    .padding(12)
                    .background(SemanticColors.canvasCalm)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

                    Button {
                        HapticsManager.lightImpact()
                        viewModel.openWebPath("/crm")
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "safari")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Mở trên Web")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("crm_bod_open_web_button")
                }
                .padding(18)
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    fill: .white,
                    borderColor: SemanticColors.cardHairline,
                    lineWidth: 0.5,
                    showShadow: false
                )
            }
            .padding(16)
        }
    }

    private func bodSummaryBullet(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundColor(SemanticColors.textSecondary)
                .frame(width: 18, alignment: .center)
                .padding(.top, 2)
            Text(text)
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Lead Card (Visual Calm — Compact Inline Action Pills, Zero Full-Width Footer)

private struct CrmLeadCardView: View {
    let lead: CrmCareCycleItem
    let isAgentOnly: Bool
    let onTapCard: () -> Void
    let onTapCall: (String) -> Void
    let onTapQuickLog: () -> Void

    private var callablePhone: String? {
        guard let raw = lead.primaryPhone?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              !HrpMaskedPhone.isMasked(raw, phoneMaskedFlag: lead.phoneMasked),
              let normalized = CrmContract.normalizePhone(raw) else {
            return nil
        }
        return normalized
    }

    private var phoneDisplay: (text: String, isMuted: Bool) {
        let raw = lead.primaryPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if raw.isEmpty {
            return ("Chưa có SĐT", true)
        }
        if HrpMaskedPhone.isMasked(raw, phoneMaskedFlag: lead.phoneMasked) {
            return (HrpMaskedPhone.readOnlyDisplay(raw, phoneMaskedFlag: lead.phoneMasked), true)
        }
        return (raw, false)
    }

    private var inlineSubtitleParts: [String] {
        var parts: [String] = []
        if let code = (lead.workerCode ?? lead.linkedWorkerProfile?.workerCode)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !code.isEmpty {
            parts.append(code)
        }
        if lead.latestSourceChannel == .offboarding || lead.offboardingLastOffDate != nil {
            parts.append("NLĐ cũ đã nghỉ")
        } else if let channel = lead.latestSourceChannel {
            parts.append(CrmLabels.sourceChannelLabel(channel))
        }
        if !isAgentOnly, let origin = lead.offboardingOriginKind {
            let label = CrmLabels.offboardingOriginLabel(origin)
            if !parts.contains(label) {
                parts.append(label)
            }
        }
        return parts
    }

    private var resolvedProjectText: String? {
        if let project = (lead.targetProjectName ?? lead.offboardingLastProjectName)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !project.isEmpty {
            return project
        }
        return nil
    }

    private var resolvedDueText: String? {
        if let nextDue = lead.nextActionDueAt?.trimmingCharacters(in: .whitespacesAndNewlines),
           !nextDue.isEmpty {
            return "Hẹn: \(HrpDateFormatting.isoToDisplayDateTime(nextDue))"
        }
        return nil
    }

    private var hasProjectOrDue: Bool {
        resolvedProjectText != nil || resolvedDueText != nil
    }

    private var secondaryAlertBadge: (label: String, text: Color, bg: Color)? {
        if lead.hasOpenDispute {
            return ("Khiếu nại", SemanticColors.dangerText, SemanticColors.dangerBg)
        }
        if lead.hasMismatch {
            return ("Sai lệch tiếp nhận", SemanticColors.warningText, SemanticColors.warningBg)
        }
        if lead.doNotContact {
            return (CrmLabels.dncBadgeLabel, SemanticColors.dangerText, SemanticColors.dangerBg)
        }
        if lead.hasStopCareProposal {
            return ("Đề xuất ngừng", SemanticColors.warningText, SemanticColors.warningBg)
        }
        return nil
    }

    private var hasStatusBadges: Bool {
        lead.hasNewInboundTouch || secondaryAlertBadge != nil
    }

    var body: some View {
        let stageStyle = CrmVisualStyle.stageBadge(lead.stage)
        let fanpageBranchBadge = lead.fanpageBranchBadgeText
        let showUnconfiguredPageBadge = lead.unconfiguredFacebookPage
        let entryTypeChip = lead.leadListEntryTypeChipLabel
        let adsHeadline = lead.adsSummary.headline
        let hasAttributionBadges = fanpageBranchBadge != nil || showUnconfiguredPageBadge || entryTypeChip != nil

        VStack(alignment: .leading, spacing: 6) {
            // Upper tappable body -> Lead 360 Detail
            Button(action: onTapCard) {
                VStack(alignment: .leading, spacing: 6) {
                    // Line 1: Full name + 1 soft stage pill
                    HStack(alignment: .center, spacing: 8) {
                        Text(lead.fullName.isEmpty ? "Ứng viên chưa rõ tên" : lead.fullName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        CrmSoftPill(
                            label: stageStyle.label,
                            textColor: stageStyle.text,
                            bgColor: stageStyle.bg
                        )
                    }

                    // Line 2: Readable monospacedDigit phone + compact inline subtitle
                    HStack(spacing: 6) {
                        Text(phoneDisplay.text)
                            .font(.caption.weight(phoneDisplay.isMuted ? .regular : .semibold))
                            .monospacedDigit()
                            .foregroundColor(phoneDisplay.isMuted ? SemanticColors.textMuted : SemanticColors.textPrimary)
                            .lineLimit(1)

                        if !inlineSubtitleParts.isEmpty {
                            Text("·")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textMuted)
                            Text(inlineSubtitleParts.joined(separator: " · "))
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }

                    // Multi-Fanpage · Branch / Unconfigured Page / Entry-Type badges (PR #139 / PR #140)
                    if hasAttributionBadges {
                        HrpFlowLayout(spacing: 5, rowSpacing: 5) {
                            if let fanpageBranchBadge {
                                CrmSoftPill(
                                    label: fanpageBranchBadge,
                                    textColor: Color(hex: 0x1D4ED8),
                                    bgColor: Color(hex: 0xEFF6FF)
                                )
                            }
                            if showUnconfiguredPageBadge {
                                CrmSoftPill(
                                    label: "Page chưa gắn CN",
                                    textColor: SemanticColors.warningText,
                                    bgColor: SemanticColors.warningBg
                                )
                            }
                            if let entryTypeChip {
                                CrmSoftPill(
                                    label: entryTypeChip,
                                    textColor: Color(hex: 0x6D28D9),
                                    bgColor: Color(hex: 0xF5F3FF)
                                )
                            }
                        }
                    }

                    // Ads headline line placed immediately above the Project name when headline != nil
                    if let adsHeadline {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Image(systemName: "megaphone.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(SemanticColors.infoText)
                                Text("Quảng cáo: \(adsHeadline)")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(SemanticColors.infoText)
                                    .lineLimit(1)
                            }
                            if hasProjectOrDue || (lead.hasNewInboundTouch && secondaryAlertBadge != nil) {
                                HStack(spacing: 6) {
                                    if hasProjectOrDue {
                                        projectOrDueLabel
                                    }
                                    Spacer(minLength: 4)
                                    if lead.hasNewInboundTouch, let alert = secondaryAlertBadge {
                                        CrmSoftPill(
                                            label: alert.label,
                                            textColor: alert.text,
                                            bgColor: alert.bg
                                        )
                                        .fixedSize(horizontal: true, vertical: false)
                                    }
                                }
                            }
                        }
                    } else if (hasStatusBadges && hasProjectOrDue) || (lead.hasNewInboundTouch && secondaryAlertBadge != nil) {
                        // When status badges occupy the bottom row, show project / due date (and any secondary alert alongside Web/OA) above them
                        HStack(spacing: 6) {
                            if hasProjectOrDue {
                                projectOrDueLabel
                            }
                            Spacer(minLength: 4)
                            if lead.hasNewInboundTouch, let alert = secondaryAlertBadge {
                                CrmSoftPill(
                                    label: alert.label,
                                    textColor: alert.text,
                                    bgColor: alert.bg
                                )
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                    }

                    if !lead.tags.isEmpty {
                        tagsRow
                    }

                    // BI PR #161: Compact lead timestamps (Vào / Giao / Chạm) in Asia/Ho_Chi_Minh
                    let sourceIso: String? = {
                        if let s = lead.latestSourceAt?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                            return s
                        }
                        let c = lead.createdAt.trimmingCharacters(in: .whitespacesAndNewlines)
                        return c.isEmpty ? nil : c
                    }()
                    let sourceFormatted = CrmContract.formatHcmShortDateTime(sourceIso)
                    let sourceAge = CrmContract.formatHcmRelativeAge(sourceIso)
                    let assignedFormatted = CrmContract.formatHcmShortDateTime(lead.assignedAt)
                    let touchIso: String? = {
                        if let a = lead.lastAttemptAt?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty {
                            return a
                        }
                        if let m = lead.lastMeaningfulTouchAt?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty {
                            return m
                        }
                        return nil
                    }()
                    let touchFormatted = CrmContract.formatHcmShortDateTime(touchIso)
                    if sourceFormatted != nil || assignedFormatted != nil || touchFormatted != nil || lead.queueState == .assigned {
                        HrpFlowLayout(spacing: 8, rowSpacing: 2) {
                        if let sourceFormatted {
                                HStack(spacing: 3) {
                                    Image(systemName: "clock")
                                        .font(.system(size: 10))
                                    Text({
                                        if let sourceAge {
                                            return "Vào: \(sourceFormatted) (\(sourceAge))"
                                        }
                                        return "Vào: \(sourceFormatted)"
                                    }())
                                        .font(.caption2)
                                        .monospacedDigit()
                                }
                                .foregroundColor(SemanticColors.textMuted)
                            }
                            if let assignedFormatted {
                                Text("Giao: \(assignedFormatted)")
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            if let touchFormatted {
                                Text("Chạm: \(touchFormatted)")
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundColor(SemanticColors.textMuted)
                            } else if lead.queueState == .assigned {
                                Text("Chưa liên hệ")
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(SemanticColors.warningText)
                            }
                        }
                        .accessibilityIdentifier("crm_lead_timestamps_\(lead.careCycleId)")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Bottom inline row: at most 1 status pill (e.g. "Web/OA mới tương tác") OR project/due on the left,
            // and compact wrap-content [Gọi] + [Ghi nhanh] pills aligned right on the exact same horizontal row.
            HStack(alignment: .center, spacing: 6) {
                Button(action: onTapCard) {
                    HStack(alignment: .center, spacing: 6) {
                        if hasStatusBadges {
                            if lead.hasNewInboundTouch {
                                CrmSoftPill(
                                    label: CrmLabels.newInboundTouchWebOaBadgeLabel,
                                    textColor: Color(hex: 0x047857),
                                    bgColor: Color(hex: 0xECFDF5)
                                )
                                .fixedSize(horizontal: true, vertical: false)
                                .accessibilityIdentifier("crm_lead_inbound_badge_\(lead.careCycleId)")
                            } else if let alert = secondaryAlertBadge {
                                CrmSoftPill(
                                    label: alert.label,
                                    textColor: alert.text,
                                    bgColor: alert.bg
                                )
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        } else if adsHeadline == nil && hasProjectOrDue {
                            projectOrDueLabel
                        }
                        Spacer(minLength: 4)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                compactActionPills
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    @ViewBuilder
    private var projectOrDueLabel: some View {
        if let project = resolvedProjectText {
            Image(systemName: "building.2")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(SemanticColors.textMuted)
            Text(project)
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)
                .lineLimit(1)
        } else if let dueText = resolvedDueText {
            Image(systemName: "clock")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(SemanticColors.textMuted)
            Text(dueText)
                .font(.caption)
                .monospacedDigit()
                .foregroundColor(SemanticColors.textSecondary)
                .lineLimit(1)
        }
    }

    private var tagsRow: some View {
        HStack(spacing: 5) {
            ForEach(lead.tags.prefix(3)) { tag in
                let tagColors = CrmVisualStyle.tagColors(tag.colorKey)
                Text(tag.label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(tagColors.text)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(tagColors.bg))
                    .lineLimit(1)
            }
            if lead.tags.count > 3 {
                Text("+\(lead.tags.count - 3)")
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textMuted)
            }
        }
    }

    private var compactActionPills: some View {
        HStack(spacing: 6) {
            if let phone = callablePhone {
                Button {
                    HapticsManager.lightImpact()
                    onTapCall(phone)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Gọi")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundColor(Color(hex: 0x047857))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(Capsule().fill(Color(hex: 0xECFDF5)))
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.96))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("crm_lead_call_\(lead.careCycleId)")
            }

            Button {
                HapticsManager.selection()
                onTapQuickLog()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Ghi nhanh")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundColor(SemanticColors.chipIdleText)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(Capsule().fill(SemanticColors.chipIdleBg))
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.96))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier("crm_lead_quicklog_\(lead.careCycleId)")
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Kanban Column View

private struct CrmKanbanColumnView: View {
    let stage: CrmStage
    let leads: [CrmCareCycleItem]
    let isAgentOnly: Bool
    let canManageCrm: Bool
    let isBusy: Bool
    let onTapLead: (CrmCareCycleItem) -> Void
    let onTapCall: (CrmCareCycleItem, String) -> Void
    let onTapQuickLog: (CrmCareCycleItem) -> Void
    let onQuickMoveStage: (CrmCareCycleItem, CrmStage) -> Void

    private var movableTargets: [CrmStage] {
        let base = isAgentOnly ? CrmStage.agentMutableStages : CrmStage.mutableStages
        return base.filter { $0 != stage }
    }

    var body: some View {
        let style = CrmVisualStyle.stageBadge(stage)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(style.text)
                    .frame(width: 8, height: 8)
                Text(CrmLabels.stageLabel(stage))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text("\(leads.count)")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(style.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(style.bg))
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)

            if stage.isQuickMoveLocked {
                Text("Cột này cập nhật tự động theo quy trình tiếp nhận dự án.")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
                    .padding(.horizontal, 12)
            }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 8) {
                    if leads.isEmpty {
                        Text("Chưa có hồ sơ")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    } else {
                        ForEach(leads) { lead in
                            kanbanCard(for: lead)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
        }
        .frame(width: 288)
        .frame(maxHeight: .infinity)
        .background(Color.white.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                .stroke(SemanticColors.cardHairline, lineWidth: 0.5)
        )
    }

    private func kanbanCard(for lead: CrmCareCycleItem) -> some View {
        let canMove: Bool = !lead.stage.isQuickMoveLocked && lead.canQuickMoveStage(canManageCrm: canManageCrm)
        let fanpageBranchBadge: String? = lead.fanpageBranchBadgeText
        let showUnconfiguredPageBadge: Bool = lead.unconfiguredFacebookPage
        let entryTypeChip: String? = lead.leadListEntryTypeChipLabel
        let adsHeadline: String? = lead.adsSummary.headline
        let hasAttributionBadges: Bool = fanpageBranchBadge != nil || showUnconfiguredPageBadge || entryTypeChip != nil
        let callable: String? = {
            guard let raw = lead.primaryPhone?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty,
                  !HrpMaskedPhone.isMasked(raw, phoneMaskedFlag: lead.phoneMasked) else {
                return nil
            }
            return CrmContract.normalizePhone(raw)
        }()

        return VStack(alignment: .leading, spacing: 6) {
            Button {
                onTapLead(lead)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(lead.fullName.isEmpty ? "Ứng viên" : lead.fullName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        if lead.hasOpenDispute {
                            Image(systemName: "exclamationmark.bubble.fill")
                                .font(.caption)
                                .foregroundColor(SemanticColors.dangerText)
                        } else if lead.hasMismatch {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundColor(SemanticColors.warningText)
                        }
                    }

                    if let raw = lead.primaryPhone, !raw.isEmpty {
                        let isMasked = HrpMaskedPhone.isMasked(raw, phoneMaskedFlag: lead.phoneMasked)
                        Text(isMasked ? HrpMaskedPhone.readOnlyDisplay(raw, phoneMaskedFlag: lead.phoneMasked) : raw)
                            .font(.caption.monospacedDigit())
                            .foregroundColor(isMasked ? SemanticColors.textMuted : SemanticColors.textSecondary)
                            .lineLimit(1)
                    }

                    if hasAttributionBadges {
                        HrpFlowLayout(spacing: 4, rowSpacing: 4) {
                            if let fanpageBranchBadge {
                                CrmSoftPill(
                                    label: fanpageBranchBadge,
                                    textColor: Color(hex: 0x1D4ED8),
                                    bgColor: Color(hex: 0xEFF6FF)
                                )
                            }
                            if showUnconfiguredPageBadge {
                                CrmSoftPill(
                                    label: "Page chưa gắn CN",
                                    textColor: SemanticColors.warningText,
                                    bgColor: SemanticColors.warningBg
                                )
                            }
                            if let entryTypeChip {
                                CrmSoftPill(
                                    label: entryTypeChip,
                                    textColor: Color(hex: 0x6D28D9),
                                    bgColor: Color(hex: 0xF5F3FF)
                                )
                            }
                        }
                    }

                    if let adsHeadline {
                        HStack(spacing: 4) {
                            Image(systemName: "megaphone.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(SemanticColors.infoText)
                            Text("Quảng cáo: \(adsHeadline)")
                                .font(.caption2.weight(.medium))
                                .foregroundColor(SemanticColors.infoText)
                                .lineLimit(1)
                        }
                    }

                    if let proj = lead.targetProjectName, !proj.isEmpty {
                        Text(proj)
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textMuted)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                if let phone = callable {
                    Button {
                        onTapCall(lead, phone)
                    } label: {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Color(hex: 0x047857))
                            .frame(width: 32, height: 30)
                            .background(Color(hex: 0xECFDF5))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                }

                Button {
                    onTapQuickLog(lead)
                } label: {
                    Text("Ghi nhanh")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.chipIdleText)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(SemanticColors.chipIdleBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())

                Spacer()

                if canMove && !movableTargets.isEmpty {
                    Menu {
                        ForEach(movableTargets) { target in
                            Button("Chuyển: \(CrmLabels.stageLabel(target))") {
                                onQuickMoveStage(lead, target)
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.right.arrow.left")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Chuyển")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundColor(SemanticColors.infoText)
                        .padding(.horizontal, 8)
                        .frame(height: 30)
                        .background(SemanticColors.infoBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .disabled(isBusy)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10))
                        .foregroundColor(SemanticColors.textMuted)
                }
            }
        }
        .padding(10)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                .stroke(SemanticColors.cardHairline, lineWidth: 0.5)
        )
    }
}

// MARK: - Sheet 1: Bộ lọc CRM

private struct CrmFilterSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let onOpenSavedPresets: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var draftQuery: CrmLeadsQuery = CrmLeadsQuery()

    var body: some View {
        let theme = viewModel.selectedTheme
        let catalogs = viewModel.crmCatalogs ?? .empty

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Saved Presets quick strip
                    if !viewModel.crmPresets.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Bộ lọc đã lưu")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                Spacer()
                                Button("Quản lý") {
                                    onOpenSavedPresets()
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.primary)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(viewModel.crmPresets) { preset in
                                        HrpTonalChip(
                                            title: preset.name,
                                            isSelected: false,
                                            systemImage: "bookmark.fill"
                                        ) {
                                            draftQuery = CrmPresetMapper.applyPreset(
                                                preset,
                                                onto: draftQuery,
                                                isAgentOnly: viewModel.crmAccess.isAgentOnly
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Schedule Filter
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Lịch chăm sóc")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                            HrpTonalChip(title: "Tất cả lịch", isSelected: draftQuery.scheduleFilter == nil) {
                                draftQuery.scheduleFilter = nil
                                draftQuery.onlyOverdue = false
                            }
                            ForEach(CrmScheduleFilter.allCases) { sched in
                                HrpTonalChip(
                                    title: CrmLabels.scheduleFilterLabel(sched),
                                    isSelected: draftQuery.scheduleFilter == sched
                                ) {
                                    draftQuery.scheduleFilter = (draftQuery.scheduleFilter == sched) ? nil : sched
                                    draftQuery.onlyOverdue = false
                                }
                            }
                        }
                    }

                    // Stage Filter (includes Chờ dự án tiếp nhận)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Giai đoạn hồ sơ")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                            HrpTonalChip(title: "Tất cả giai đoạn", isSelected: draftQuery.stage == nil) {
                                draftQuery.stage = nil
                            }
                            ForEach(CrmStage.allCases) { stage in
                                HrpTonalChip(
                                    title: CrmLabels.stageLabel(stage),
                                    isSelected: draftQuery.stage == stage
                                ) {
                                    draftQuery.stage = (draftQuery.stage == stage) ? nil : stage
                                }
                            }
                        }
                    }

                    // Source Channel Filter
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Nguồn ứng viên")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                            HrpTonalChip(title: "Tất cả nguồn", isSelected: draftQuery.sourceChannel == nil) {
                                draftQuery.sourceChannel = nil
                            }
                            ForEach(CrmSourceChannel.allCases) { channel in
                                HrpTonalChip(
                                    title: CrmLabels.sourceChannelLabel(channel),
                                    isSelected: draftQuery.sourceChannel == channel
                                ) {
                                    draftQuery.sourceChannel = (draftQuery.sourceChannel == channel) ? nil : channel
                                }
                            }
                        }
                    }

                    // Source Branch Picker (PR #139 / PR #140)
                    if !catalogs.branches.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Chi nhánh nguồn")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Chi nhánh nguồn", selection: Binding(
                                get: { draftQuery.sourceBranchId ?? "" },
                                set: { draftQuery.sourceBranchId = $0.isEmpty ? nil : $0 }
                            )) {
                                Text("Tất cả chi nhánh").tag("")
                                ForEach(catalogs.branches) { branch in
                                    Text(branch.pickerLabel).tag(branch.branchId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    // Specific Fanpage / Channel Picker (PR #139 / PR #140)
                    if !catalogs.channels.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Fanpage / Kênh cụ thể")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Fanpage / Kênh cụ thể", selection: Binding(
                                get: { draftQuery.sourceChannelAccountId ?? "" },
                                set: { draftQuery.sourceChannelAccountId = $0.isEmpty ? nil : $0 }
                            )) {
                                Text("Tất cả Fanpage / Kênh").tag("")
                                ForEach(catalogs.channels) { ch in
                                    Text(ch.pickerLabel).tag(ch.channelAccountId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    // Target Project Picker
                    if !catalogs.projects.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Dự án mục tiêu")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Dự án mục tiêu", selection: Binding(
                                get: { draftQuery.targetProjectId ?? "" },
                                set: { draftQuery.targetProjectId = $0.isEmpty ? nil : $0 }
                            )) {
                                Text("Tất cả dự án").tag("")
                                ForEach(catalogs.projects) { proj in
                                    Text(proj.displayName).tag(proj.projectId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    // Manager-only Assignee & Stop-care filters
                    if !viewModel.crmAccess.isAgentOnly {
                        if !catalogs.crmAssignees.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Nhân sự phụ trách")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                Picker("Nhân sự phụ trách", selection: Binding(
                                    get: { draftQuery.assignedAppUserId ?? "" },
                                    set: { draftQuery.assignedAppUserId = $0.isEmpty ? nil : $0 }
                                )) {
                                    Text("Tất cả nhân sự").tag("")
                                    ForEach(catalogs.crmAssignees) { assignee in
                                        Text(assignee.displayName).tag(assignee.appUserId)
                                    }
                                }
                                .pickerStyle(.menu)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 42)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Chỉ hồ sơ đang đề xuất ngừng chăm sóc", isOn: $draftQuery.onlyStopCareProposed)
                                .font(.subheadline)
                                .tint(theme.primary)
                        }
                    }

                    // 10 Color Tags Multi-Select
                    let activeTags = catalogs.tags.filter(\.active)
                    if !activeTags.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Nhãn phân loại")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                                ForEach(activeTags) { tag in
                                    let isSelected = draftQuery.tagIds.contains(tag.tagId)
                                    CrmColorTagChip(
                                        label: tag.label,
                                        colorKey: tag.colorKey,
                                        isSelected: isSelected
                                    ) {
                                        if isSelected {
                                            draftQuery.tagIds.removeAll { $0 == tag.tagId }
                                        } else {
                                            draftQuery.tagIds.append(tag.tagId)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Extra toggles
                    VStack(spacing: 10) {
                        Toggle(CrmLabels.newInboundTouchLabel, isOn: $draftQuery.onlyNewInbound)
                            .font(.subheadline)
                            .tint(theme.primary)
                        Toggle(CrmLabels.reappliedAfterDncLabel, isOn: $draftQuery.onlyReappliedDnc)
                            .font(.subheadline)
                            .tint(theme.primary)
                    }
                    .padding(12)
                    .background(SemanticColors.canvasCalm)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .padding(16)
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {
                        HapticsManager.selection()
                        let keptPool: CrmPoolView = viewModel.crmAccess.isAgentOnly ? .mine : (draftQuery.poolView ?? .mine)
                        let keptSearch = draftQuery.search
                        draftQuery = CrmLeadsQuery()
                        draftQuery.poolView = keptPool
                        draftQuery.search = keptSearch
                    } label: {
                        Text("Đặt lại")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.chipIdleText)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())

                    Button {
                        HapticsManager.lightImpact()
                        if viewModel.crmAccess.isAgentOnly {
                            draftQuery.poolView = .mine
                            draftQuery.assignedAppUserId = nil
                            draftQuery.poolBucket = nil
                            draftQuery.offboardingOriginKind = nil
                            draftQuery.onlyStopCareProposed = false
                            draftQuery.stopCareReasonCode = nil
                        }
                        viewModel.crmQuery = draftQuery
                        dismiss()
                        Task { await viewModel.loadCrmLeads(reset: true) }
                    } label: {
                        Text("Áp dụng bộ lọc")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(theme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle("Bộ lọc CRM")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .onAppear {
            draftQuery = viewModel.crmQuery
        }
    }
}

// MARK: - Sheet 2: Create Lead Sheet (with Live checkCrmPhone)

private struct CrmCreateLeadSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var fullName: String = ""
    @State private var phone: String = ""
    @State private var sourceChannel: CrmSourceChannel = .manual
    @State private var desiredProjectId: String = ""
    @State private var desiredParkId: String = ""
    @State private var desiredProvinceId: String = ""
    @State private var campaignId: String = ""
    @State private var areaText: String = ""
    @State private var birthYearText: String = ""
    @State private var gender: String = ""
    @State private var demandNote: String = ""
    @State private var assignToSelf: Bool = true
    @State private var isSharedPhone: Bool = false

    @State private var isCheckingPhone: Bool = false
    @State private var phoneCheckResult: CrmPhoneCheckResult? = nil
    @State private var phoneCheckError: String? = nil
    @State private var lastCheckedNormalizedPhone: String = ""
    @State private var localError: String? = nil

    var body: some View {
        let theme = viewModel.selectedTheme
        let catalogs = viewModel.crmCatalogs ?? .empty

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Phone + Live phone check
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Số điện thoại *")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HStack(spacing: 8) {
                            TextField("09xxxxxxxx", text: $phone)
                                .keyboardType(.phonePad)
                                .font(.subheadline.monospacedDigit())
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .onChange(of: phone) { newValue in
                                    phoneCheckError = nil
                                    if let normalized = CrmContract.normalizePhone(newValue),
                                       normalized != lastCheckedNormalizedPhone {
                                        Task { await runPhoneCheck(normalizedPhone: normalized) }
                                    } else if CrmContract.normalizePhone(newValue) == nil {
                                        phoneCheckResult = nil
                                        lastCheckedNormalizedPhone = ""
                                    }
                                }

                            Button {
                                KeyboardDismissal.dismiss()
                                if let normalized = CrmContract.normalizePhone(phone) {
                                    Task { await runPhoneCheck(normalizedPhone: normalized) }
                                } else {
                                    phoneCheckError = "Số điện thoại cần 10–11 chữ số bắt đầu bằng 0."
                                }
                            } label: {
                                if isCheckingPhone {
                                    ProgressView()
                                        .scaleEffect(0.85)
                                        .frame(width: 78, height: 44)
                                } else {
                                    Text("Kiểm tra")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(theme.primary)
                                        .frame(width: 78, height: 44)
                                }
                            }
                            .background(SemanticColors.chipSelectedBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .disabled(isCheckingPhone)
                        }

                        if let checkErr = phoneCheckError {
                            Text(checkErr)
                                .font(.caption)
                                .foregroundColor(SemanticColors.dangerText)
                        }

                        if let result = phoneCheckResult {
                            phoneCheckSummaryCard(result)
                        }
                    }

                    // Full name
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Họ và tên ứng viên *")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Nhập họ tên đầy đủ", text: $fullName)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    // Source channel chips
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nguồn tiếp nhận")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(CrmSourceChannel.manualCreateChannels) { channel in
                                    HrpTonalChip(
                                        title: CrmLabels.sourceChannelLabel(channel),
                                        isSelected: sourceChannel == channel
                                    ) {
                                        sourceChannel = channel
                                    }
                                }
                            }
                        }
                    }

                    // Desired Project
                    if !catalogs.projects.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Dự án quan tâm")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Dự án quan tâm", selection: $desiredProjectId) {
                                Text("Chưa chọn dự án").tag("")
                                ForEach(catalogs.projects) { proj in
                                    Text(proj.displayName).tag(proj.projectId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    // Industrial park & Province & Active Recruitment Drive
                    if !catalogs.industrialParks.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Khu công nghiệp mong muốn")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Khu công nghiệp", selection: $desiredParkId) {
                                Text("Không chọn").tag("")
                                ForEach(catalogs.industrialParks) { park in
                                    Text(park.displayName).tag(park.industrialParkId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    if !catalogs.provinces.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Tỉnh / Thành phố")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Tỉnh / Thành phố", selection: $desiredProvinceId) {
                                Text("Không chọn").tag("")
                                ForEach(catalogs.provinces) { prov in
                                    Text(prov.displayName).tag(prov.provinceId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    if !catalogs.activeCampaigns.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Đợt tuyển đang chạy")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Đợt tuyển", selection: $campaignId) {
                                Text("Không gắn đợt tuyển").tag("")
                                ForEach(catalogs.activeCampaigns) { item in
                                    Text(item.name).tag(item.campaignId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    // Birth year + Gender
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Năm sinh")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            TextField("VD: 1998", text: $birthYearText)
                                .keyboardType(.numberPad)
                                .font(.subheadline.monospacedDigit())
                                .padding(.horizontal, 12)
                                .frame(height: 42)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Giới tính")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            HStack(spacing: 6) {
                                ForEach(["Nam", "Nữ"], id: \.self) { g in
                                    HrpTonalChip(title: g, isSelected: gender == g) {
                                        gender = (gender == g) ? "" : g
                                    }
                                }
                            }
                        }
                    }

                    // Area text
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Khu vực hiện tại")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Quận/Huyện, tỉnh thành...", text: $areaText)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .frame(height: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    // Demand note
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ghi chú nhu cầu")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Ca làm, mức lương mong muốn, thời gian đi làm...", text: $demandNote, axis: .vertical)
                            .lineLimit(3...5)
                            .font(.subheadline)
                            .padding(12)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    // Toggles
                    VStack(spacing: 10) {
                        Toggle("Tự nhận chăm sóc hồ sơ này", isOn: $assignToSelf)
                            .font(.subheadline)
                            .tint(theme.primary)
                        Toggle("Số điện thoại dùng chung nhiều người", isOn: $isSharedPhone)
                            .font(.subheadline)
                            .tint(theme.primary)
                    }
                    .padding(12)
                    .background(SemanticColors.canvasCalm)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

                    if let err = localError ?? viewModel.crmMutationError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .dismissKeyboardOnTapOutside()
            .safeAreaInset(edge: .bottom) {
                Button {
                    submitCreateLead()
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.crmMutationBusy {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.85)
                        }
                        Text(viewModel.crmMutationBusy ? "Đang tạo hồ sơ..." : "Tạo hồ sơ ứng viên")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle("Thêm hồ sơ CRM")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func phoneCheckSummaryCard(_ result: CrmPhoneCheckResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let existing = result.existingCrm, existing.exists {
                HStack(spacing: 6) {
                    Image(systemName: existing.doNotContact ? "hand.raised.fill" : "exclamationmark.circle.fill")
                        .foregroundColor(existing.doNotContact ? SemanticColors.dangerText : SemanticColors.warningText)
                    Text(
                        existing.doNotContact
                            ? "Số này đang ở trạng thái \(CrmLabels.dncBadgeLabel)."
                            : "Số này đã có hồ sơ trên hệ thống CRM."
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundColor(existing.doNotContact ? SemanticColors.dangerText : SemanticColors.warningText)
                }
                if let owner = existing.assignedDisplayName, !owner.isEmpty {
                    Text("Đang phụ trách: \(owner)")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                }
                if let exp = existing.protectionExpiresAt, !exp.isEmpty {
                    Text("Bảo hộ đến: \(HrpDateFormatting.isoToDisplayDateTime(exp))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textSecondary)
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(SemanticColors.successText)
                    Text("Số điện thoại chưa có hồ sơ CRM đang mở.")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.successText)
                }
            }

            if let former = result.formerWorker {
                Rectangle()
                    .fill(SemanticColors.cardHairline)
                    .frame(height: 0.5)
                Text("NLĐ cũ: \(former.displayName)\(former.workerCode.map { " (\($0))" } ?? "")")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.infoText)
                if let lastProj = former.lastProjectName, !lastProj.isEmpty {
                    let offText = former.lastOffDate.map { " · Nghỉ \(HrpDateFormatting.isoToDisplay($0))" } ?? ""
                    Text("Dự án gần nhất: \(lastProj)\(offText)")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.canvasCalm)
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                .stroke(SemanticColors.cardHairline, lineWidth: 0.5)
        )
    }

    private func runPhoneCheck(normalizedPhone: String) async {
        isCheckingPhone = true
        lastCheckedNormalizedPhone = normalizedPhone
        let res = await viewModel.checkCrmPhone(normalizedPhone)
        isCheckingPhone = false
        switch res {
        case .success(let payload, _):
            phoneCheckResult = payload
            if fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let formerName = payload.formerWorker?.displayName,
               !formerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fullName = formerName
            }
        case .failure(let message, _, _, _):
            phoneCheckError = message
        }
    }

    private func submitCreateLead() {
        KeyboardDismissal.dismiss()
        localError = nil
        viewModel.crmMutationError = nil

        let trimmedName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            localError = "Vui lòng nhập họ tên ứng viên."
            return
        }
        guard let normalizedPhone = CrmContract.normalizePhone(phone) else {
            localError = "Số điện thoại chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0)."
            return
        }

        var parsedBirthYear: Int? = nil
        let cleanYear = birthYearText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanYear.isEmpty {
            guard let y = Int(cleanYear), (1940...2020).contains(y) else {
                localError = "Năm sinh phải trong khoảng 1940–2020."
                return
            }
            parsedBirthYear = y
        }

        let input = CrmCreateLeadInput(
            fullName: trimmedName,
            phone: normalizedPhone,
            sourceChannel: sourceChannel,
            campaignId: campaignId.isEmpty ? nil : campaignId,
            desiredProjectId: desiredProjectId.isEmpty ? nil : desiredProjectId,
            desiredIndustrialParkId: desiredParkId.isEmpty ? nil : desiredParkId,
            desiredProvinceId: desiredProvinceId.isEmpty ? nil : desiredProvinceId,
            areaText: areaText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : areaText,
            demandNote: demandNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : demandNote,
            birthYear: parsedBirthYear,
            gender: gender.isEmpty ? nil : gender,
            assignToSelf: assignToSelf,
            isSharedPhone: isSharedPhone
        )

        Task {
            let ok = await viewModel.createCrmLead(input)
            if ok {
                HapticsManager.success()
                dismiss()
            } else {
                HapticsManager.error()
            }
        }
    }
}

// MARK: - Sheet 3: Quick-Log Sheet (All Selections Use 34pt Capsule HrpTonalChip)

private enum CrmFollowUpPreset: String, CaseIterable, Identifiable {
    case none
    case in2Hours
    case today17
    case tomorrow09
    case in2Days
    case custom

    var id: String { rawValue }

    var labelVi: String {
        switch self {
        case .none: return "Không hẹn"
        case .in2Hours: return "Sau 2 giờ"
        case .today17: return "Chiều nay 17:00"
        case .tomorrow09: return "Sáng mai 09:00"
        case .in2Days: return "2 ngày sau"
        case .custom: return "Chọn giờ..."
        }
    }

    func resolveDate(customDate: Date) -> Date? {
        let cal = HrpDateNavigatorBar.vietnamCalendar
        let now = Date()
        switch self {
        case .none:
            return nil
        case .in2Hours:
            return cal.date(byAdding: .hour, value: 2, to: now)
        case .today17:
            var comps = cal.dateComponents([.year, .month, .day], from: now)
            comps.hour = 17
            comps.minute = 0
            let target = cal.date(from: comps) ?? now
            return target > now ? target : cal.date(byAdding: .day, value: 1, to: target)
        case .tomorrow09:
            let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
            var comps = cal.dateComponents([.year, .month, .day], from: tomorrow)
            comps.hour = 9
            comps.minute = 0
            return cal.date(from: comps) ?? tomorrow
        case .in2Days:
            let plus2 = cal.date(byAdding: .day, value: 2, to: now) ?? now
            var comps = cal.dateComponents([.year, .month, .day], from: plus2)
            comps.hour = 9
            comps.minute = 0
            return cal.date(from: comps) ?? plus2
        case .custom:
            return customDate
        }
    }
}

struct CrmQuickLogSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let lead: CrmCareCycleItem
    @Environment(\.dismiss) private var dismiss

    @State private var channel: CrmAttemptChannel = .call
    @State private var direction: CrmAttemptDirection = .outbound
    @State private var outcome: CrmAttemptOutcome = .connectedInterested
    @State private var followUpPreset: CrmFollowUpPreset = .none
    @State private var customFollowUpDate: Date = Date().addingTimeInterval(3600 * 3)
    @State private var selectedNextStage: CrmStage? = nil
    @State private var note: String = ""
    @State private var markDoNotContact: Bool = false
    @State private var dncReason: String = ""
    @State private var closeReasonCode: CrmStopCareReasonCode? = nil

    private var availableNextStages: [CrmStage] {
        viewModel.crmAccess.isAgentOnly ? CrmStage.agentMutableStages : CrmStage.mutableStages
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        let isAgentOnly = viewModel.crmAccess.isAgentOnly

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Lead compact header
                    HStack(spacing: 10) {
                        HrpInitialsAvatar(fullName: lead.fullName, tint: theme.primary, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lead.fullName.isEmpty ? "Ứng viên" : lead.fullName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Text(HrpMaskedPhone.readOnlyDisplay(lead.primaryPhone, phoneMaskedFlag: lead.phoneMasked))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                        Spacer()
                        let st = CrmVisualStyle.stageBadge(lead.stage)
                        CrmSoftPill(label: st.label, textColor: st.text, bgColor: st.bg)
                    }
                    .padding(12)
                    .background(SemanticColors.canvasCalm)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

                    // 6 Kênh liên hệ (horizontal scroll)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kênh liên hệ")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(CrmAttemptChannel.allCases) { ch in
                                    HrpTonalChip(
                                        title: CrmLabels.attemptChannelLabel(ch),
                                        isSelected: channel == ch,
                                        systemImage: CrmVisualStyle.attemptChannelIcon(ch)
                                    ) {
                                        channel = ch
                                    }
                                }
                            }
                        }
                    }

                    // Chiều tương tác
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Chiều liên hệ")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HStack(spacing: 8) {
                            ForEach(CrmAttemptDirection.allCases) { dir in
                                HrpTonalChip(
                                    title: CrmLabels.attemptDirectionLabel(dir),
                                    isSelected: direction == dir
                                ) {
                                    direction = dir
                                }
                            }
                        }
                    }

                    // 11 Kết quả tiếng Việt (HrpFlowLayout)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kết quả tương tác")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                            let allowedOutcomes = viewModel.crmAccess.isAgentOnly
                                ? CrmAttemptOutcome.agentAllowedOutcomes
                                : CrmAttemptOutcome.allCases
                            ForEach(allowedOutcomes) { item in
                                HrpTonalChip(
                                    title: CrmLabels.attemptOutcomeLabel(item),
                                    isSelected: outcome == item
                                ) {
                                    outcome = item
                                    if item == .connectedCallback && followUpPreset == .none {
                                        followUpPreset = .tomorrow09
                                    }
                                }
                            }
                        }
                    }

                    // Lịch hẹn gọi lại (horizontal scroll)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Lịch hẹn gọi lại")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(CrmFollowUpPreset.allCases) { preset in
                                    HrpTonalChip(
                                        title: preset.labelVi,
                                        isSelected: followUpPreset == preset
                                    ) {
                                        followUpPreset = preset
                                    }
                                }
                            }
                        }
                        if followUpPreset == .custom {
                            DatePicker(
                                "Thời gian hẹn",
                                selection: $customFollowUpDate,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .environment(\.locale, Locale(identifier: "vi_VN"))
                            .environment(\.calendar, HrpDateNavigatorBar.vietnamCalendar)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    // Giai đoạn (HrpFlowLayout, ẩn đóng hồ sơ đối với chuyên viên tư vấn)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Cập nhật giai đoạn")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        if lead.stage.isQuickMoveLocked {
                            Text("Hồ sơ đang ở giai đoạn \(CrmLabels.stageLabel(lead.stage)) nên không chuyển nhanh giai đoạn tại đây.")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textMuted)
                        } else {
                            HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                                HrpTonalChip(title: "Giữ nguyên", isSelected: selectedNextStage == nil) {
                                    selectedNextStage = nil
                                }
                                ForEach(availableNextStages) { st in
                                    HrpTonalChip(
                                        title: CrmLabels.stageLabel(st),
                                        isSelected: selectedNextStage == st
                                    ) {
                                        selectedNextStage = (selectedNextStage == st) ? nil : st
                                    }
                                }
                            }
                        }
                    }

                    // Manager-only close reason & DNC toggle (strictly hidden for isAgentOnly)
                    if !isAgentOnly {
                        if selectedNextStage == .closedNoConvert {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Lý do ngừng chăm sóc")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                                    ForEach(CrmStopCareReasonCode.managerReasons) { reason in
                                        HrpTonalChip(
                                            title: CrmLabels.stopCareReasonLabel(reason),
                                            isSelected: closeReasonCode == reason
                                        ) {
                                            closeReasonCode = (closeReasonCode == reason) ? nil : reason
                                        }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Đánh dấu chặn liên hệ", isOn: $markDoNotContact)
                                .font(.subheadline)
                                .tint(theme.primary)
                            if markDoNotContact {
                                TextField("Lý do chặn liên hệ...", text: $dncReason)
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .frame(height: 40)
                                    .background(SemanticColors.chipIdleBg)
                                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                        }
                        .padding(12)
                        .background(SemanticColors.canvasCalm)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    // Rounded tonal note box (14pt)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ghi chú tương tác")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Nhập nội dung trao đổi với ứng viên...", text: $note, axis: .vertical)
                            .lineLimit(3...6)
                            .font(.subheadline)
                            .padding(12)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if let err = viewModel.crmMutationError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .dismissKeyboardOnTapOutside()
            .safeAreaInset(edge: .bottom) {
                Button {
                    submitQuickLog()
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.crmMutationBusy {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.85)
                        }
                        Text(viewModel.crmMutationBusy ? "Đang lưu tương tác..." : "Lưu ghi nhận tương tác")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle("Ghi nhanh tương tác")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        viewModel.crmQuickLogTarget = nil
                        dismiss()
                    }
                }
            }
        }
    }

    private func submitQuickLog() {
        KeyboardDismissal.dismiss()
        let nextDueIso: String? = followUpPreset.resolveDate(customDate: customFollowUpDate).map {
            CrmDateSerializer.toIso8601($0)
        }
        let effectiveStage: CrmStage? = {
            guard !lead.stage.isQuickMoveLocked else { return nil }
            if viewModel.crmAccess.isAgentOnly && selectedNextStage == .closedNoConvert {
                return nil
            }
            return selectedNextStage
        }()
        let isAgentOnly = viewModel.crmAccess.isAgentOnly
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDncReason = dncReason.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            let ok = await viewModel.logCrmAttempt(
                careCycleId: lead.careCycleId,
                expectedVersion: max(1, lead.version),
                channel: channel,
                outcome: outcome,
                direction: direction,
                isMeaningfulTwoWay: outcome.isMeaningfulTwoWayDefault,
                nextStage: effectiveStage,
                nextFollowUpAt: nextDueIso,
                note: cleanNote.isEmpty ? nil : cleanNote,
                closeReasonCode: isAgentOnly ? nil : closeReasonCode?.rawValue,
                closeNote: nil,
                markDoNotContact: isAgentOnly ? false : markDoNotContact,
                dncReason: (isAgentOnly || !markDoNotContact || cleanDncReason.isEmpty) ? nil : cleanDncReason
            )
            if ok {
                HapticsManager.success()
                dismiss()
            } else {
                HapticsManager.error()
            }
        }
    }
}

// MARK: - Sheet 4: Lead 360° Detail Sheet

private struct CrmLeadDetailSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let careCycleId: String
    var onSwitchLeadDetail: ((String) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var editingAppointment: CrmAppointment? = nil
    @State private var isAppointmentSheetPresented: Bool = false
    @State private var isTagsSheetPresented: Bool = false
    @State private var isStopCareSheetPresented: Bool = false
    @State private var isAcknowledgeMismatchSheetPresented: Bool = false
    @State private var isCreateDisputeSheetPresented: Bool = false
    @State private var embeddedZnsTarget: CrmInboxThreadDetail? = nil
    @State private var isEmbeddedZnsSheetPresented: Bool = false
    @State private var pendingSwitchCycleIdAfterInboxDismiss: String? = nil

    private var detailQuickLogBinding: Binding<CrmCareCycleItem?> {
        Binding(
            get: { viewModel.crmInboxSelectedConversationId == nil ? viewModel.crmQuickLogTarget : nil },
            set: { newValue in
                if viewModel.crmInboxSelectedConversationId == nil {
                    viewModel.crmQuickLogTarget = newValue
                }
            }
        )
    }

    private var detailInboxThreadBinding: Binding<CrmIdentifiableConversationTarget?> {
        Binding(
            get: {
                guard let convId = viewModel.crmInboxSelectedConversationId, !convId.isEmpty else {
                    return nil
                }
                return CrmIdentifiableConversationTarget(conversationId: convId)
            },
            set: { newValue in
                if let nextId = newValue?.conversationId {
                    viewModel.crmInboxSelectedConversationId = nextId
                } else {
                    viewModel.closeCrmInboxThread()
                }
            }
        )
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        let detail = viewModel.crmSelectedLeadDetail

        NavigationStack {
            Group {
                if viewModel.crmLeadDetailLoading && detail == nil {
                    VStack(spacing: 12) {
                        ProgressView().tint(theme.primary)
                        Text("Đang tải hồ sơ chi tiết...")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let err = viewModel.crmLeadDetailError, detail == nil {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundColor(SemanticColors.dangerText)
                        Text(err)
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("Thử lại") {
                            Task { await viewModel.loadCrmLeadDetail(careCycleId: careCycleId) }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(theme.primary)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let detail {
                    detailScrollContent(detail)
                } else {
                    Text("Không tìm thấy dữ liệu hồ sơ.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                }
            }
            .background(SemanticColors.canvasCalm)
            .navigationTitle("Hồ sơ ứng viên")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                if detail != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            Task {
                                await viewModel.loadCrmLeadDetail(careCycleId: careCycleId)
                                await viewModel.loadCrmLeadEmbeddedThread(careCycleId: careCycleId, limit: 15)
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
        }
        .task(id: careCycleId) {
            if !careCycleId.isEmpty {
                await viewModel.loadCrmLeadEmbeddedThread(careCycleId: careCycleId, limit: 15)
            }
        }
        .sheet(item: detailQuickLogBinding) { lead in
            CrmQuickLogSheet(viewModel: viewModel, lead: lead)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(item: $viewModel.crmConvertTarget) { lead in
            CrmConvertLeadSheet(viewModel: viewModel, lead: lead)
                .id(lead.careCycleId)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: $isAppointmentSheetPresented) {
            if let detail = viewModel.crmSelectedLeadDetail {
                CrmAppointmentEditorSheet(
                    viewModel: viewModel,
                    detail: detail,
                    existing: editingAppointment
                )
                .hrpSheetPresentation(detents: [.large])
            }
        }
        .sheet(isPresented: $isTagsSheetPresented) {
            if let detail = viewModel.crmSelectedLeadDetail {
                CrmTagsEditorSheet(viewModel: viewModel, detail: detail)
                    .hrpSheetPresentation(detents: [.medium, .large])
            }
        }
        .sheet(isPresented: $isStopCareSheetPresented) {
            if let detail = viewModel.crmSelectedLeadDetail {
                CrmStopCareSheet(viewModel: viewModel, detail: detail)
                    .hrpSheetPresentation(detents: [.medium, .large])
            }
        }
        .sheet(isPresented: $isAcknowledgeMismatchSheetPresented) {
            if let detail = viewModel.crmSelectedLeadDetail {
                CrmAcknowledgeMismatchSheet(viewModel: viewModel, careCycleId: detail.cycle.careCycleId)
                    .hrpSheetPresentation(detents: [.medium])
            }
        }
        .sheet(isPresented: $isCreateDisputeSheetPresented) {
            if let detail = viewModel.crmSelectedLeadDetail {
                CrmCreateDisputeSheet(
                    viewModel: viewModel,
                    careCycleId: detail.cycle.careCycleId,
                    defaultEntryId: detail.intakeStatus?.candidateEntryId,
                    defaultPhoneHint: HrpMaskedPhone.isMasked(detail.primaryPhone, phoneMaskedFlag: detail.cycle.phoneMasked)
                        ? nil
                        : detail.primaryPhone
                )
                .hrpSheetPresentation(detents: [.medium, .large])
            }
        }
        .sheet(item: detailInboxThreadBinding, onDismiss: {
            if let nextCycleId = pendingSwitchCycleIdAfterInboxDismiss {
                pendingSwitchCycleIdAfterInboxDismiss = nil
                if let onSwitchLeadDetail {
                    onSwitchLeadDetail(nextCycleId)
                } else {
                    Task {
                        await viewModel.loadCrmLeadDetail(careCycleId: nextCycleId)
                        await viewModel.loadCrmLeadEmbeddedThread(careCycleId: nextCycleId, limit: 15)
                    }
                }
            } else if !careCycleId.isEmpty {
                Task { await viewModel.loadCrmLeadEmbeddedThread(careCycleId: careCycleId, limit: 15) }
            }
        }) { target in
            CrmInboxThreadSheet(
                viewModel: viewModel,
                conversationId: target.conversationId,
                onRequestOpenLeadDetail: { nextCycleId in
                    let trimmedNext: String = nextCycleId.trimmingCharacters(in: .whitespacesAndNewlines)
                    let currentCycleId: String = viewModel.crmSelectedLeadDetail?.cycle.careCycleId ?? careCycleId
                    if !trimmedNext.isEmpty && trimmedNext.caseInsensitiveCompare(currentCycleId) != .orderedSame {
                        pendingSwitchCycleIdAfterInboxDismiss = trimmedNext
                    }
                    viewModel.closeCrmInboxThread()
                }
            )
            .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: $isEmbeddedZnsSheetPresented) {
            if let znsTarget = embeddedZnsTarget {
                CrmInboxZnsInviteSheet(viewModel: viewModel, thread: znsTarget)
                    .hrpSheetPresentation(detents: [.medium])
            }
        }
    }

    private func detailScrollContent(_ detail: CrmCareCycleDetail) -> some View {
        let theme = viewModel.selectedTheme
        let isAgentOnly = viewModel.crmAccess.isAgentOnly
        let canEditTags = CrmContract.canMutateCycleTags(
            canManageCrm: viewModel.crmAccess.canManageCrm,
            queueState: detail.cycle.queueState,
            phoneMasked: detail.cycle.phoneMasked
        )
        let canConvert = detail.cycle.stage != .converted && detail.cycle.stage != .closedNoConvert
        let stageStyle = CrmVisualStyle.stageBadge(detail.cycle.stage)
        let headerAttr = CrmContract.resolveLeadDetailHeaderAttribution(
            cycle: detail.cycle,
            leadSources: detail.leadSources
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Header Summary Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        HrpInitialsAvatar(fullName: detail.contact.fullName, tint: theme.primary, size: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(detail.contact.fullName.isEmpty ? "Ứng viên" : detail.contact.fullName)
                                .font(.headline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            HrpFlowLayout(spacing: 6, rowSpacing: 6) {
                                CrmSoftPill(label: stageStyle.label, textColor: stageStyle.text, bgColor: stageStyle.bg)
                                CrmSoftPill(
                                    label: CrmLabels.queueStateLabel(detail.cycle.queueState),
                                    textColor: SemanticColors.chipIdleText,
                                    bgColor: SemanticColors.chipIdleBg
                                )
                                if let code = detail.linkedWorkerProfile?.workerCode ?? detail.contact.workerCode, !code.isEmpty {
                                    CrmSoftPill(label: code, textColor: SemanticColors.infoText, bgColor: SemanticColors.infoBg)
                                }
                                if detail.contact.doNotContact {
                                    CrmSoftPill(label: CrmLabels.dncBadgeLabel, textColor: SemanticColors.dangerText, bgColor: SemanticColors.dangerBg)
                                }
                                if detail.cycle.hasStopCareProposal {
                                    CrmSoftPill(label: CrmLabels.stopCareProposedBadgeLabel, textColor: SemanticColors.warningText, bgColor: SemanticColors.warningBg)
                                }
                                if detail.cycle.archivedToStopCare {
                                    CrmSoftPill(label: CrmLabels.stopCareArchivedBadgeLabel, textColor: SemanticColors.textSecondary, bgColor: SemanticColors.chipIdleBg)
                                }
                                if detail.cycle.isAdsLocked {
                                    CrmSoftPill(label: CrmLabels.adsLockedBadgeLabel, textColor: SemanticColors.warningText, bgColor: SemanticColors.warningBg)
                                }
                                if let fanpageName = headerAttr.fanpageName, !fanpageName.isEmpty {
                                    let fanpageLabel: String = {
                                        if let branchName = detail.cycle.sourceBranchName, !branchName.isEmpty {
                                            return "\(fanpageName) · \(branchName)"
                                        }
                                        return fanpageName
                                    }()
                                    CrmSoftPill(
                                        label: fanpageLabel,
                                        textColor: Color(hex: 0x1D4ED8),
                                        bgColor: Color(hex: 0xEFF6FF)
                                    )
                                }
                                if detail.cycle.unconfiguredFacebookPage {
                                    CrmSoftPill(
                                        label: "Page chưa gắn CN",
                                        textColor: SemanticColors.warningText,
                                        bgColor: SemanticColors.warningBg
                                    )
                                }
                                if let adsHeadline = headerAttr.adsHeadline, !adsHeadline.isEmpty {
                                    CrmSoftPill(
                                        label: "Quảng cáo: \(adsHeadline)",
                                        textColor: Color(hex: 0x0369A1),
                                        bgColor: Color(hex: 0xE0F2FE)
                                    )
                                }
                            }
                        }
                    }

                    if let owner = detail.cycle.assignedDisplayName, !owner.isEmpty {
                        detailMetaRow(
                            icon: "person.badge.shield.checkmark",
                            title: "Phụ trách",
                            value: owner + (detail.cycle.assignmentOrigin.map { " · \(CrmLabels.assignmentOriginLabel($0))" } ?? "")
                        )
                    }
                    if let protect = detail.protectionExpiresAt, !protect.isEmpty {
                        detailMetaRow(
                            icon: "shield.lefthalf.filled",
                            title: "Hạn bảo hộ",
                            value: HrpDateFormatting.isoToDisplayDateTime(protect)
                        )
                    }
                    if let nextDue = detail.cycle.nextActionDueAt, !nextDue.isEmpty {
                        detailMetaRow(
                            icon: "clock",
                            title: "Hẹn liên hệ tiếp",
                            value: HrpDateFormatting.isoToDisplayDateTime(nextDue)
                        )
                    }
                }
                .padding(14)
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    fill: .white,
                    borderColor: SemanticColors.cardHairline,
                    lineWidth: 0.5,
                    showShadow: false
                )

                // Action Bar (Quick-Log, Convert, Appointment, Tags, Stop-Care)
                VStack(spacing: 10) {
                    if canConvert {
                        Button {
                            HapticsManager.lightImpact()
                            viewModel.crmMutationError = nil
                            viewModel.crmConvertTarget = CrmDetailConverter.toCareCycleItem(detail)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "person.crop.circle.badge.checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                                Text("Chốt nhận việc & bàn giao dự án")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(theme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("crm_detail_convert_button")
                    }

                    HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                        HrpTonalChip(title: "Ghi nhanh", isSelected: false, systemImage: "square.and.pencil") {
                            viewModel.crmMutationError = nil
                            viewModel.crmQuickLogTarget = CrmDetailConverter.toCareCycleItem(detail)
                        }
                        HrpTonalChip(title: "Tạo lịch hẹn", isSelected: false, systemImage: "calendar.badge.plus") {
                            viewModel.crmMutationError = nil
                            editingAppointment = nil
                            isAppointmentSheetPresented = true
                        }
                        if canEditTags {
                            HrpTonalChip(title: "Gắn nhãn", isSelected: false, systemImage: "tag") {
                                viewModel.crmMutationError = nil
                                isTagsSheetPresented = true
                            }
                        }
                        HrpTonalChip(title: "Ngừng chăm sóc", isSelected: false, systemImage: "pause.circle") {
                            viewModel.crmMutationError = nil
                            isStopCareSheetPresented = true
                        }
                    }
                }
                .padding(14)
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    fill: .white,
                    borderColor: SemanticColors.cardHairline,
                    lineWidth: 0.5,
                    showShadow: false
                )

                // Mismatch & Dispute Action Bar
                if let intake = detail.intakeStatus {
                    intakeAndMismatchCard(detail: detail, intake: intake)
                }

                // Contact Info & Masked Phone Safety
                contactInfoCard(detail: detail, isAgentOnly: isAgentOnly)

                // Tags Section
                if !detail.cycle.tags.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Nhãn phân loại")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Spacer()
                            if canEditTags {
                                Button("Chỉnh sửa") {
                                    isTagsSheetPresented = true
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.primary)
                            }
                        }
                        HrpFlowLayout(spacing: 6, rowSpacing: 6) {
                            ForEach(detail.cycle.tags) { tag in
                                let colors = CrmVisualStyle.tagColors(tag.colorKey)
                                CrmSoftPill(label: tag.label, textColor: colors.text, bgColor: colors.bg)
                            }
                        }
                    }
                    .padding(14)
                    .hrpCardSurface(
                        cornerRadius: HrpDesignTokens.radiusCard,
                        fill: .white,
                        borderColor: SemanticColors.cardHairline,
                        lineWidth: 0.5,
                        showShadow: false
                    )
                }

                // Embedded Zalo OA / Fanpage Chat History (`GET /api/crm/inbox/thread?care_cycle_id=...&limit=15`)
                CrmLeadEmbeddedChatCard(
                    viewModel: viewModel,
                    detail: detail,
                    onOpenConversation: { convId in
                        Task { await viewModel.selectCrmInboxConversation(convId) }
                    },
                    onRequestZnsInvite: { znsThread in
                        embeddedZnsTarget = znsThread
                        isEmbeddedZnsSheetPresented = true
                    }
                )

                // Appointments Section (POST-only create/edit)
                appointmentsCard(detail: detail)

                // Timeline of Attempts
                attemptsTimelineCard(detail: detail)

                // Conversions history if any
                if !detail.conversions.isEmpty {
                    conversionsCard(detail: detail)
                }
            }
            .padding(14)
            .padding(.bottom, 24)
        }
    }

    private func contactInfoCard(detail: CrmCareCycleDetail, isAgentOnly: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Thông tin liên hệ & hồ sơ")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(SemanticColors.textPrimary)

            // Phones list (NEVER show tel:// or Copy when masked!)
            if detail.phones.isEmpty {
                detailMetaRow(icon: "phone", title: "Số điện thoại", value: "Chưa có số điện thoại")
            } else {
                ForEach(detail.phones) { item in
                    let isMasked = HrpMaskedPhone.isMasked(item.phoneNormalized, phoneMaskedFlag: detail.cycle.phoneMasked)
                    let validCallable = !isMasked ? CrmContract.normalizePhone(item.phoneNormalized) : nil
                    HStack(spacing: 8) {
                        Image(systemName: "phone")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textMuted)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isMasked ? HrpMaskedPhone.readOnlyDisplay(item.phoneNormalized, phoneMaskedFlag: true) : item.phoneNormalized)
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundColor(isMasked ? SemanticColors.textMuted : SemanticColors.textPrimary)
                            if item.isSharedPhone {
                                Text("Số điện thoại dùng chung")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.warningText)
                            }
                        }
                        Spacer()
                        if let dialable = validCallable {
                            Button {
                                UIPasteboard.general.string = dialable
                                HapticsManager.selection()
                                viewModel.showBanner("Đã sao chép số điện thoại.")
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.chipIdleText)
                                    .frame(width: 34, height: 34)
                                    .background(SemanticColors.chipIdleBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .accessibilityLabel("Sao chép số điện thoại")

                            Button {
                                viewModel.startCrmPhoneCall(
                                    lead: CrmDetailConverter.toCareCycleItem(detail),
                                    phone: dialable
                                )
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "phone.fill")
                                        .font(.caption.weight(.semibold))
                                    Text("Gọi")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundColor(Color(hex: 0x047857))
                                .padding(.horizontal, 10)
                                .frame(height: 34)
                                .background(Color(hex: 0xECFDF5))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                        }
                    }
                }
            }

            if let proj = detail.cycle.targetProjectName, !proj.isEmpty {
                detailMetaRow(icon: "building.2", title: "Dự án mục tiêu", value: proj)
            }
            if let park = detail.cycle.targetIndustrialParkName, !park.isEmpty {
                detailMetaRow(icon: "map", title: "Khu công nghiệp", value: park)
            }
            if let area = detail.contact.areaText, !area.isEmpty {
                detailMetaRow(icon: "mappin.and.ellipse", title: "Khu vực", value: area)
            }
            if detail.contact.birthYear != nil || (detail.contact.gender?.isEmpty == false) {
                let bio = [
                    detail.contact.gender,
                    detail.contact.birthYear.map { "Sinh năm \($0)" }
                ].compactMap { $0 }.joined(separator: " · ")
                if !bio.isEmpty {
                    detailMetaRow(icon: "person.text.rectangle", title: "Thông tin cơ bản", value: bio)
                }
            }
            if let demand = detail.contact.demandNote, !demand.isEmpty {
                detailMetaRow(icon: "text.alignleft", title: "Nhu cầu", value: demand)
            }

            // Linked worker profile
            if let worker = detail.linkedWorkerProfile {
                let cccdLabel = worker.hasCccd12 ? "Đã có CCCD 12 số" : "Chưa có CCCD 12 số"
                let workerLabel = [worker.workerCode, worker.displayName, cccdLabel]
                    .compactMap { $0 }
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                detailMetaRow(icon: "person.crop.rectangle.stack", title: "Hồ sơ NLĐ liên kết", value: workerLabel)
            }

            // Offboarding history (strictly hide Vendor source metadata for isAgentOnly!)
            if let summary = offboardingSummary(detail, isAgentOnly: isAgentOnly) {
                detailMetaRow(icon: "clock.arrow.circlepath", title: "Lịch sử nghỉ việc", value: summary)
            }

            // Sources list (`Nguồn`)
            if !detail.leadSources.isEmpty {
                Rectangle()
                    .fill(SemanticColors.cardHairline)
                    .frame(height: 0.5)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Nguồn")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    ForEach(detail.leadSources) { src in
                        let srcTitle = CrmLabels.sourceChannelLabel(src.sourceChannel)
                        let campaignPart = src.campaignName.map { " · Đợt tuyển: \($0)" } ?? ""
                        let timePart = src.capturedAt.isEmpty ? "" : " · \(HrpDateFormatting.isoToDisplayDateTime(src.capturedAt))"
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(srcTitle)\(campaignPart)\(timePart)")
                                .font(.caption.weight(.medium))
                                .foregroundColor(SemanticColors.textPrimary)
                            if let subtitle = CrmContract.formatLeadSourceTimelineSubtitle(src) {
                                Text(subtitle)
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    private func intakeAndMismatchCard(detail: CrmCareCycleDetail, intake: CrmCycleIntakeStatus) -> some View {
        let isAlert = intake.hasMismatch || intake.hasOpenDispute
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Trạng thái bàn giao & ghi công")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                CrmSoftPill(
                    label: CrmLabels.conversionStatusLabel(intake.conversionStatus),
                    textColor: isAlert ? SemanticColors.warningText : SemanticColors.infoText,
                    bgColor: isAlert ? SemanticColors.warningBg : SemanticColors.infoBg
                )
            }

            if intake.projectMismatch {
                CrmSoftPill(label: CrmLabels.projectMismatchLabel, textColor: SemanticColors.warningText, bgColor: SemanticColors.warningBg)
            }
            if intake.sourceMismatch {
                CrmSoftPill(label: CrmLabels.sourceMismatchLabel, textColor: SemanticColors.warningText, bgColor: SemanticColors.warningBg)
            }
            if intake.hasOpenDispute {
                CrmSoftPill(label: CrmLabels.disputeOpenLabel, textColor: SemanticColors.dangerText, bgColor: SemanticColors.dangerBg)
            }

            if let targetProj = intake.targetProjectName, !targetProj.isEmpty {
                detailMetaRow(icon: "arrow.right.circle", title: "Dự án bàn giao", value: targetProj)
            }
            if let actualProj = intake.actualProjectName, !actualProj.isEmpty {
                detailMetaRow(icon: "checkmark.seal", title: "Dự án tiếp nhận", value: actualProj)
            }
            if let empCode = intake.actualEmployeeCode, !empCode.isEmpty {
                detailMetaRow(icon: "number", title: "Mã nhân viên", value: empCode)
            }
            if let actualRec = intake.actualRecruiterName, !actualRec.isEmpty {
                detailMetaRow(icon: "person.fill", title: "Người tuyển ghi nhận", value: actualRec)
            }
            if let firstWork = intake.firstWorkDate, !firstWork.isEmpty {
                detailMetaRow(icon: "calendar", title: "Ngày đi làm đầu", value: HrpDateFormatting.isoToDisplay(firstWork))
            }
            detailMetaRow(icon: "doc.text.magnifyingglass", title: "Xác nhận đầu vào", value: intake.intakeConfirmationStatusVi)
            if let confNote = intake.matchConfidenceNoteVi, !confNote.isEmpty {
                Text(confNote)
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
            }
            if let qldaStatus = intake.openDisputeQldaStatus {
                let qldaDetail = [
                    CrmLabels.qldaDisputeResponseStatusLabel(qldaStatus),
                    intake.openDisputeQldaResponderName,
                    intake.openDisputeQldaNote
                ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                detailMetaRow(icon: "person.badge.clock", title: "Phản hồi QLDA", value: qldaDetail)
            }

            // Mismatch & Dispute Actions
            HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                if intake.canAcknowledgeOrDispute {
                    Button {
                        HapticsManager.selection()
                        viewModel.crmMutationError = nil
                        isAcknowledgeMismatchSheetPresented = true
                    } label: {
                        Text("Đồng ý kết quả")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.successText)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(SemanticColors.successBg)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(HrpPressableButtonStyle())

                    Button {
                        HapticsManager.selection()
                        viewModel.crmMutationError = nil
                        isCreateDisputeSheetPresented = true
                    } label: {
                        Text("Khiếu nại ghi công")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(SemanticColors.dangerBg)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                }

                if intake.hasOpenDispute || intake.conversionStatus == .pendingReconcile {
                    Button {
                        HapticsManager.lightImpact()
                        Task {
                            await viewModel.recheckCrmDispute(careCycleId: detail.cycle.careCycleId)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.caption2.weight(.semibold))
                            Text("Kiểm tra lại")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundColor(SemanticColors.infoText)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(SemanticColors.infoBg)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(viewModel.crmMutationBusy)
                }
            }
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: isAlert ? SemanticColors.warningBorder : SemanticColors.cardHairline,
            lineWidth: isAlert ? 0.8 : 0.5,
            showShadow: false
        )
    }

    private func appointmentsCard(detail: CrmCareCycleDetail) -> some View {
        let theme = viewModel.selectedTheme
        let projectMap = Dictionary(
            uniqueKeysWithValues: (viewModel.crmCatalogs?.projects ?? []).map { ($0.projectId, $0.displayName) }
        )

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Lịch hẹn (\(detail.appointments.count))")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                Button {
                    viewModel.crmMutationError = nil
                    editingAppointment = nil
                    isAppointmentSheetPresented = true
                } label: {
                    Text("+ Thêm lịch")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.primary)
                }
            }

            if detail.appointments.isEmpty {
                Text("Chưa có lịch hẹn nào.")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textMuted)
            } else {
                ForEach(detail.appointments) { appt in
                    Button {
                        viewModel.crmMutationError = nil
                        editingAppointment = appt
                        isAppointmentSheetPresented = true
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(CrmLabels.appointmentKindLabel(appt.appointmentKind))
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                                CrmSoftPill(
                                    label: CrmLabels.appointmentStatusLabel(appt.status),
                                    textColor: appt.status == .completed ? SemanticColors.successText : SemanticColors.infoText,
                                    bgColor: appt.status == .completed ? SemanticColors.successBg : SemanticColors.infoBg
                                )
                            }
                            Text(HrpDateFormatting.isoToDisplayDateTime(appt.scheduledAt))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(SemanticColors.textSecondary)
                            if let pid = appt.targetProjectId, let pname = projectMap[pid] {
                                Text("Dự án: \(pname)")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            if let note = appt.note, !note.isEmpty {
                                Text(note)
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                                    .lineLimit(2)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.canvasCalm)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    private func attemptsTimelineCard(detail: CrmCareCycleDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nhật ký tương tác (\(detail.attempts.count))")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundColor(SemanticColors.textPrimary)

            if detail.attempts.isEmpty {
                Text("Chưa có lịch sử liên hệ nào.")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textMuted)
            } else {
                VStack(spacing: 10) {
                    ForEach(detail.attempts) { attempt in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: CrmVisualStyle.attemptChannelIcon(attempt.channel))
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                Text(attempt.outcomeLabelVi)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                                Text(HrpDateFormatting.isoToDisplayDateTime(attempt.createdAt))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            Text("\(CrmLabels.attemptChannelLabel(attempt.channel)) · \(CrmLabels.attemptDirectionLabel(attempt.direction)) · \(attempt.actorDisplayName)")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textSecondary)
                            if let note = attempt.summaryNote, !note.isEmpty {
                                Text(note)
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textPrimary)
                            }
                            if let due = attempt.nextActionDueAt, !due.isEmpty {
                                Text("Hẹn gọi lại: \(HrpDateFormatting.isoToDisplayDateTime(due))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(SemanticColors.infoText)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.canvasCalm)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    private func conversionsCard(detail: CrmCareCycleDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lịch sử bàn giao & chuyển đổi (\(detail.conversions.count))")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundColor(SemanticColors.textPrimary)

            ForEach(detail.conversions) { conv in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(CrmLabels.matchTierLabel(conv.matchTier))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                        Spacer()
                        CrmSoftPill(
                            label: CrmLabels.conversionStatusLabel(conv.status),
                            textColor: conv.status == .confirmed ? SemanticColors.successText : SemanticColors.infoText,
                            bgColor: conv.status == .confirmed ? SemanticColors.successBg : SemanticColors.infoBg
                        )
                    }
                    if !conv.protectionExpiresAt.isEmpty {
                        Text("Bảo hộ đến: \(HrpDateFormatting.isoToDisplayDateTime(conv.protectionExpiresAt))")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    if let note = conv.matchConfidenceNoteVi, !note.isEmpty {
                        Text(note)
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.canvasCalm)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    private func detailMetaRow(icon: String, title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundColor(SemanticColors.textMuted)
                .frame(width: 18)
                .padding(.top, 2)
            Text(title)
                .font(.caption)
                .foregroundColor(SemanticColors.textMuted)
            Spacer(minLength: 6)
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundColor(SemanticColors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func offboardingSummary(_ detail: CrmCareCycleDetail, isAgentOnly: Bool) -> String? {
        guard detail.cycle.offboardingLastProjectName != nil || detail.cycle.offboardingLastOffDate != nil else {
            return nil
        }
        var offParts: [String] = []
        if let lp = detail.cycle.offboardingLastProjectName, !lp.isEmpty {
            offParts.append(lp)
        }
        if let offDate = detail.cycle.offboardingLastOffDate, !offDate.isEmpty {
            offParts.append("Nghỉ \(HrpDateFormatting.isoToDisplay(offDate))")
        }
        if let days = detail.cycle.daysSinceOff {
            offParts.append("\(days) ngày trước")
        }
        if !isAgentOnly, let origin = detail.cycle.offboardingOriginKind {
            offParts.append(CrmLabels.offboardingOriginLabel(origin))
        }
        if !isAgentOnly, let partner = detail.cycle.offboardingPartnerName, !partner.isEmpty {
            offParts.append(partner)
        }
        return offParts.isEmpty ? nil : offParts.joined(separator: " · ")
    }
}

// MARK: - Sheet 5: Appointments Create / Edit Sheet (POST-only)

private struct CrmAppointmentEditorSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let detail: CrmCareCycleDetail
    let existing: CrmAppointment?
    @Environment(\.dismiss) private var dismiss

    @State private var kind: CrmAppointmentKind = .interview
    @State private var status: CrmAppointmentStatus = .scheduled
    @State private var scheduledDate: Date = Date().addingTimeInterval(3600 * 4)
    @State private var projectId: String = ""
    @State private var parkId: String = ""
    @State private var handoffPhone: String = ""
    @State private var note: String = ""
    @State private var localError: String? = nil

    var body: some View {
        let theme = viewModel.selectedTheme
        let catalogs = viewModel.crmCatalogs ?? .empty

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Loại lịch hẹn")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HStack(spacing: 8) {
                            ForEach(CrmAppointmentKind.allCases) { item in
                                HrpTonalChip(title: CrmLabels.appointmentKindLabel(item), isSelected: kind == item) {
                                    kind = item
                                }
                            }
                        }
                    }

                    if existing != nil {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Trạng thái lịch hẹn")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                                ForEach(CrmAppointmentStatus.allCases) { st in
                                    HrpTonalChip(title: CrmLabels.appointmentStatusLabel(st), isSelected: status == st) {
                                        status = st
                                    }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Thời gian hẹn")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        DatePicker(
                            "Thời gian",
                            selection: $scheduledDate,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .environment(\.locale, Locale(identifier: "vi_VN"))
                        .environment(\.calendar, HrpDateNavigatorBar.vietnamCalendar)
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(SemanticColors.chipIdleBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    if !catalogs.projects.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Dự án hẹn phỏng vấn")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Dự án", selection: $projectId) {
                                Text("Chưa chọn dự án").tag("")
                                ForEach(catalogs.projects) { proj in
                                    Text(proj.displayName).tag(proj.projectId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    if !catalogs.industrialParks.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Khu công nghiệp")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Picker("Khu công nghiệp", selection: $parkId) {
                                Text("Không chọn").tag("")
                                ForEach(catalogs.industrialParks) { park in
                                    Text(park.displayName).tag(park.industrialParkId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Số điện thoại bàn giao (tùy chọn)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Để trống nếu dùng SĐT chính", text: $handoffPhone)
                            .keyboardType(.phonePad)
                            .font(.subheadline.monospacedDigit())
                            .padding(.horizontal, 12)
                            .frame(height: 42)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ghi chú lịch hẹn")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Địa điểm gặp, hướng dẫn hồ sơ...", text: $note, axis: .vertical)
                            .lineLimit(3...5)
                            .font(.subheadline)
                            .padding(12)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if let err = localError ?? viewModel.crmMutationError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .dismissKeyboardOnTapOutside()
            .safeAreaInset(edge: .bottom) {
                Button {
                    submitAppointment()
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.crmMutationBusy {
                            ProgressView().tint(.white).scaleEffect(0.85)
                        }
                        Text(existing == nil ? "Lưu lịch hẹn mới" : "Cập nhật lịch hẹn")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle(existing == nil ? "Tạo lịch hẹn" : "Cập nhật lịch hẹn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .onAppear {
            if let existing {
                kind = existing.appointmentKind
                status = existing.status
                if let parsed = CrmDateSerializer.fromIso8601(existing.scheduledAt) {
                    scheduledDate = parsed
                }
                projectId = existing.targetProjectId ?? detail.cycle.targetProjectId ?? ""
                parkId = existing.targetIndustrialParkId ?? detail.cycle.targetIndustrialParkId ?? ""
                if let hp = existing.handoffPhoneNormalized,
                   !HrpMaskedPhone.isMasked(hp, phoneMaskedFlag: detail.cycle.phoneMasked) {
                    handoffPhone = hp
                }
                note = existing.note ?? ""
            } else {
                projectId = detail.cycle.targetProjectId ?? ""
                parkId = detail.cycle.targetIndustrialParkId ?? ""
                if let p = detail.primaryPhone,
                   !HrpMaskedPhone.isMasked(p, phoneMaskedFlag: detail.cycle.phoneMasked) {
                    handoffPhone = p
                }
            }
        }
    }

    private func submitAppointment() {
        KeyboardDismissal.dismiss()
        localError = nil
        let cleanPhone = handoffPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanPhone.isEmpty && CrmContract.normalizePhone(cleanPhone) == nil {
            localError = "Số điện thoại bàn giao chưa hợp lệ."
            return
        }
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let ok = await viewModel.saveCrmAppointment(
                careCycleId: detail.cycle.careCycleId,
                appointmentId: existing?.appointmentId,
                expectedVersion: existing?.version,
                appointmentKind: kind,
                scheduledAt: CrmDateSerializer.toIso8601(scheduledDate),
                projectId: projectId.isEmpty ? nil : projectId,
                industrialParkId: parkId.isEmpty ? nil : parkId,
                handoffPhone: cleanPhone.isEmpty ? nil : cleanPhone,
                note: cleanNote.isEmpty ? nil : cleanNote,
                status: status
            )
            if ok {
                HapticsManager.success()
                dismiss()
            } else {
                HapticsManager.error()
            }
        }
    }
}

// MARK: - Sheet 6: Tags Editor Sheet (SET | ADD | REMOVE, 10 Color Tags)

private struct CrmTagsEditorSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let detail: CrmCareCycleDetail
    @Environment(\.dismiss) private var dismiss

    @State private var mode: CrmTagMode = .set
    @State private var selectedTagIds: Set<String> = []

    private func modeTitle(_ m: CrmTagMode) -> String {
        switch m {
        case .set: return "Cập nhật toàn bộ"
        case .add: return "Thêm nhãn"
        case .remove: return "Gỡ nhãn"
        }
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        let activeTags = (viewModel.crmCatalogs?.tags ?? []).filter(\.active)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Chế độ áp dụng")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HStack(spacing: 8) {
                            ForEach(CrmTagMode.allCases) { item in
                                HrpTonalChip(title: modeTitle(item), isSelected: mode == item) {
                                    mode = item
                                    if item == .set {
                                        selectedTagIds = Set(detail.cycle.tags.map(\.tagId))
                                    } else {
                                        selectedTagIds = []
                                    }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Chọn nhãn phân loại")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        if activeTags.isEmpty {
                            Text("Danh mục nhãn chưa sẵn sàng. Vui lòng tải lại danh mục CRM.")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textMuted)
                        } else {
                            HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                                ForEach(activeTags) { tag in
                                    let isOn = selectedTagIds.contains(tag.tagId)
                                    CrmColorTagChip(
                                        label: tag.label,
                                        colorKey: tag.colorKey,
                                        isSelected: isOn
                                    ) {
                                        if isOn {
                                            selectedTagIds.remove(tag.tagId)
                                        } else {
                                            selectedTagIds.insert(tag.tagId)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if let err = viewModel.crmMutationError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task {
                        let ok = await viewModel.updateCrmLeadTags(
                            careCycleId: detail.cycle.careCycleId,
                            mode: mode,
                            tagIds: Array(selectedTagIds)
                        )
                        if ok {
                            HapticsManager.success()
                            dismiss()
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    Text(viewModel.crmMutationBusy ? "Đang lưu nhãn..." : "Lưu nhãn hồ sơ")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle("Nhãn hồ sơ CRM")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .onAppear {
            selectedTagIds = Set(detail.cycle.tags.map(\.tagId))
        }
    }
}

// MARK: - Sheet 7: Stop-Care Sheet (Agent 4 Reasons / Manager Full Controls)

private struct CrmStopCareSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let detail: CrmCareCycleDetail
    @Environment(\.dismiss) private var dismiss

    @State private var selectedAction: CrmStopCareAction
    @State private var selectedReason: CrmStopCareReasonCode = .unreachableOrWrongNumber
    @State private var note: String = ""
    @State private var localError: String? = nil

    init(viewModel: MiniBiViewModel, detail: CrmCareCycleDetail) {
        self.viewModel = viewModel
        self.detail = detail
        let isAgentOnly = viewModel.crmAccess.isAgentOnly
        let initialAction: CrmStopCareAction
        if detail.cycle.archivedToStopCare && !isAgentOnly {
            initialAction = .restoreToPool
        } else if detail.cycle.hasStopCareProposal {
            initialAction = isAgentOnly ? .cancelStopCareProposal : .moveToStopCare
        } else {
            initialAction = isAgentOnly ? .proposeStopCare : .moveToStopCare
        }
        self._selectedAction = State(initialValue: initialAction)
    }

    private var availableActions: [CrmStopCareAction] {
        viewModel.crmAccess.isAgentOnly ? CrmStopCareAction.agentActions : CrmStopCareAction.managerActions
    }

    private var availableReasons: [CrmStopCareReasonCode] {
        viewModel.crmAccess.isAgentOnly ? CrmStopCareReasonCode.agentReasons : CrmStopCareReasonCode.managerReasons
    }

    private var requiresReason: Bool {
        selectedAction == .proposeStopCare || selectedAction == .moveToStopCare
    }

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if detail.cycle.hasStopCareProposal {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Đang có đề xuất ngừng chăm sóc")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.warningText)
                            if let by = detail.cycle.stopCareProposedByDisplayName, !by.isEmpty {
                                Text("Người đề xuất: \(by)")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            if let r = detail.cycle.stopCareProposedReasonCode {
                                Text("Lý do: \(CrmLabels.stopCareReasonLabel(r))")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            if let n = detail.cycle.stopCareProposedNote, !n.isEmpty {
                                Text("Ghi chú: \(n)")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.warningBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Thao tác xử lý")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                            ForEach(availableActions) { act in
                                HrpTonalChip(
                                    title: CrmLabels.stopCareActionLabel(act),
                                    isSelected: selectedAction == act
                                ) {
                                    selectedAction = act
                                }
                            }
                        }
                    }

                    if requiresReason {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Lý do ngừng chăm sóc")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                                ForEach(availableReasons) { reason in
                                    HrpTonalChip(
                                        title: CrmLabels.stopCareReasonLabel(reason),
                                        isSelected: selectedReason == reason
                                    ) {
                                        selectedReason = reason
                                    }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ghi chú bổ sung (tối đa 500 ký tự)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Mô tả thêm lý do hoặc căn cứ...", text: $note, axis: .vertical)
                            .lineLimit(3...5)
                            .font(.subheadline)
                            .padding(12)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if let err = localError ?? viewModel.crmMutationError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .dismissKeyboardOnTapOutside()
            .safeAreaInset(edge: .bottom) {
                Button {
                    submitStopCare()
                } label: {
                    Text(viewModel.crmMutationBusy ? "Đang xử lý..." : CrmLabels.stopCareActionLabel(selectedAction))
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle("Ngừng chăm sóc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .onAppear {
            if detail.cycle.archivedToStopCare && !viewModel.crmAccess.isAgentOnly {
                selectedAction = .restoreToPool
            } else if detail.cycle.hasStopCareProposal {
                selectedAction = viewModel.crmAccess.isAgentOnly ? .cancelStopCareProposal : .moveToStopCare
            } else {
                selectedAction = viewModel.crmAccess.isAgentOnly ? .proposeStopCare : .moveToStopCare
            }
        }
    }

    private func submitStopCare() {
        KeyboardDismissal.dismiss()
        localError = nil
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedNote.count > 500 {
            localError = "Ghi chú không được vượt quá 500 ký tự."
            return
        }
        Task {
            let ok = await viewModel.submitCrmStopCare(
                careCycleId: detail.cycle.careCycleId,
                action: selectedAction,
                reason: requiresReason ? selectedReason : nil,
                note: trimmedNote.isEmpty ? nil : trimmedNote
            )
            if ok {
                HapticsManager.success()
                dismiss()
            } else {
                HapticsManager.error()
            }
        }
    }
}

// MARK: - Sheet 8: Acknowledge Mismatch & Create Dispute Sheets

private struct CrmAcknowledgeMismatchSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let careCycleId: String
    @Environment(\.dismiss) private var dismiss

    @State private var note: String = ""

    var body: some View {
        let theme = viewModel.selectedTheme
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Xác nhận bạn đồng ý với kết quả tiếp nhận thực tế của dự án và đóng cảnh báo sai lệch cho hồ sơ này.")
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textSecondary)

                TextField("Ghi chú xác nhận (tùy chọn)", text: $note, axis: .vertical)
                    .lineLimit(3...5)
                    .font(.subheadline)
                    .padding(12)
                    .background(SemanticColors.chipIdleBg)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if let err = viewModel.crmMutationError, !err.isEmpty {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                }

                Spacer()

                Button {
                    KeyboardDismissal.dismiss()
                    let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task {
                        let ok = await viewModel.acknowledgeCrmMismatch(
                            careCycleId: careCycleId,
                            note: trimmed.isEmpty ? nil : trimmed
                        )
                        if ok {
                            HapticsManager.success()
                            dismiss()
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    Text(viewModel.crmMutationBusy ? "Đang xác nhận..." : "Đồng ý kết quả")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
            }
            .padding(16)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Đồng ý kết quả tiếp nhận")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

private struct CrmCreateDisputeSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let careCycleId: String?
    let defaultEntryId: String?
    let defaultPhoneHint: String?
    @Environment(\.dismiss) private var dismiss

    @State private var selectedEntryId: String = ""
    @State private var lookupInput: String = ""
    @State private var lookupResults: [CrmDisputeLookupItem] = []
    @State private var isLookingUp: Bool = false
    @State private var lookupError: String? = nil
    @State private var reason: String = ""
    @State private var localError: String? = nil

    var body: some View {
        let theme = viewModel.selectedTheme
        let trimmedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if selectedEntryId.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Tra cứu hồ sơ dự án cần khiếu nại")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            HStack(spacing: 8) {
                                TextField("Nhập chính xác SĐT hoặc CCCD 12 số", text: $lookupInput)
                                    .keyboardType(.numberPad)
                                    .font(.subheadline.monospacedDigit())
                                    .padding(.horizontal, 12)
                                    .frame(height: 42)
                                    .background(SemanticColors.chipIdleBg)
                                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                Button {
                                    Task { await runLookup() }
                                } label: {
                                    if isLookingUp {
                                        ProgressView().scaleEffect(0.85).frame(width: 72, height: 42)
                                    } else {
                                        Text("Tra cứu")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(theme.primary)
                                            .frame(width: 72, height: 42)
                                    }
                                }
                                .background(SemanticColors.chipSelectedBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .disabled(isLookingUp)
                            }
                            if let err = lookupError {
                                Text(err)
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.dangerText)
                            }
                            ForEach(lookupResults) { hit in
                                Button {
                                    selectedEntryId = hit.entryId
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("\(hit.workerName ?? hit.employeeCode) · \(hit.projectName)")
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(SemanticColors.textPrimary)
                                            Text("Ngày đi làm: \(HrpDateFormatting.isoToDisplay(hit.firstWorkDate)) · Người tuyển: \(hit.entryRecruiterName)")
                                                .font(.caption2)
                                                .foregroundColor(SemanticColors.textSecondary)
                                        }
                                        Spacer()
                                        Text(hit.hasOpenDisputeByMe ? "Đã gửi" : "Chọn")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(hit.hasOpenDisputeByMe ? SemanticColors.textMuted : theme.primary)
                                    }
                                    .padding(10)
                                    .background(SemanticColors.canvasCalm)
                                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .disabled(hit.hasOpenDisputeByMe)
                            }
                        }
                    } else {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(SemanticColors.successText)
                            Text("Đã gắn hồ sơ dự án cần khiếu nại")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.successText)
                            Spacer()
                            if defaultEntryId == nil {
                                Button("Đổi hồ sơ") {
                                    selectedEntryId = ""
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.primary)
                            }
                        }
                        .padding(10)
                        .background(SemanticColors.successBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Lý do khiếu nại ghi công *")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Spacer()
                            Text("\(trimmedReason.count)/1500 (tối thiểu 10)")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(trimmedReason.count >= 10 ? SemanticColors.successText : SemanticColors.textMuted)
                        }
                        TextField("Trình bày rõ quá trình tư vấn, lịch hẹn và căn cứ ghi công...", text: $reason, axis: .vertical)
                            .lineLimit(4...8)
                            .font(.subheadline)
                            .padding(12)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if let err = localError ?? viewModel.crmMutationError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .dismissKeyboardOnTapOutside()
            .safeAreaInset(edge: .bottom) {
                Button {
                    submitDispute()
                } label: {
                    Text(viewModel.crmMutationBusy ? "Đang gửi khiếu nại..." : "Gửi khiếu nại ghi công")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle("Khiếu nại ghi công")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .onAppear {
            selectedEntryId = defaultEntryId ?? ""
            if selectedEntryId.isEmpty, let hint = defaultPhoneHint, !hint.isEmpty {
                lookupInput = hint
            }
        }
    }

    private func runLookup() async {
        KeyboardDismissal.dismiss()
        lookupError = nil
        guard let normalized = CrmContract.normalizeDisputeLookupKey(lookupInput) else {
            lookupError = "Vui lòng nhập chính xác số điện thoại hoặc CCCD 12 số."
            return
        }
        isLookingUp = true
        let res = await viewModel.lookupCrmDisputes(phoneOrCccd: normalized, careCycleId: careCycleId)
        isLookingUp = false
        switch res {
        case .success(let items, _):
            lookupResults = items
            if items.isEmpty {
                lookupError = "Không tìm thấy hồ sơ dự án phù hợp để mở khiếu nại."
            }
        case .failure(let message, _, _, _):
            lookupError = message
        }
    }

    private func submitDispute() {
        KeyboardDismissal.dismiss()
        localError = nil
        guard CrmContract.isValidUuid(selectedEntryId) else {
            localError = "Vui lòng chọn hồ sơ dự án cần khiếu nại."
            return
        }
        let clean = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 10, clean.count <= 1500 else {
            localError = "Lý do khiếu nại phải từ 10 đến 1.500 ký tự."
            return
        }
        Task {
            let ok = await viewModel.createCrmDispute(
                entryId: selectedEntryId,
                reason: clean,
                careCycleId: careCycleId
            )
            if ok {
                HapticsManager.success()
                dismiss()
            } else {
                HapticsManager.error()
            }
        }
    }
}

// MARK: - Sheet 9: Convert-Tier1 Sheet (Reuses CccdQrScannerSheet)

private struct CrmConvertLeadSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let lead: CrmCareCycleItem
    @Environment(\.dismiss) private var dismiss

    @State private var targetProjectId: String = ""
    @State private var cccdInput: String = ""
    @State private var displayNameInput: String = ""
    @State private var selectedBirthDate: Date = CrmConvertLeadSheet.defaultInitialBirthDate()
    @State private var hasSelectedBirthDate: Bool = false
    @State private var showBirthDateWheel: Bool = false
    @State private var genderCode: String = ""
    @State private var secondaryPhoneInput: String = ""
    @State private var addressInput: String = ""
    @State private var noteInput: String = ""
    @State private var fetchedLeadDetail: CrmCareCycleDetail? = nil
    @State private var isQrScannerPresented: Bool = false
    @State private var localError: String? = nil

    private static let genderChoices: [(code: String, label: String)] = [
        ("MALE", "Nam"),
        ("FEMALE", "Nữ"),
        ("OTHER", "Khác")
    ]

    private static func defaultInitialBirthDate(birthYear: Int? = nil) -> Date {
        let year = (birthYear.flatMap { (1940...2015).contains($0) ? $0 : nil }) ?? 2000
        return DirectEntryContract.parseValidVietnamIsoDate(String(format: "%04d-01-01", year)) ?? Date()
    }

    private var activeDetail: CrmCareCycleDetail? {
        if let selected = viewModel.crmSelectedLeadDetail, selected.cycle.careCycleId == lead.careCycleId {
            return selected
        }
        return fetchedLeadDetail
    }

    private var linkedProfile: CrmLinkedWorkerProfile? {
        lead.linkedWorkerProfile ?? activeDetail?.linkedWorkerProfile
    }

    private var hasLinkedCccd12: Bool {
        linkedProfile?.hasCccd12 == true
    }

    private var primaryPhoneNoticeText: String {
        let resolvedPhone = lead.primaryPhone ?? activeDetail?.primaryPhone
        let resolvedMasked = lead.phoneMasked || (activeDetail?.cycle.phoneMasked == true)
        return CrmContract.formatStep4PrimaryPhoneNotice(
            primaryPhone: resolvedPhone,
            phoneMasked: resolvedMasked
        )
    }

    private var birthDateBounds: ClosedRange<Date> {
        let minDob = DirectEntryContract.parseValidVietnamIsoDate("1940-01-01") ?? Date(timeIntervalSince1970: -946_771_200)
        let maxDob = DirectEntryContract.parseValidVietnamIsoDate(LeaveContract.todayVietnamIsoDate()) ?? Date()
        return minDob <= maxDob ? (minDob...maxDob) : (maxDob...maxDob)
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        let projects = viewModel.crmCatalogs?.projects ?? []
        let cccdTrimmed = cccdInput.trimmingCharacters(in: .whitespacesAndNewlines)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Lead summary banner
                    HStack(spacing: 10) {
                        HrpInitialsAvatar(fullName: lead.fullName, tint: theme.primary, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lead.fullName.isEmpty ? "Ứng viên" : lead.fullName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            if let code = linkedProfile?.workerCode ?? lead.workerCode, !code.isEmpty {
                                Text("Hồ sơ NLĐ liên kết: \(code)")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.infoText)
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(SemanticColors.canvasCalm)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

                    // Required target_project_id picker
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Dự án bàn giao vào làm *")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        if projects.isEmpty {
                            Text("Đang tải danh sách dự án...")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textMuted)
                        } else {
                            Picker("Dự án bàn giao vào làm", selection: $targetProjectId) {
                                Text("-- Chọn dự án bàn giao vào làm --").tag("")
                                ForEach(projects) { proj in
                                    Text(proj.displayName).tag(proj.projectId)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    if hasLinkedCccd12 {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.subheadline)
                                .foregroundColor(SemanticColors.successText)
                            Text("Hồ sơ NLĐ đã liên kết sẵn số CCCD 12 chữ số. Hệ thống sẽ sử dụng hồ sơ gốc hiện có để bàn giao sang dự án.")
                                .font(.caption)
                                .foregroundColor(SemanticColors.successText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.successBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    } else {
                        // 1. Required 12-digit CCCD
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Số CCCD (đúng 12 chữ số) *")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                Spacer()
                                Text("\(cccdTrimmed.count)/12")
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .foregroundColor(
                                        CrmContract.normalizeStrictDigitsCccd12(cccdTrimmed) != nil
                                            ? SemanticColors.successText
                                            : SemanticColors.textMuted
                                    )
                            }
                            HStack(spacing: 8) {
                                TextField(
                                    "0340xxxxxxxx",
                                    text: Binding(
                                        get: { cccdInput },
                                        set: { newVal in
                                            cccdInput = String(newVal.filter { $0.isASCII && $0.isNumber }.prefix(12))
                                        }
                                    )
                                )
                                .keyboardType(.numberPad)
                                .font(.subheadline.monospacedDigit())
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

                                Button {
                                    KeyboardDismissal.dismiss()
                                    HapticsManager.lightImpact()
                                    isQrScannerPresented = true
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "qrcode.viewfinder")
                                            .font(.system(size: 15, weight: .semibold))
                                        Text("Quét QR")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .foregroundColor(theme.primary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 44)
                                    .background(SemanticColors.chipSelectedBg)
                                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                }
                                .buttonStyle(HrpPressableButtonStyle())
                                .accessibilityIdentifier("crm_convert_qr_scan_button")
                            }
                        }

                        // 2. Required display_name
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Họ tên *")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            TextField("Nhập họ tên đầy đủ", text: $displayNameInput)
                                .font(.subheadline)
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }

                        // 3. Required date_of_birth (Wheel DatePicker for fast birth year selection)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Ngày sinh *")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)

                            Button {
                                KeyboardDismissal.dismiss()
                                HapticsManager.selection()
                                if !hasSelectedBirthDate {
                                    hasSelectedBirthDate = true
                                }
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    showBirthDateWheel.toggle()
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "calendar")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(hasSelectedBirthDate ? theme.primary : SemanticColors.textMuted)
                                    Text(
                                        hasSelectedBirthDate
                                            ? HrpDateFormatting.dateToDisplay(selectedBirthDate)
                                            : "Chọn ngày sinh (bắt buộc)"
                                    )
                                    .font(.subheadline.weight(hasSelectedBirthDate ? .medium : .regular).monospacedDigit())
                                    .foregroundColor(hasSelectedBirthDate ? SemanticColors.textPrimary : SemanticColors.textMuted)
                                    Spacer()
                                    Text(showBirthDateWheel ? "Xong" : "Chọn ngày")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(theme.primary)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            if showBirthDateWheel {
                                DatePicker(
                                    "",
                                    selection: Binding(
                                        get: { selectedBirthDate },
                                        set: { newDate in
                                            selectedBirthDate = newDate
                                            hasSelectedBirthDate = true
                                        }
                                    ),
                                    in: birthDateBounds,
                                    displayedComponents: .date
                                )
                                .labelsHidden()
                                .datePickerStyle(.wheel)
                                .environment(\.locale, Locale(identifier: "vi_VN"))
                                .environment(\.timeZone, HrpDateFormatting.vietnamTimeZone)
                                .frame(maxWidth: .infinity)
                                .background(SemanticColors.canvasCalm)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                        }

                        // 4. Required gender (Nam / Nữ / Khác)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Giới tính *")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            HStack(spacing: 8) {
                                ForEach(Self.genderChoices, id: \.code) { item in
                                    HrpTonalChip(title: item.label, isSelected: genderCode == item.code) {
                                        KeyboardDismissal.dismiss()
                                        genderCode = item.code
                                    }
                                }
                            }
                        }

                        // 5. Phone handling notice + optional secondary phone
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "phone.badge.checkmark")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.infoText)
                                Text(primaryPhoneNoticeText)
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(SemanticColors.infoText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.infoBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                            Text("SĐT phụ / bổ sung (không bắt buộc)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            TextField("Để trống để dùng SĐT hiện có trên CRM", text: $secondaryPhoneInput)
                                .keyboardType(.phonePad)
                                .font(.subheadline.monospacedDigit())
                                .padding(.horizontal, 12)
                                .frame(height: 42)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }

                        // Optional address
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Địa chỉ thường trú (không bắt buộc)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            TextField("Địa chỉ trên CCCD...", text: $addressInput)
                                .font(.subheadline)
                                .padding(.horizontal, 12)
                                .frame(height: 42)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ghi chú bàn giao dự án")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Ca làm, thời gian dự kiến nhận việc...", text: $noteInput, axis: .vertical)
                            .lineLimit(2...4)
                            .font(.subheadline)
                            .padding(12)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if let err = localError ?? viewModel.crmMutationError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .dismissKeyboardOnTapOutside()
            .safeAreaInset(edge: .bottom) {
                Button {
                    submitConvert()
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.crmMutationBusy {
                            ProgressView().tint(.white).scaleEffect(0.85)
                        }
                        Text(viewModel.crmMutationBusy ? "Đang bàn giao..." : "Xác nhận bàn giao dự án")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle("Chốt nhận việc & bàn giao")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        viewModel.crmConvertTarget = nil
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $isQrScannerPresented) {
            CccdQrScannerSheet { _, decoded in
                cccdInput = String(decoded.soCccd.filter { $0.isASCII && $0.isNumber }.prefix(12))
                if !decoded.hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    displayNameInput = decoded.hoTen
                }
                if let parsedDob = DirectEntryContract.parseValidVietnamIsoDate(decoded.ngaySinh) {
                    selectedBirthDate = parsedDob
                    hasSelectedBirthDate = true
                    showBirthDateWheel = false
                }
                if let normalizedGender = CrmContract.normalizeStep4Gender(decoded.gioiTinh) {
                    genderCode = normalizedGender
                }
                if !decoded.queQuan.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    addressInput = decoded.queQuan
                }
            }
        }
        .onAppear {
            targetProjectId = lead.targetProjectId ?? ""
            let initialName = (linkedProfile?.displayName ?? activeDetail?.contact.fullName ?? lead.fullName)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            displayNameInput = initialName

            if let dob = linkedProfile?.dateOfBirth,
               let parsedDob = DirectEntryContract.parseValidVietnamIsoDate(dob) {
                selectedBirthDate = parsedDob
                hasSelectedBirthDate = true
            } else {
                selectedBirthDate = Self.defaultInitialBirthDate(birthYear: activeDetail?.contact.birthYear)
                hasSelectedBirthDate = false
            }

            if let normalizedGender = CrmContract.normalizeStep4Gender(linkedProfile?.gender ?? activeDetail?.contact.gender) {
                genderCode = normalizedGender
            }
            if let addr = linkedProfile?.address, !addr.isEmpty {
                addressInput = addr
            }
            secondaryPhoneInput = ""

            if viewModel.crmCatalogs == nil {
                Task { await viewModel.loadCrmCatalogs() }
            }
            if !hasLinkedCccd12 && activeDetail == nil {
                Task {
                    let res = await viewModel.crmService.fetchLeadDetail(
                        careCycleId: lead.careCycleId,
                        isAgentOnly: viewModel.crmAccess.isAgentOnly
                    )
                    if case .success(let loaded, _) = res {
                        fetchedLeadDetail = loaded
                        if displayNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           !loaded.contact.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            displayNameInput = loaded.contact.fullName
                        }
                        if genderCode.isEmpty,
                           let g = CrmContract.normalizeStep4Gender(loaded.linkedWorkerProfile?.gender ?? loaded.contact.gender) {
                            genderCode = g
                        }
                        if !hasSelectedBirthDate {
                            if let dob = loaded.linkedWorkerProfile?.dateOfBirth,
                               let parsedDob = DirectEntryContract.parseValidVietnamIsoDate(dob) {
                                selectedBirthDate = parsedDob
                                hasSelectedBirthDate = true
                            } else if let by = loaded.contact.birthYear {
                                selectedBirthDate = Self.defaultInitialBirthDate(birthYear: by)
                            }
                        }
                    }
                }
            }
        }
    }

    private func submitConvert() {
        KeyboardDismissal.dismiss()
        localError = nil
        viewModel.crmMutationError = nil

        guard CrmContract.isValidProjectId(targetProjectId) else {
            localError = "Vui lòng chọn dự án bàn giao vào làm."
            return
        }

        let cleanNote = noteInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if hasLinkedCccd12 {
            Task {
                let ok = await viewModel.convertCrmLeadTier1(
                    careCycleId: lead.careCycleId,
                    targetProjectId: targetProjectId,
                    useLinkedWorkerCccd: true,
                    note: cleanNote.isEmpty ? nil : cleanNote
                )
                if ok {
                    HapticsManager.success()
                    dismiss()
                } else {
                    HapticsManager.error()
                }
            }
            return
        }

        guard let normalizedCccd = CrmContract.normalizeStrictDigitsCccd12(cccdInput) else {
            localError = "Số CCCD phải chỉ gồm chữ số, đúng 12 chữ số và khác 000000000000."
            return
        }
        let cleanDisplayName = displayNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanDisplayName.isEmpty else {
            localError = "Vui lòng nhập họ tên đầy đủ."
            return
        }
        guard hasSelectedBirthDate else {
            localError = "Vui lòng chọn ngày sinh của ứng viên."
            return
        }
        let isoDob = HrpDateFormatting.dateToIso(selectedBirthDate)
        guard DirectEntryContract.normalizeValidCalendarIsoDate(isoDob) != nil else {
            localError = "Ngày sinh không hợp lệ."
            return
        }
        guard let normalizedGender = CrmContract.normalizeStep4Gender(genderCode) else {
            localError = "Vui lòng chọn giới tính (Nam, Nữ hoặc Khác)."
            return
        }
        let cleanSecondaryPhone: String = secondaryPhoneInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSecondaryPhone: String?
        if cleanSecondaryPhone.isEmpty {
            normalizedSecondaryPhone = nil
        } else if cleanSecondaryPhone.contains("*") {
            localError = "Số điện thoại phụ không hợp lệ (không được nhập ký tự che ***)."
            return
        } else if let validPhone = CrmContract.normalizePhone(cleanSecondaryPhone) {
            normalizedSecondaryPhone = validPhone
        } else {
            localError = "Số điện thoại phụ chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0)."
            return
        }
        let cleanAddress: String = addressInput.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            let ok = await viewModel.convertCrmLeadTier1(
                careCycleId: lead.careCycleId,
                targetProjectId: targetProjectId,
                useLinkedWorkerCccd: false,
                cccd: normalizedCccd,
                displayName: cleanDisplayName,
                dateOfBirth: isoDob,
                gender: normalizedGender,
                phone: normalizedSecondaryPhone,
                address: cleanAddress.isEmpty ? nil : cleanAddress,
                note: cleanNote.isEmpty ? nil : cleanNote
            )
            if ok {
                HapticsManager.success()
                dismiss()
            } else {
                HapticsManager.error()
            }
        }
    }
}

// MARK: - Sheet 10: QLDA Handoffs & Disputes Sheet

private enum CrmHandoffDisputeTab: String, CaseIterable, Identifiable, Hashable {
    case handoffs
    case disputes

    var id: String { rawValue }

    var titleVi: String {
        switch self {
        case .handoffs: return "Chờ tiếp nhận"
        case .disputes: return "Khiếu nại ghi công"
        }
    }
}

private struct CrmHandoffsAndDisputesSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let initialTab: CrmHandoffDisputeTab
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: CrmHandoffDisputeTab = .handoffs

    // Reject Handoff state
    @State private var rejectingHandoff: CrmPendingHandoffItem? = nil
    @State private var rejectReason: String = ""
    @State private var rejectLocalError: String? = nil

    // QLDA Respond Dispute state
    @State private var respondingQldaDispute: CrmQldaPendingDisputeItem? = nil
    @State private var qldaDecision: CrmQldaDisputeDecision = .handled
    @State private var qldaNote: String = ""
    @State private var qldaLocalError: String? = nil

    // Disputes Tab state
    @State private var disputeStatusFilter: CrmDisputeStatusFilter = .open
    @State private var disputePage: Int = 1
    @State private var lookupKey: String = ""
    @State private var lookupResults: [CrmDisputeLookupItem] = []
    @State private var lookupLoading: Bool = false
    @State private var lookupError: String? = nil
    @State private var createDisputeEntryTarget: CrmDisputeLookupItem? = nil

    // Resolve Dispute state (Manager / Dispute Resolver)
    @State private var resolvingDispute: CrmAttributionDisputeItem? = nil
    @State private var resolveDecision: CrmDisputeResolveDecision = .approveClaimant
    @State private var resolveNote: String = ""
    @State private var resolveLocalError: String? = nil

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            VStack(spacing: 0) {
                HrpUnderlineTabs(
                    items: CrmHandoffDisputeTab.allCases,
                    selection: $selectedTab,
                    title: { $0.titleVi },
                    badgeCount: { tab in
                        switch tab {
                        case .handoffs:
                            let count = viewModel.crmHandoffs?.actionableTotalCount ?? 0
                            return count > 0 ? count : nil
                        case .disputes:
                            return viewModel.crmDisputesTotal > 0 ? viewModel.crmDisputesTotal : nil
                        }
                    },
                    accentColor: theme.primary
                )

                if selectedTab == .handoffs {
                    handoffsTabContent
                } else {
                    disputesTabContent
                }
            }
            .background(SemanticColors.canvasCalm)
            .navigationTitle("Bàn giao & Khiếu nại CRM")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task {
                            await viewModel.loadCrmHandoffs()
                            if (viewModel.crmAccess.canOperateLeads || viewModel.crmAccess.hasDisputeResolverAccess)
                                && !viewModel.crmAccess.isPureBodViewer {
                                await viewModel.loadCrmDisputes(page: 1, status: disputeStatusFilter)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        .onAppear {
            selectedTab = initialTab
            Task {
                await viewModel.loadCrmHandoffs()
                if (viewModel.crmAccess.canOperateLeads || viewModel.crmAccess.hasDisputeResolverAccess)
                    && !viewModel.crmAccess.isPureBodViewer {
                    await viewModel.loadCrmDisputes(page: 1, status: disputeStatusFilter)
                }
            }
        }
        .sheet(item: $rejectingHandoff) { item in
            rejectHandoffSheet(for: item)
                .hrpSheetPresentation(detents: [.medium])
        }
        .sheet(item: $respondingQldaDispute) { item in
            qldaRespondSheet(for: item)
                .hrpSheetPresentation(detents: [.medium])
        }
        .sheet(item: $resolvingDispute) { item in
            resolveDisputeSheet(for: item)
                .hrpSheetPresentation(detents: [.medium])
        }
        .sheet(item: $createDisputeEntryTarget) { hit in
            CrmCreateDisputeSheet(
                viewModel: viewModel,
                careCycleId: nil,
                defaultEntryId: hit.entryId,
                defaultPhoneHint: nil
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
    }

    // MARK: Handoffs Tab

    private var handoffsTabContent: some View {
        let items = viewModel.crmHandoffs?.items ?? []
        let qldaDisputes = viewModel.crmHandoffs?.qldaDisputes ?? []

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if viewModel.crmHandoffsLoading && items.isEmpty && qldaDisputes.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                } else if items.isEmpty && qldaDisputes.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "tray")
                            .font(.title2)
                            .foregroundColor(SemanticColors.textMuted)
                        Text("Không có hồ sơ chờ tiếp nhận hoặc phản hồi QLDA.")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(28)
                    .hrpCardSurface(
                        cornerRadius: HrpDesignTokens.radiusCard,
                        fill: .white,
                        borderColor: SemanticColors.cardHairline,
                        lineWidth: 0.5,
                        showShadow: false
                    )
                } else {
                    if !items.isEmpty {
                        Text("Hồ sơ chờ tiếp nhận dự án (\(items.count))")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)

                        ForEach(items) { item in
                            handoffItemCard(item)
                        }
                    }

                    if !qldaDisputes.isEmpty {
                        Text("Khiếu nại chờ QLDA phản hồi (\(qldaDisputes.count))")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                            .padding(.top, items.isEmpty ? 0 : 6)

                        ForEach(qldaDisputes) { dispute in
                            qldaDisputeItemCard(dispute)
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private func handoffItemCard(_ item: CrmPendingHandoffItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.fullName.isEmpty ? item.workerCode : item.fullName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                if !item.workerCode.isEmpty {
                    CrmSoftPill(label: item.workerCode, textColor: SemanticColors.infoText, bgColor: SemanticColors.infoBg)
                }
            }

            Text("Dự án: \(item.targetProjectName)")
                .font(.caption.weight(.medium))
                .foregroundColor(SemanticColors.textSecondary)

            if let phone = item.phone, !phone.isEmpty {
                Text("SĐT: \(HrpMaskedPhone.readOnlyDisplay(phone))")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(SemanticColors.textSecondary)
            }
            if !item.advisorDisplayName.isEmpty {
                Text("Tư vấn viên: \(item.advisorDisplayName)")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textMuted)
            }
            if let note = item.handoffNote, !note.isEmpty {
                Text(note)
                    .font(.caption)
                    .foregroundColor(SemanticColors.textMuted)
            }

            Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)

            HStack(spacing: 8) {
                Button {
                    HapticsManager.lightImpact()
                    dismiss()
                    viewModel.acceptCrmHandoffToDirectEntry(item)
                } label: {
                    Text("Tiếp nhận")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Color(hex: 0x047857))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Color(hex: 0xECFDF5))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())

                Button {
                    HapticsManager.selection()
                    rejectReason = ""
                    rejectLocalError = nil
                    viewModel.crmMutationError = nil
                    rejectingHandoff = item
                } label: {
                    Text("Từ chối")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.dangerText)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(SemanticColors.dangerBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
            }
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    private func qldaDisputeItemCard(_ item: CrmQldaPendingDisputeItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.fullName.isEmpty ? item.employeeCode : item.fullName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                CrmSoftPill(
                    label: CrmLabels.qldaDisputeResponseStatusLabel(item.qldaResponseStatus),
                    textColor: SemanticColors.warningText,
                    bgColor: SemanticColors.warningBg
                )
            }
            Text("\(item.projectName) · Mã NV: \(item.employeeCode)")
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)
            Text("Người khiếu nại: \(item.claimantDisplayName)")
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)
            if !item.reason.isEmpty {
                Text(item.reason)
                    .font(.caption)
                    .foregroundColor(SemanticColors.textMuted)
            }

            Button {
                HapticsManager.selection()
                qldaDecision = .handled
                qldaNote = ""
                qldaLocalError = nil
                viewModel.crmMutationError = nil
                respondingQldaDispute = item
            } label: {
                Text("Phản hồi QLDA")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.infoText)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(SemanticColors.infoBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    // MARK: Disputes Tab

    private var disputesTabContent: some View {
        let theme = viewModel.selectedTheme
        let canResolve = viewModel.crmAccess.canManageCrm
            || viewModel.crmAccess.canResolveDisputes
            || viewModel.crmAccess.hasDisputeResolverAccess

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                // Status filter chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CrmDisputeStatusFilter.allCases) { st in
                            HrpTonalChip(
                                title: CrmLabels.disputeStatusFilterLabel(st),
                                isSelected: disputeStatusFilter == st
                            ) {
                                disputeStatusFilter = st
                                disputePage = 1
                                Task { await viewModel.loadCrmDisputes(page: 1, status: st) }
                            }
                        }
                    }
                }

                // Lookup search to open a new dispute (lookupCrmDisputes)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tra cứu mở khiếu nại ghi công")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    HStack(spacing: 8) {
                        TextField("Nhập chính xác SĐT hoặc CCCD 12 số", text: $lookupKey)
                            .keyboardType(.numberPad)
                            .font(.subheadline.monospacedDigit())
                            .padding(.horizontal, 11)
                            .frame(height: 40)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        Button {
                            Task { await performDisputeLookup() }
                        } label: {
                            if lookupLoading {
                                ProgressView().scaleEffect(0.8).frame(width: 72, height: 40)
                            } else {
                                Text("Tra cứu")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(theme.primary)
                                    .frame(width: 72, height: 40)
                            }
                        }
                        .background(SemanticColors.chipSelectedBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .disabled(lookupLoading)
                    }

                    if let err = lookupError, !err.isEmpty {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(SemanticColors.dangerText)
                    }

                    ForEach(lookupResults) { hit in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(hit.workerName ?? hit.employeeCode) · \(hit.projectName)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Text("Ngày vào: \(HrpDateFormatting.isoToDisplay(hit.firstWorkDate)) · Người tuyển: \(hit.entryRecruiterName)")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            Spacer()
                            Button {
                                viewModel.crmMutationError = nil
                                createDisputeEntryTarget = hit
                            } label: {
                                Text(hit.hasOpenDisputeByMe ? "Đã gửi" : "Khiếu nại")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(hit.hasOpenDisputeByMe ? SemanticColors.textMuted : SemanticColors.dangerText)
                                    .padding(.horizontal, 10)
                                    .frame(height: 30)
                                    .background(hit.hasOpenDisputeByMe ? SemanticColors.chipIdleBg : SemanticColors.dangerBg)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .disabled(hit.hasOpenDisputeByMe)
                        }
                        .padding(10)
                        .background(SemanticColors.canvasCalm)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(12)
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    fill: .white,
                    borderColor: SemanticColors.cardHairline,
                    lineWidth: 0.5,
                    showShadow: false
                )

                if let err = viewModel.crmDisputesError, !err.isEmpty {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }

                if viewModel.crmDisputesLoading && viewModel.crmDisputes.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                } else if viewModel.crmDisputes.isEmpty {
                    Text("Chưa có khiếu nại ghi công nào trong bộ lọc này.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .hrpCardSurface(
                            cornerRadius: HrpDesignTokens.radiusCard,
                            fill: .white,
                            borderColor: SemanticColors.cardHairline,
                            lineWidth: 0.5,
                            showShadow: false
                        )
                } else {
                    ForEach(viewModel.crmDisputes) { dispute in
                        disputeCard(dispute, canResolve: canResolve)
                    }

                    if viewModel.crmDisputes.count < viewModel.crmDisputesTotal {
                        HrpLoadMoreButton(
                            title: "Tải thêm khiếu nại",
                            loadedCount: viewModel.crmDisputes.count,
                            totalCount: viewModel.crmDisputesTotal,
                            isLoading: viewModel.crmDisputesLoading,
                            theme: theme
                        ) {
                            disputePage += 1
                            Task { await viewModel.loadCrmDisputes(page: disputePage, status: disputeStatusFilter) }
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private func disputeCard(_ dispute: CrmAttributionDisputeItem, canResolve: Bool) -> some View {
        let statusColor: (Color, Color) = {
            switch dispute.status {
            case .open: return (SemanticColors.warningText, SemanticColors.warningBg)
            case .approvedForClaimant: return (SemanticColors.successText, SemanticColors.successBg)
            case .rejected: return (SemanticColors.dangerText, SemanticColors.dangerBg)
            case .cancelled: return (SemanticColors.textSecondary, SemanticColors.chipIdleBg)
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(dispute.workerName ?? dispute.employeeCode)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Text("\(dispute.projectName) · Mã NV: \(dispute.employeeCode)")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                }
                Spacer()
                CrmSoftPill(
                    label: CrmLabels.disputeStatusLabel(dispute.status),
                    textColor: statusColor.0,
                    bgColor: statusColor.1
                )
            }

            Text("Người khiếu nại: \(dispute.claimantDisplayName)")
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)

            if let liveRec = dispute.liveEntryRecruiterName, !liveRec.isEmpty {
                Text("Người tuyển hiện tại: \(liveRec)")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
            }

            if !dispute.reason.isEmpty {
                Text("Lý do: \(dispute.reason)")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textPrimary)
            }

            if let qldaSt = dispute.qldaResponseStatus {
                let notePart = dispute.qldaResponseNote.map { " — \($0)" } ?? ""
                Text("QLDA: \(CrmLabels.qldaDisputeResponseStatusLabel(qldaSt))\(notePart)")
                    .font(.caption)
                    .foregroundColor(SemanticColors.infoText)
            }

            let snap = dispute.evidenceSnapshot
            Text("Bằng chứng: \(snap.contactAttemptsCount) tương tác · \(snap.appointmentsCount) lịch hẹn · \(snap.chatMessagesCount) tin nhắn")
                .font(.caption2.monospacedDigit())
                .foregroundColor(SemanticColors.textMuted)

            if let resNote = dispute.resolutionNote, !resNote.isEmpty {
                Text("Quyết định: \(resNote)")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
            }

            if canResolve && dispute.status == .open {
                Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                Button {
                    HapticsManager.selection()
                    resolveDecision = .approveClaimant
                    resolveNote = ""
                    resolveLocalError = nil
                    viewModel.crmMutationError = nil
                    resolvingDispute = dispute
                } label: {
                    Text("Giải quyết khiếu nại")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(viewModel.selectedTheme.primary)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(SemanticColors.chipSelectedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
            }
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: .white,
            borderColor: SemanticColors.cardHairline,
            lineWidth: 0.5,
            showShadow: false
        )
    }

    // MARK: Nested Action Sheets (Reject Handoff / QLDA Respond / Resolve Dispute)

    private func rejectHandoffSheet(for item: CrmPendingHandoffItem) -> some View {
        let trimmed = rejectReason.trimmingCharacters(in: .whitespacesAndNewlines)
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Từ chối tiếp nhận ứng viên \(item.fullName) tại \(item.targetProjectName)")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(SemanticColors.textPrimary)

                HStack {
                    Text("Lý do từ chối *")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer()
                    Text("\(trimmed.count)/500 (tối thiểu 3)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(trimmed.count >= 3 ? SemanticColors.successText : SemanticColors.textMuted)
                }

                TextField("Nhập lý do từ chối (3–500 ký tự)...", text: $rejectReason, axis: .vertical)
                    .lineLimit(3...6)
                    .font(.subheadline)
                    .padding(12)
                    .background(SemanticColors.chipIdleBg)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if let err = rejectLocalError ?? viewModel.crmMutationError, !err.isEmpty {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                }

                Spacer()

                Button {
                    KeyboardDismissal.dismiss()
                    rejectLocalError = nil
                    guard trimmed.count >= 3, trimmed.count <= 500 else {
                        rejectLocalError = "Lý do từ chối tiếp nhận phải từ 3 đến 500 ký tự."
                        return
                    }
                    Task {
                        let ok = await viewModel.rejectCrmHandoff(conversionId: item.conversionId, reason: trimmed)
                        if ok {
                            HapticsManager.success()
                            rejectingHandoff = nil
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    Text(viewModel.crmMutationBusy ? "Đang gửi..." : "Xác nhận từ chối")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(SemanticColors.dangerText)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
            }
            .padding(16)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Từ chối phiếu bàn giao")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { rejectingHandoff = nil }
                }
            }
        }
    }

    private func qldaRespondSheet(for item: CrmQldaPendingDisputeItem) -> some View {
        let theme = viewModel.selectedTheme
        let trimmed = qldaNote.trimmingCharacters(in: .whitespacesAndNewlines)
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Phản hồi QLDA cho hồ sơ \(item.fullName) (\(item.employeeCode))")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(SemanticColors.textPrimary)

                HStack(spacing: 8) {
                    ForEach(CrmQldaDisputeDecision.allCases) { dec in
                        HrpTonalChip(title: CrmLabels.qldaDisputeDecisionLabel(dec), isSelected: qldaDecision == dec) {
                            qldaDecision = dec
                        }
                    }
                }

                HStack {
                    Text(qldaDecision == .declined ? "Lý do không đồng ý *" : "Ghi chú phản hồi (tùy chọn)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer()
                    Text("\(trimmed.count)/1000")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(SemanticColors.textMuted)
                }

                TextField(
                    qldaDecision == .declined ? "Bắt buộc nhập 3–1.000 ký tự..." : "Ghi chú cho bộ phận duyệt...",
                    text: $qldaNote,
                    axis: .vertical
                )
                .lineLimit(3...6)
                .font(.subheadline)
                .padding(12)
                .background(SemanticColors.chipIdleBg)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if let err = qldaLocalError ?? viewModel.crmMutationError, !err.isEmpty {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                }

                Spacer()

                Button {
                    KeyboardDismissal.dismiss()
                    qldaLocalError = nil
                    if qldaDecision == .declined && (trimmed.count < 3 || trimmed.count > 1000) {
                        qldaLocalError = "Khi không đồng ý, vui lòng nhập lý do từ 3 đến 1.000 ký tự."
                        return
                    }
                    if trimmed.count > 1000 {
                        qldaLocalError = "Ghi chú không được vượt quá 1.000 ký tự."
                        return
                    }
                    Task {
                        let ok = await viewModel.qldaRespondCrmDispute(
                            disputeId: item.disputeId,
                            decision: qldaDecision,
                            note: trimmed.isEmpty ? nil : trimmed
                        )
                        if ok {
                            HapticsManager.success()
                            respondingQldaDispute = nil
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    Text(viewModel.crmMutationBusy ? "Đang gửi phản hồi..." : "Gửi phản hồi QLDA")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
            }
            .padding(16)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Phản hồi QLDA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { respondingQldaDispute = nil }
                }
            }
        }
    }

    private func resolveDisputeSheet(for item: CrmAttributionDisputeItem) -> some View {
        let theme = viewModel.selectedTheme
        let trimmed = resolveNote.trimmingCharacters(in: .whitespacesAndNewlines)
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Hồ sơ: \(item.workerName ?? item.employeeCode) · \(item.projectName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                Text("Người khiếu nại: \(item.claimantDisplayName)")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Quyết định giải quyết *")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                        HrpTonalChip(
                            title: CrmLabels.disputeResolveDecisionLabel(.approveClaimant),
                            isSelected: resolveDecision == .approveClaimant
                        ) {
                            resolveDecision = .approveClaimant
                        }
                        HrpTonalChip(
                            title: CrmLabels.disputeResolveDecisionLabel(.reject),
                            isSelected: resolveDecision == .reject
                        ) {
                            resolveDecision = .reject
                        }
                    }
                }

                HStack {
                    Text("Ghi chú quyết định *")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer()
                    Text("\(trimmed.count)/1500 (tối thiểu 3)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(trimmed.count >= 3 ? SemanticColors.successText : SemanticColors.textMuted)
                }

                TextField("Nêu rõ căn cứ chấp thuận hoặc từ chối (3–1.500 ký tự)...", text: $resolveNote, axis: .vertical)
                    .lineLimit(3...6)
                    .font(.subheadline)
                    .padding(12)
                    .background(SemanticColors.chipIdleBg)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if let err = resolveLocalError ?? viewModel.crmMutationError, !err.isEmpty {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                }

                Spacer()

                Button {
                    KeyboardDismissal.dismiss()
                    resolveLocalError = nil
                    guard trimmed.count >= 3, trimmed.count <= 1500 else {
                        resolveLocalError = "Ghi chú quyết định phải từ 3 đến 1.500 ký tự."
                        return
                    }
                    Task {
                        let ok = await viewModel.resolveCrmDispute(
                            disputeId: item.disputeId,
                            expectedVersion: max(1, item.version),
                            decision: resolveDecision,
                            note: trimmed
                        )
                        if ok {
                            HapticsManager.success()
                            resolvingDispute = nil
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    Text(viewModel.crmMutationBusy ? "Đang lưu quyết định..." : "Xác nhận quyết định")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(resolveDecision == .approveClaimant ? theme.primary : SemanticColors.dangerText)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmMutationBusy)
            }
            .padding(16)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Giải quyết khiếu nại")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { resolvingDispute = nil }
                }
            }
        }
    }

    private func performDisputeLookup() async {
        KeyboardDismissal.dismiss()
        lookupError = nil
        guard let normalized = CrmContract.normalizeDisputeLookupKey(lookupKey) else {
            lookupError = "Vui lòng nhập chính xác số điện thoại Việt Nam hoặc CCCD 12 số."
            return
        }
        lookupLoading = true
        let res = await viewModel.lookupCrmDisputes(phoneOrCccd: normalized)
        lookupLoading = false
        switch res {
        case .success(let items, _):
            lookupResults = items
            if items.isEmpty {
                lookupError = "Không tìm thấy hồ sơ dự án khớp với thông tin đã nhập."
            }
        case .failure(let message, _, _, _):
            lookupError = message
        }
    }
}

// MARK: - Sheet 11: Saved Presets Sheet

private struct CrmSavedPresetsSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var newPresetName: String = ""
    @State private var localError: String? = nil
    @State private var presetPendingDelete: CrmFilterPreset? = nil

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Save current query as new preset
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Lưu bộ lọc đang dùng")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                        HStack(spacing: 8) {
                            TextField("Đặt tên bộ lọc (VD: Cần gọi sáng nay)", text: $newPresetName)
                                .font(.subheadline)
                                .padding(.horizontal, 12)
                                .frame(height: 42)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            Button {
                                saveCurrentFiltersAsPreset()
                            } label: {
                                Text("Lưu")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .frame(height: 42)
                                    .background(theme.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .disabled(viewModel.crmMutationBusy)
                        }

                        if let err = localError ?? viewModel.crmMutationError, !err.isEmpty {
                            Text(err)
                                .font(.caption)
                                .foregroundColor(SemanticColors.dangerText)
                        }
                    }
                    .padding(14)
                    .hrpCardSurface(
                        cornerRadius: HrpDesignTokens.radiusCard,
                        fill: .white,
                        borderColor: SemanticColors.cardHairline,
                        lineWidth: 0.5,
                        showShadow: false
                    )

                    // Presets List
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Danh sách bộ lọc đã lưu (\(viewModel.crmPresets.count))")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundColor(SemanticColors.textSecondary)

                        if viewModel.crmPresets.isEmpty {
                            Text("Chưa có bộ lọc nào được lưu.")
                                .font(.subheadline)
                                .foregroundColor(SemanticColors.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(20)
                                .hrpCardSurface(
                                    cornerRadius: HrpDesignTokens.radiusCard,
                                    fill: .white,
                                    borderColor: SemanticColors.cardHairline,
                                    lineWidth: 0.5,
                                    showShadow: false
                                )
                        } else {
                            ForEach(viewModel.crmPresets) { preset in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(preset.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        CrmSoftPill(
                                            label: CrmLabels.presetScopeLabel(preset.scopeKind),
                                            textColor: SemanticColors.chipIdleText,
                                            bgColor: SemanticColors.chipIdleBg
                                        )
                                    }
                                    Spacer()
                                    Button {
                                        HapticsManager.selection()
                                        viewModel.crmQuery = CrmPresetMapper.applyPreset(
                                            preset,
                                            onto: viewModel.crmQuery,
                                            isAgentOnly: viewModel.crmAccess.isAgentOnly
                                        )
                                        dismiss()
                                        Task { await viewModel.loadCrmLeads(reset: true) }
                                    } label: {
                                        Text("Áp dụng")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(theme.primary)
                                            .padding(.horizontal, 12)
                                            .frame(height: 34)
                                            .background(SemanticColors.chipSelectedBg)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(HrpPressableButtonStyle())

                                    Button {
                                        presetPendingDelete = preset
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(SemanticColors.dangerText)
                                            .frame(width: 34, height: 34)
                                            .background(SemanticColors.dangerBg)
                                            .clipShape(Circle())
                                    }
                                    .buttonStyle(HrpPressableButtonStyle())
                                    .accessibilityLabel("Xóa bộ lọc \(preset.name)")
                                }
                                .padding(12)
                                .hrpCardSurface(
                                    cornerRadius: HrpDesignTokens.radiusCard,
                                    fill: .white,
                                    borderColor: SemanticColors.cardHairline,
                                    lineWidth: 0.5,
                                    showShadow: false
                                )
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(SemanticColors.canvasCalm)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Bộ lọc đã lưu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .alert(
                "Xóa bộ lọc đã lưu?",
                isPresented: Binding(
                    get: { presetPendingDelete != nil },
                    set: { if !$0 { presetPendingDelete = nil } }
                ),
                presenting: presetPendingDelete
            ) { preset in
                Button("Hủy", role: .cancel) { presetPendingDelete = nil }
                Button("Xóa", role: .destructive) {
                    Task {
                        _ = await viewModel.deleteCrmPreset(
                            presetId: preset.presetId,
                            expectedVersion: max(1, preset.version)
                        )
                        presetPendingDelete = nil
                    }
                }
            } message: { preset in
                Text("Bạn có chắc muốn xóa bộ lọc \"\(preset.name)\"?")
            }
        }
    }

    private func saveCurrentFiltersAsPreset() {
        KeyboardDismissal.dismiss()
        localError = nil
        let trimmed = newPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 120 else {
            localError = "Tên bộ lọc phải từ 1 đến 120 ký tự."
            return
        }
        let filters = CrmPresetMapper.serializeQuery(
            viewModel.crmQuery,
            isAgentOnly: viewModel.crmAccess.isAgentOnly
        )
        Task {
            let ok = await viewModel.saveCrmPreset(name: trimmed, filters: filters)
            if ok {
                HapticsManager.success()
                newPresetName = ""
            } else {
                HapticsManager.error()
            }
        }
    }
}

// MARK: - Private Shared Visual Helpers & Mappers

private struct CrmIdentifiableConversationTarget: Identifiable, Equatable {
    var id: String { conversationId }
    let conversationId: String
}

private struct CrmSoftPill: View {
    let label: String
    let textColor: Color
    let bgColor: Color

    var body: some View {
        Text(label)
            .font(.caption2.weight(.semibold))
            .foregroundColor(textColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bgColor))
            .lineLimit(1)
    }
}

private struct CrmColorTagChip: View {
    let label: String
    let colorKey: CrmTagColorKey
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let colors = CrmVisualStyle.tagColors(colorKey)
        Button {
            HapticsManager.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(colors.text)
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                }
            }
            .foregroundColor(isSelected ? colors.text : SemanticColors.chipIdleText)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .frame(minHeight: 34)
            .background(Capsule().fill(isSelected ? colors.bg : SemanticColors.chipIdleBg))
            .overlay(
                Capsule().stroke(isSelected ? colors.text.opacity(0.45) : Color.clear, lineWidth: isSelected ? 1 : 0)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.96))
    }
}

private enum CrmVisualStyle {
    static func stageBadge(_ stage: CrmStage) -> (label: String, text: Color, bg: Color) {
        let label = CrmLabels.stageLabel(stage)
        switch stage {
        case .new:
            return (label, Color(hex: 0x0369A1), Color(hex: 0xE0F2FE))
        case .contacting:
            return (label, Color(hex: 0x4338CA), Color(hex: 0xE0E7FF))
        case .interviewScheduled:
            return (label, Color(hex: 0xB45309), Color(hex: 0xFEF3C7))
        case .pendingIntake:
            return (label, Color(hex: 0xC2410C), Color(hex: 0xFFF1E6))
        case .converted:
            return (label, Color(hex: 0x166534), Color(hex: 0xDCFCE7))
        case .closedNoConvert:
            return (label, SemanticColors.textSecondary, SemanticColors.chipIdleBg)
        }
    }

    static func tagColors(_ key: CrmTagColorKey) -> (text: Color, bg: Color) {
        switch key {
        case .sky: return (Color(hex: 0x0369A1), Color(hex: 0xE0F2FE))
        case .teal: return (Color(hex: 0x0F766E), Color(hex: 0xCCFBF1))
        case .blue: return (Color(hex: 0x1D4ED8), Color(hex: 0xDBEAFE))
        case .indigo: return (Color(hex: 0x4338CA), Color(hex: 0xE0E7FF))
        case .amber: return (Color(hex: 0xB45309), Color(hex: 0xFEF3C7))
        case .emerald: return (Color(hex: 0x047857), Color(hex: 0xD1FAE5))
        case .orange: return (Color(hex: 0xC2410C), Color(hex: 0xFFEDD5))
        case .rose: return (Color(hex: 0xBE123C), Color(hex: 0xFFE4E6))
        case .violet: return (Color(hex: 0x6D28D9), Color(hex: 0xEDE9FE))
        case .slate: return (Color(hex: 0x334155), Color(hex: 0xF1F5F9))
        }
    }

    static func attemptChannelIcon(_ channel: CrmAttemptChannel) -> String {
        switch channel {
        case .call: return "phone.fill"
        case .zalo: return "message.fill"
        case .sms: return "bubble.left.fill"
        case .facebook: return "f.cursive.circle.fill"
        case .inPerson: return "person.2.fill"
        case .other: return "ellipsis.bubble.fill"
        }
    }
}

private enum CrmDateSerializer {
    private static let lock = NSLock()
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let isoFracFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func toIso8601(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return isoFormatter.string(from: date)
    }

    static func fromIso8601(_ raw: String?) -> Date? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        lock.lock()
        defer { lock.unlock() }
        return isoFracFormatter.date(from: trimmed) ?? isoFormatter.date(from: trimmed)
    }
}

private enum CrmDetailConverter {
    static func toCareCycleItem(_ detail: CrmCareCycleDetail) -> CrmCareCycleItem {
        let c = detail.cycle
        return CrmCareCycleItem(
            careCycleId: c.careCycleId,
            contactId: c.contactId,
            fullName: detail.contact.fullName,
            primaryPhone: detail.primaryPhone,
            phoneMasked: c.phoneMasked,
            doNotContact: detail.contact.doNotContact,
            workerId: detail.contact.workerId,
            workerCode: detail.linkedWorkerProfile?.workerCode ?? detail.contact.workerCode,
            queueState: c.queueState,
            stage: c.stage,
            assignedAppUserId: c.assignedAppUserId,
            assignedDisplayName: c.assignedDisplayName,
            assignedPersonId: c.assignedPersonId,
            assignedAt: c.assignedAt,
            assignmentOrigin: c.assignmentOrigin,
            priorityReclaimDueAt: c.priorityReclaimDueAt,
            previousAssignedAppUserId: c.previousAssignedAppUserId,
            lastReclaimReason: c.lastReclaimReason,
            reclaimedToPoolCount: c.reclaimedToPoolCount,
            firstAttemptAt: c.firstAttemptAt,
            lastAttemptAt: c.lastAttemptAt,
            lastMeaningfulTouchAt: c.lastMeaningfulTouchAt,
            lastOutcomeCode: c.lastOutcomeCode,
            nextActionDueAt: c.nextActionDueAt,
            latestAppointmentKind: detail.appointments.first?.appointmentKind,
            latestAppointmentStatus: detail.appointments.first?.status,
            latestAppointmentAt: detail.appointments.first?.scheduledAt,
            latestSourceChannel: c.latestSourceChannel,
            latestSourceAt: c.latestSourceAt,
            targetProjectId: c.targetProjectId,
            targetProjectName: c.targetProjectName,
            targetIndustrialParkId: c.targetIndustrialParkId,
            targetIndustrialParkName: c.targetIndustrialParkName,
            targetBriefId: c.targetBriefId,
            hasNewInboundTouch: c.hasNewInboundTouch,
            reappliedAfterDnc: c.reappliedAfterDnc,
            closeReasonCode: c.closeReasonCode,
            closedAt: c.closedAt,
            offboardingOriginKind: c.offboardingOriginKind,
            offboardingPartnerName: c.offboardingPartnerName,
            offboardingLastProjectId: c.offboardingLastProjectId,
            offboardingLastProjectName: c.offboardingLastProjectName,
            offboardingLastOffDate: c.offboardingLastOffDate,
            daysSinceOff: c.daysSinceOff,
            offboardingLeaveReason: c.offboardingLeaveReason,
            stopCareProposedAt: c.stopCareProposedAt,
            stopCareProposedByAppUserId: c.stopCareProposedByAppUserId,
            stopCareProposedByDisplayName: c.stopCareProposedByDisplayName,
            stopCareProposedReasonCode: c.stopCareProposedReasonCode,
            stopCareProposedNote: c.stopCareProposedNote,
            archivedToStopCare: c.archivedToStopCare,
            stopCareAt: c.stopCareAt,
            stopCareByAppUserId: c.stopCareByAppUserId,
            stopCareByDisplayName: c.stopCareByDisplayName,
            stopCareReasonCode: c.stopCareReasonCode,
            stopCareNote: c.stopCareNote,
            linkedWorkerProfile: detail.linkedWorkerProfile,
            intakeStatus: detail.intakeStatus,
            isAdsLocked: c.isAdsLocked,
            tags: c.tags,
            version: c.version,
            createdAt: c.createdAt,
            sourceChannelAccountId: c.sourceChannelAccountId,
            sourceChannelName: c.sourceChannelName,
            sourceExternalAccountId: c.sourceExternalAccountId,
            sourceBranchId: c.sourceBranchId,
            sourceBranchCode: c.sourceBranchCode,
            sourceBranchName: c.sourceBranchName,
            unconfiguredFacebookPage: c.unconfiguredFacebookPage,
            latestEntryType: c.latestEntryType,
            latestAdId: c.latestAdId,
            latestAdName: c.latestAdName,
            latestFbCampaignName: c.latestFbCampaignName
        )
    }
}

private enum CrmPresetMapper {
    static func serializeQuery(_ query: CrmLeadsQuery, isAgentOnly: Bool) -> [String: CrmJsonValue] {
        var payload: [String: CrmJsonValue] = [:]
        if isAgentOnly {
            payload["pool_view"] = .string(CrmPoolView.mine.rawValue)
        } else {
            if let pv = query.poolView { payload["pool_view"] = .string(pv.rawValue) }
            if let pb = query.poolBucket { payload["pool_bucket"] = .string(pb.rawValue) }
            if let orig = query.offboardingOriginKind { payload["offboarding_origin_kind"] = .string(orig.rawValue) }
            if let assignee = query.assignedAppUserId, !assignee.isEmpty { payload["assigned_app_user_id"] = .string(assignee) }
            if query.onlyStopCareProposed { payload["only_stop_care_proposed"] = .bool(true) }
            if let reason = query.stopCareReasonCode { payload["stop_care_reason_code"] = .string(reason.rawValue) }
        }
        if let qs = query.queueState { payload["queue_state"] = .string(qs.rawValue) }
        if let st = query.stage { payload["stage"] = .string(st.rawValue) }
        if let src = query.sourceChannel { payload["source_channel"] = .string(src.rawValue) }
        if let pid = query.targetProjectId, !pid.isEmpty { payload["target_project_id"] = .string(pid) }
        if let park = query.targetIndustrialParkId, !park.isEmpty { payload["target_industrial_park_id"] = .string(park) }
        if let camp = query.campaignId, !camp.isEmpty { payload["campaign_id"] = .string(camp) }
        if let search = query.search, !search.isEmpty { payload["search"] = .string(search) }
        if query.onlyOverdue { payload["only_overdue"] = .bool(true) }
        if query.onlyNewInbound { payload["only_new_inbound"] = .bool(true) }
        if query.onlyReappliedDnc { payload["only_reapplied_dnc"] = .bool(true) }
        if !query.tagIds.isEmpty { payload["tag_ids"] = .array(query.tagIds.map { .string($0) }) }
        if let sched = query.scheduleFilter { payload["schedule_filter"] = .string(sched.rawValue) }
        if let minOff = query.minOffDays { payload["min_off_days"] = .int(minOff) }
        if let onlyPhone = query.onlyWithPhone { payload["only_with_phone"] = .bool(onlyPhone) }
        if let sb = query.sourceBranchId, !sb.isEmpty { payload["source_branch_id"] = .string(sb) }
        if let sc = query.sourceChannelAccountId, !sc.isEmpty { payload["source_channel_account_id"] = .string(sc) }
        return payload
    }

    static func applyPreset(
        _ preset: CrmFilterPreset,
        onto base: CrmLeadsQuery,
        isAgentOnly: Bool
    ) -> CrmLeadsQuery {
        let p = preset.filterPayload
        var next = CrmLeadsQuery()
        next.page = 1
        next.pageSize = base.pageSize

        func str(_ keys: String...) -> String? {
            for k in keys {
                if let val = p[k]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !val.isEmpty {
                    return val
                }
            }
            return nil
        }
        func flag(_ keys: String...) -> Bool? {
            for k in keys {
                if let val = p[k]?.boolValue { return val }
            }
            return nil
        }

        if isAgentOnly {
            next.poolView = .mine
        } else {
            next.poolView = str("pool_view", "poolView").flatMap { CrmPoolView(rawValue: $0.uppercased()) } ?? base.poolView
            next.poolBucket = str("pool_bucket", "poolBucket").flatMap { CrmPoolBucket(rawValue: $0.uppercased()) }
            next.offboardingOriginKind = str("offboarding_origin_kind", "offboardingOriginKind").flatMap { CrmOffboardingOriginKind.fromRaw($0) }
            next.assignedAppUserId = str("assigned_app_user_id", "assignedAppUserId")
            next.onlyStopCareProposed = flag("only_stop_care_proposed", "onlyStopCareProposed") ?? false
            next.stopCareReasonCode = str("stop_care_reason_code", "stopCareReasonCode").flatMap { CrmStopCareReasonCode.fromRaw($0) }
        }

        next.queueState = str("queue_state", "queueState").flatMap { CrmListQueueStateFilter(rawValue: $0.uppercased()) }
        next.stage = str("stage").flatMap { CrmStage.fromRaw($0) }
        next.sourceChannel = str("source_channel", "sourceChannel").flatMap { CrmSourceChannel.fromRaw($0) }
        next.targetProjectId = str("target_project_id", "targetProjectId")
        next.targetIndustrialParkId = str("target_industrial_park_id", "targetIndustrialParkId")
        next.campaignId = str("campaign_id", "campaignId")
        next.search = str("search")
        next.onlyOverdue = flag("only_overdue", "onlyOverdue") ?? false
        next.onlyNewInbound = flag("only_new_inbound", "onlyNewInbound") ?? false
        next.onlyReappliedDnc = flag("only_reapplied_dnc", "onlyReappliedDnc") ?? false
        next.tagIds = p["tag_ids"]?.stringArrayValue ?? p["tagIds"]?.stringArrayValue ?? []
        next.scheduleFilter = str("schedule_filter", "scheduleFilter").flatMap { CrmScheduleFilter(rawValue: $0.uppercased()) }
        next.minOffDays = p["min_off_days"]?.intValue ?? p["minOffDays"]?.intValue
        next.onlyWithPhone = flag("only_with_phone", "onlyWithPhone")
        next.sourceBranchId = str("source_branch_id", "sourceBranchId")
        next.sourceChannelAccountId = str("source_channel_account_id", "sourceChannelAccountId")
        return next
    }
}
