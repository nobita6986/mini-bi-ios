import SwiftUI
import UIKit

// MARK: - CRM Mobile Đợt 2 — Native Omnichannel Inbox (`Hộp thư` Zalo OA & Fanpage) & 360° Embedded Chat
// Visual Calm compliant, safe down to 375pt (iPhone SE), strict RBAC + SEC-03 guard + active-only polling.

public struct CrmInboxTabView: View {
    @ObservedObject public var viewModel: MiniBiViewModel
    public var onOpenLeadDetail: (String) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var searchText: String = ""
    @State private var isFilterSheetPresented: Bool = false
    @State private var didInitialLoad: Bool = false
    @State private var searchDebounceTask: Task<Void, Never>? = nil

    public init(
        viewModel: MiniBiViewModel,
        onOpenLeadDetail: @escaping (String) -> Void
    ) {
        self.viewModel = viewModel
        self.onOpenLeadDetail = onOpenLeadDetail
    }

    private var theme: MiniBiThemePalette {
        viewModel.selectedTheme
    }

    private var isManagerOrAdmin: Bool {
        viewModel.crmAccess.isManagerOrAdmin
    }

    private var roleTabs: [CrmInboxTabSpec] {
        CrmInboxContract.getInboxTabsForRole(canManageCrm: isManagerOrAdmin)
    }

    private var activeFilterCount: Int {
        viewModel.crmInboxQuery.activeFilterCount(canManageCrm: isManagerOrAdmin)
    }

    public var body: some View {
        VStack(spacing: 0) {
            searchAndToolbarRow
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Color.white)

            bucketChipStrip
                .padding(.bottom, 8)
                .background(Color.white)

            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)

            conversationsListView
        }
        .background(SemanticColors.canvasCalm)
        .task {
            guard viewModel.canOperateCrmInbox else { return }
            viewModel.reconcileCrmInboxQueryForCurrentRole()
            if !didInitialLoad {
                didInitialLoad = true
                searchText = viewModel.crmInboxQuery.search ?? ""
                await viewModel.loadCrmInboxConversations(reset: true)
            }
        }
        .onAppear {
            searchText = viewModel.crmInboxQuery.search ?? ""
            if scenePhase == .active && viewModel.crmInboxSelectedConversationId == nil {
                viewModel.startCrmInboxListPolling(isSceneActive: true)
            }
        }
        .onDisappear {
            searchDebounceTask?.cancel()
            searchDebounceTask = nil
            viewModel.stopCrmInboxListPolling()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active && viewModel.crmInboxSelectedConversationId == nil {
                viewModel.startCrmInboxListPolling(isSceneActive: true)
            } else {
                viewModel.stopCrmInboxListPolling()
            }
        }
        .onChange(of: viewModel.canOperateCrmInbox) { canOperate in
            if canOperate {
                viewModel.reconcileCrmInboxQueryForCurrentRole()
                if !didInitialLoad {
                    didInitialLoad = true
                    searchText = viewModel.crmInboxQuery.search ?? ""
                    Task { await viewModel.loadCrmInboxConversations(reset: true) }
                }
                if scenePhase == .active && viewModel.crmInboxSelectedConversationId == nil {
                    viewModel.startCrmInboxListPolling(isSceneActive: true)
                }
            } else {
                viewModel.stopCrmInboxListPolling()
            }
        }
        .onChange(of: viewModel.crmInboxSelectedConversationId) { selectedId in
            if selectedId != nil {
                viewModel.stopCrmInboxListPolling()
            } else if scenePhase == .active && viewModel.canOperateCrmInbox {
                viewModel.startCrmInboxListPolling(isSceneActive: true)
            }
        }
        .sheet(isPresented: $isFilterSheetPresented) {
            CrmInboxFilterSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
    }

    // MARK: - Unified Borderless Tonal Search Bar + Filter Button (+ Manager Claim Next)

    private var searchAndToolbarRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(SemanticColors.textMuted)
                TextField("Tìm khách hàng, SĐT, tin nhắn...", text: $searchText)
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textPrimary)
                    .submitLabel(.search)
                    .onSubmit {
                        applySearchImmediately()
                    }
                    .onChange(of: searchText) { newValue in
                        scheduleDebouncedSearch(newValue)
                    }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        applySearchImmediately()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(SemanticColors.textMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Xóa từ khóa tìm kiếm hộp thư")
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(SemanticColors.chipIdleBg)
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

            Button {
                HapticsManager.selection()
                isFilterSheetPresented = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 15, weight: .semibold))
                    if activeFilterCount > 0 {
                        Text("\(activeFilterCount)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(theme.primary))
                    }
                }
                .foregroundColor(activeFilterCount > 0 ? SemanticColors.chipSelectedText : SemanticColors.chipIdleText)
                .padding(.horizontal, 10)
                .frame(minWidth: 38, minHeight: 38)
                .background(activeFilterCount > 0 ? SemanticColors.chipSelectedBg : SemanticColors.chipIdleBg)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityLabel("Bộ lọc hộp thư")
            .accessibilityIdentifier("crm_inbox_filter_button")

            if isManagerOrAdmin {
                Button {
                    HapticsManager.lightImpact()
                    Task { _ = await viewModel.claimNextCrmInboxConversation() }
                } label: {
                    Image(systemName: "person.wave.2")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(theme.primary)
                        .frame(width: 38, height: 38)
                        .background(SemanticColors.chipSelectedBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmInboxThreadMutating)
                .accessibilityLabel(CrmInboxLabels.claimNextButton)
                .accessibilityIdentifier("crm_inbox_claim_next_toolbar_button")
            }
        }
    }

    // MARK: - Single Slim Horizontal Bucket Row (4 Tabs Manager / 1 Tab Agent)

    private var bucketChipStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(roleTabs) { spec in
                    let isSelected = viewModel.crmInboxQuery.bucket == spec.bucket
                    let count = spec.count(from: viewModel.crmInboxBucketCounts)
                    HrpTonalChip(
                        title: spec.labelVi,
                        isSelected: isSelected,
                        badgeCount: count > 0 ? count : nil,
                        accessibilityId: "crm_inbox_bucket_\(spec.bucket.rawValue.lowercased())"
                    ) {
                        guard viewModel.crmInboxQuery.bucket != spec.bucket else { return }
                        viewModel.crmInboxQuery.bucket = spec.bucket
                        Task { await viewModel.loadCrmInboxConversations(reset: true) }
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    // MARK: - Conversations List

    private var conversationsListView: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(
                        viewModel.crmInboxTotal > 0
                            ? "Đang hiển thị \(viewModel.crmInboxConversations.count) / \(viewModel.crmInboxTotal) hội thoại"
                            : "Danh sách hội thoại đa kênh"
                    )
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textMuted)

                    Spacer()

                    if activeFilterCount > 0 {
                        Button("Xóa bộ lọc") {
                            viewModel.crmInboxQuery.channelKind = nil
                            viewModel.crmInboxQuery.onlySlaBreached = false
                            viewModel.crmInboxQuery.assignedAppUserId = nil
                            Task { await viewModel.loadCrmInboxConversations(reset: true) }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.primary)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.top, 2)

                if let err = viewModel.crmInboxError, !err.isEmpty {
                    inboxErrorCard(message: err) {
                        Task { await viewModel.loadCrmInboxConversations(reset: true) }
                    }
                }

                if viewModel.crmInboxLoading && viewModel.crmInboxConversations.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView()
                            .tint(theme.primary)
                        Text("Đang tải danh sách hội thoại...")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                } else if viewModel.crmInboxConversations.isEmpty {
                    emptyConversationsCard
                } else {
                    ForEach(viewModel.crmInboxConversations) { item in
                        CrmInboxConversationCardView(
                            item: item,
                            effectiveUnreadCount: viewModel.effectiveCrmInboxUnreadCount(for: item),
                            canManageCrm: isManagerOrAdmin,
                            theme: theme
                        ) {
                            HapticsManager.selection()
                            Task { await viewModel.selectCrmInboxConversation(item.conversationId) }
                        }
                    }

                    if viewModel.crmInboxHasMore {
                        HrpLoadMoreButton(
                            title: "Tải thêm hội thoại",
                            loadedCount: viewModel.crmInboxConversations.count,
                            totalCount: viewModel.crmInboxTotal,
                            isLoading: viewModel.crmInboxLoading,
                            theme: theme
                        ) {
                            Task { await viewModel.loadMoreCrmInboxConversations() }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.loadCrmInboxConversations(reset: true)
            }
        }
    }

    private var emptyConversationsCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 30))
                .foregroundColor(SemanticColors.textMuted)
            Text("Chưa có hội thoại trong mục này")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(SemanticColors.textPrimary)
            Text("Các tin nhắn từ Zalo OA và Fanpage Facebook phù hợp sẽ xuất hiện tại đây.")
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

    private func inboxErrorCard(message: String, onRetry: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(SemanticColors.dangerText)
            Text(message)
                .font(.caption.weight(.medium))
                .foregroundColor(SemanticColors.dangerText)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Thử lại", action: onRetry)
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.primary)
        }
        .padding(12)
        .background(SemanticColors.dangerBg)
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
    }

    private func applySearchImmediately() {
        searchDebounceTask?.cancel()
        searchDebounceTask = nil
        let clean = CrmInboxContract.sanitizeSearchQuery(searchText)
        guard viewModel.crmInboxQuery.search != clean else { return }
        viewModel.crmInboxQuery.search = clean
        Task { await viewModel.loadCrmInboxConversations(reset: true) }
    }

    private func scheduleDebouncedSearch(_ raw: String) {
        searchDebounceTask?.cancel()
        let clean = CrmInboxContract.sanitizeSearchQuery(raw)
        if clean == viewModel.crmInboxQuery.search { return }
        searchDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 340_000_000)
            guard !Task.isCancelled else { return }
            viewModel.crmInboxQuery.search = clean
            await viewModel.loadCrmInboxConversations(reset: true)
        }
    }
}

// MARK: - Conversation Summary Card (>= 48pt Full-Card Tap, Hairline Border, 375pt Safe)

private struct CrmInboxConversationCardView: View {
    let item: CrmInboxConversationSummary
    let effectiveUnreadCount: Int
    let canManageCrm: Bool
    let theme: MiniBiThemePalette
    let onTap: () -> Void

    private var hasUnread: Bool {
        effectiveUnreadCount > 0
    }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 11) {
                ZStack(alignment: .bottomTrailing) {
                    HrpInitialsAvatar(
                        fullName: item.displayTitle,
                        tint: item.channelKind == .zaloOa ? Color(hex: 0x0284C7) : Color(hex: 0x2563EB),
                        size: 42
                    )
                    Text(item.channelKind == .zaloOa ? "Z" : "F")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 16, height: 16)
                        .background(
                            Circle().fill(item.channelKind == .zaloOa ? Color(hex: 0x0284C7) : Color(hex: 0x1D4ED8))
                        )
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: 2, y: 2)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(item.displayTitle)
                            .font(.subheadline.weight(hasUnread ? .bold : .semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if let lastAt = item.lastMessageAt, !lastAt.isEmpty {
                            Text(HrpDateFormatting.isoToDisplayDateTime(lastAt))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(hasUnread ? theme.primary : SemanticColors.textMuted)
                                .lineLimit(1)
                        }
                    }

                    HStack(alignment: .center, spacing: 8) {
                        Text(item.lastMessagePreview?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                             ? item.lastMessagePreview!
                             : "Chưa có nội dung tin nhắn")
                            .font(.caption.weight(hasUnread ? .semibold : .regular))
                            .foregroundColor(hasUnread ? SemanticColors.textPrimary : SemanticColors.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if hasUnread {
                            Text("\(effectiveUnreadCount)")
                                .font(.system(size: 11, weight: .bold).monospacedDigit())
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Capsule().fill(theme.primary))
                                .fixedSize(horizontal: true, vertical: false)
                                .accessibilityIdentifier("crm_inbox_unread_badge_\(item.conversationId)")
                        }
                    }

                    HrpFlowLayout(spacing: 6, rowSpacing: 5) {
                        CrmInboxPill(
                            label: item.channelKind.shortLabelVi,
                            textColor: item.channelKind == .zaloOa ? Color(hex: 0x0369A1) : Color(hex: 0x1D4ED8),
                            bgColor: item.channelKind == .zaloOa ? Color(hex: 0xE0F2FE) : Color(hex: 0xDBEAFE)
                        )

                        if item.slaBreached {
                            CrmInboxPill(
                                label: CrmInboxLabels.slaBreachedBadge,
                                textColor: SemanticColors.dangerText,
                                bgColor: SemanticColors.dangerBg
                            )
                        }

                        if item.humanActive {
                            CrmInboxPill(
                                label: CrmInboxLabels.tabHumanActive,
                                textColor: SemanticColors.infoText,
                                bgColor: SemanticColors.infoBg
                            )
                        } else if item.botActive {
                            CrmInboxPill(
                                label: CrmInboxLabels.botBadgeLabel,
                                textColor: SemanticColors.chipIdleText,
                                bgColor: SemanticColors.chipIdleBg
                            )
                        }

                        if let phone = item.primaryPhone, !phone.isEmpty {
                            let safeLabel = (item.phoneMasked && !phone.contains("*")) ? "Đã ẩn SĐT" : phone
                            CrmInboxPill(
                                label: safeLabel,
                                textColor: item.phoneMasked ? SemanticColors.textMuted : SemanticColors.successText,
                                bgColor: item.phoneMasked ? SemanticColors.chipIdleBg : SemanticColors.successBg
                            )
                        } else if !item.hasPhone {
                            CrmInboxPill(
                                label: "Chưa có SĐT",
                                textColor: SemanticColors.textMuted,
                                bgColor: SemanticColors.chipIdleBg
                            )
                        }

                        if canManageCrm {
                            if let assignee = item.assignedDisplayName, !assignee.isEmpty {
                                CrmInboxPill(
                                    label: assignee,
                                    textColor: SemanticColors.chipIdleText,
                                    bgColor: SemanticColors.chipIdleBg
                                )
                            } else if item.queueState != .assigned {
                                CrmInboxPill(
                                    label: "Chưa gán",
                                    textColor: SemanticColors.warningText,
                                    bgColor: SemanticColors.warningBg
                                )
                            }
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .hrpCardSurface(
                cornerRadius: HrpDesignTokens.radiusCard,
                fill: .white,
                borderColor: item.slaBreached ? SemanticColors.dangerBorder : SemanticColors.cardHairline,
                lineWidth: item.slaBreached ? 0.8 : 0.5,
                showShadow: false
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.99))
        .accessibilityIdentifier("crm_inbox_conv_\(item.conversationId)")
    }
}

// MARK: - Inbox Filter Sheet (Manager Staff Filter + SLA 10m + Claim Next)

private struct CrmInboxFilterSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var draftChannel: CrmInboxChannelKind? = nil
    @State private var draftOnlySlaBreached: Bool = false
    @State private var draftAssigneeId: String = ""

    var body: some View {
        let theme = viewModel.selectedTheme
        let canManage = viewModel.crmAccess.isManagerOrAdmin
        let assignees = viewModel.crmCatalogs?.crmAssignees ?? []

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kênh kết nối")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                            HrpTonalChip(title: "Tất cả kênh", isSelected: draftChannel == nil) {
                                draftChannel = nil
                            }
                            ForEach(CrmInboxChannelKind.allCases) { kind in
                                HrpTonalChip(title: kind.labelVi, isSelected: draftChannel == kind) {
                                    draftChannel = (draftChannel == kind) ? nil : kind
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(CrmInboxLabels.slaBreachedBadge, isOn: $draftOnlySlaBreached)
                            .font(.subheadline)
                            .tint(theme.primary)
                    }
                    .padding(12)
                    .background(SemanticColors.canvasCalm)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

                    if canManage {
                        if !assignees.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Nhân sự tư vấn")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                Picker("Nhân sự tư vấn", selection: $draftAssigneeId) {
                                    Text("Tất cả nhân sự").tag("")
                                    ForEach(assignees) { staff in
                                        Text(staff.displayName).tag(staff.appUserId)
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
                            Text("Thao tác điều phối nhanh")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Button {
                                HapticsManager.lightImpact()
                                Task {
                                    let claimedId = await viewModel.claimNextCrmInboxConversation()
                                    if claimedId != nil {
                                        dismiss()
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    if viewModel.crmInboxThreadMutating {
                                        ProgressView().scaleEffect(0.85).tint(theme.primary)
                                    } else {
                                        Image(systemName: "person.wave.2.fill")
                                            .font(.system(size: 14, weight: .semibold))
                                    }
                                    Text(CrmInboxLabels.claimNextButton)
                                        .font(.subheadline.weight(.semibold))
                                }
                                .foregroundColor(theme.primary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(SemanticColors.chipSelectedBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .disabled(viewModel.crmInboxThreadMutating)
                            .accessibilityIdentifier("crm_inbox_filter_claim_next_button")
                        }
                    }
                }
                .padding(16)
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {
                        HapticsManager.selection()
                        draftChannel = nil
                        draftOnlySlaBreached = false
                        draftAssigneeId = ""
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
                        viewModel.crmInboxQuery.channelKind = draftChannel
                        viewModel.crmInboxQuery.onlySlaBreached = draftOnlySlaBreached
                        viewModel.crmInboxQuery.assignedAppUserId = canManage && !draftAssigneeId.isEmpty ? draftAssigneeId : nil
                        dismiss()
                        Task { await viewModel.loadCrmInboxConversations(reset: true) }
                    } label: {
                        Text("Áp dụng")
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
            .navigationTitle("Bộ lọc hộp thư")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .onAppear {
            draftChannel = viewModel.crmInboxQuery.channelKind
            draftOnlySlaBreached = viewModel.crmInboxQuery.onlySlaBreached
            draftAssigneeId = canManage ? (viewModel.crmInboxQuery.assignedAppUserId ?? "") : ""
        }
    }
}

// MARK: - Full Native Chat Thread Sheet (`GET /api/crm/inbox/conversations/{id}?limit=60`)

public struct CrmInboxThreadSheet: View {
    @ObservedObject public var viewModel: MiniBiViewModel
    public let conversationId: String
    public var onRequestOpenLeadDetail: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var draftText: String = ""
    @State private var isManualQuickReplyOpen: Bool = false
    @State private var isAssignStaffSheetPresented: Bool = false
    @State private var assignStaffMode: CrmInboxAssignAction = .assign
    @State private var isAttachPhoneSheetPresented: Bool = false
    @State private var isZnsInviteSheetPresented: Bool = false
    @State private var didInitialScrollToBottom: Bool = false
    @State private var isNearBottom: Bool = true
    @State private var hasUnreadScrolledUpIndicator: Bool = false

    private static let bottomAnchorId = "crm_inbox_thread_bottom_anchor"

    public init(
        viewModel: MiniBiViewModel,
        conversationId: String,
        onRequestOpenLeadDetail: ((String) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.conversationId = conversationId
        self.onRequestOpenLeadDetail = onRequestOpenLeadDetail
    }

    private var theme: MiniBiThemePalette {
        viewModel.selectedTheme
    }

    private var isManagerOrAdmin: Bool {
        viewModel.crmAccess.isManagerOrAdmin
    }

    private var thread: CrmInboxThreadDetail? {
        guard let active = viewModel.crmInboxActiveThread else { return nil }
        if let activeConvId = active.conversation?.conversationId,
           activeConvId.caseInsensitiveCompare(conversationId) != .orderedSame {
            return nil
        }
        return active
    }

    private var slashQuery: String? {
        CrmInboxContract.extractTrailingSlashQuery(from: draftText)
    }

    private var shouldShowQuickRepliesPopup: Bool {
        guard let thread, thread.canSendComposerMessage() else { return false }
        return isManualQuickReplyOpen || slashQuery != nil
    }

    private var filteredQuickReplies: [CrmInboxQuickReply] {
        CrmInboxContract.filterAndPrioritizeQuickReplies(
            snippets: viewModel.crmInboxQuickReplies,
            preferredProjectId: thread?.preferredQuickReplyProjectId,
            slashQuery: slashQuery
        )
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let thread {
                    windowStatusBanner(thread: thread)
                    if let protectedBanner = viewModel.crmInboxProtectedOwnerBanner, !protectedBanner.isEmpty {
                        protectedOwnerBannerView(protectedBanner)
                    }
                    messagesScrollArea(thread: thread)
                    bottomDockArea(thread: thread)
                } else if viewModel.crmInboxThreadLoading {
                    VStack(spacing: 12) {
                        ProgressView().tint(theme.primary)
                        Text("Đang tải hội thoại...")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let err = viewModel.crmInboxThreadError, !err.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.bubble")
                            .font(.system(size: 34))
                            .foregroundColor(SemanticColors.dangerText)
                        Text(err)
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("Thử lại") {
                            Task { await viewModel.loadCrmInboxThread(conversationId: conversationId) }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(theme.primary)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text("Không tìm thấy hội thoại.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(SemanticColors.canvasCalm)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        viewModel.closeCrmInboxThread()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(thread?.resolvedDisplayTitle ?? "Hội thoại CRM")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .lineLimit(1)
                        if let conv = thread?.conversation {
                            let sub = [conv.channelKind.shortLabelVi, conv.channelAccountName]
                                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                                .filter { !$0.isEmpty }
                                .joined(separator: " · ")
                            Text(sub)
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                                .lineLimit(1)
                        }
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let thread {
                        // Strict masked-phone guard: hidden & blocked whenever phone_masked == true or contains '*'
                        if thread.dialableUnmaskedPrimaryPhone != nil {
                            Button {
                                HapticsManager.lightImpact()
                                viewModel.startCrmInboxPhoneCall(thread: thread)
                            } label: {
                                Image(systemName: "phone.fill")
                                    .foregroundColor(Color(hex: 0x047857))
                            }
                            .accessibilityLabel("Gọi điện cho khách hàng")
                            .accessibilityIdentifier("crm_inbox_thread_call_button")
                        }

                        Menu {
                            if let cycleId = thread.resolvedCareCycleId, !cycleId.isEmpty {
                                Button {
                                    onRequestOpenLeadDetail?(cycleId)
                                } label: {
                                    Label(CrmInboxLabels.openProfile360Cta, systemImage: "person.text.rectangle")
                                }
                            }

                            if thread.canAttachPhone(canManageCrm: isManagerOrAdmin) {
                                Button {
                                    viewModel.crmInboxThreadMutationError = nil
                                    isAttachPhoneSheetPresented = true
                                } label: {
                                    Label(CrmInboxLabels.attachPhoneManualCta, systemImage: "phone.badge.plus")
                                }
                            }

                            if thread.canSendZnsInvite {
                                Button {
                                    viewModel.crmInboxThreadMutationError = nil
                                    isZnsInviteSheetPresented = true
                                } label: {
                                    Label(CrmInboxLabels.sendZnsInviteCta, systemImage: "paperplane.circle")
                                }
                            }

                            if isManagerOrAdmin {
                                if thread.cycle?.queueState == .assigned {
                                    Button {
                                        assignStaffMode = .reassign
                                        isAssignStaffSheetPresented = true
                                    } label: {
                                        Label(CrmInboxLabels.reassignStaffMenuTitle, systemImage: "arrow.triangle.swap")
                                    }
                                } else {
                                    Button {
                                        Task {
                                            await viewModel.assignCrmInboxConversation(
                                                conversationId: conversationId,
                                                action: .claim
                                            )
                                        }
                                    } label: {
                                        Label(CrmInboxLabels.sec03ClaimNowButton, systemImage: "hand.raised.fill")
                                    }
                                    Button {
                                        assignStaffMode = .assign
                                        isAssignStaffSheetPresented = true
                                    } label: {
                                        Label(CrmInboxLabels.sec03AssignStaffButton, systemImage: "person.badge.plus")
                                    }
                                }
                            }

                            Divider()

                            Button {
                                Task { await viewModel.loadCrmInboxThread(conversationId: conversationId) }
                            } label: {
                                Label("Tải lại hội thoại", systemImage: "arrow.clockwise")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("Tùy chọn hội thoại")
                        .accessibilityIdentifier("crm_inbox_thread_menu")
                    }
                }
            }
        }
        .task(id: conversationId) {
            didInitialScrollToBottom = false
            isNearBottom = true
            hasUnreadScrolledUpIndicator = false
            if thread == nil {
                await viewModel.loadCrmInboxThread(conversationId: conversationId)
            }
            await viewModel.loadCrmInboxQuickRepliesIfNeeded()
        }
        .onAppear {
            viewModel.startCrmInboxThreadPolling(
                conversationId: conversationId,
                isSceneActive: scenePhase == .active
            )
        }
        .onDisappear {
            viewModel.stopCrmInboxThreadPolling()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                viewModel.startCrmInboxThreadPolling(conversationId: conversationId, isSceneActive: true)
            } else {
                viewModel.stopCrmInboxThreadPolling()
            }
        }
        .onChange(of: viewModel.canOperateCrmInbox) { canOperate in
            if canOperate {
                if thread == nil {
                    Task {
                        await viewModel.loadCrmInboxThread(conversationId: conversationId)
                        await viewModel.loadCrmInboxQuickRepliesIfNeeded()
                    }
                }
                if scenePhase == .active {
                    viewModel.startCrmInboxThreadPolling(conversationId: conversationId, isSceneActive: true)
                }
            } else {
                viewModel.stopCrmInboxThreadPolling()
            }
        }
        .sheet(isPresented: $isAssignStaffSheetPresented) {
            CrmInboxAssignStaffSheet(
                viewModel: viewModel,
                conversationId: conversationId,
                action: assignStaffMode
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: $isAttachPhoneSheetPresented) {
            CrmInboxAttachPhoneSheet(
                viewModel: viewModel,
                conversationId: conversationId
            )
            .hrpSheetPresentation(detents: [.medium])
        }
        .sheet(isPresented: $isZnsInviteSheetPresented) {
            if let thread {
                CrmInboxZnsInviteSheet(
                    viewModel: viewModel,
                    thread: thread
                )
                .hrpSheetPresentation(detents: [.medium])
            }
        }
        .sheet(item: $viewModel.crmQuickLogTarget) { lead in
            CrmQuickLogSheet(viewModel: viewModel, lead: lead)
                .hrpSheetPresentation(detents: [.large])
        }
    }

    // MARK: - Window Status Banner (5 States) & Protected Owner Banner

    private func windowStatusBanner(thread: CrmInboxThreadDetail) -> some View {
        let status = CrmInboxContract.resolveInboxWindowStatus(thread: thread)
        let colors = windowStatusColors(status.tone)
        let hasZnsCta = status.recommendZnsInvite && thread.canSendZnsInvite
        let hasAttachPhoneCta = !hasZnsCta && thread.shouldOfferAttachPhoneBeforeZns(canManageCrm: isManagerOrAdmin)
        let row2Text: String? = {
            if let s = status.secondaryText, !s.isEmpty {
                return s
            }
            if status.kind == .windowExpired && (hasZnsCta || hasAttachPhoneCta) {
                return "Gửi lời mời ZNS để mở lại hội thoại"
            }
            return nil
        }()
        let showsSecondRow = (row2Text != nil) || hasZnsCta || hasAttachPhoneCta

        return VStack(alignment: .leading, spacing: 4) {
            // Row 1: Single slim 1-line strip (status icon + compact window label + red SLA pill + white 360° pill)
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: windowStatusIcon(status.kind))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(colors.text)

                Text(status.compactTitle)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(colors.text)
                    .lineLimit(1)
                    .accessibilityIdentifier("crm_inbox_window_status_title")

                if thread.slaBreached {
                    Text(CrmInboxLabels.slaBreachedCompactBadge)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(SemanticColors.dangerText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(SemanticColors.dangerBg))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityIdentifier("crm_inbox_window_sla_badge")
                }

                Spacer(minLength: 4)

                if let cycleId = thread.resolvedCareCycleId, !cycleId.isEmpty, onRequestOpenLeadDetail != nil {
                    Button {
                        HapticsManager.selection()
                        onRequestOpenLeadDetail?(cycleId)
                    } label: {
                        Text(CrmInboxLabels.openProfile360CompactChip)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.chipIdleText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.95))
                            .clipShape(Capsule())
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("crm_inbox_open_360_chip")
                }
            }

            // Row 2: Shown ONLY when secondaryText (expired / handover / CSKH) or ZNS / Attach-Phone CTA is active
            if showsSecondRow {
                HStack(alignment: .center, spacing: 8) {
                    if let row2Text {
                        Text(row2Text)
                            .font(.caption2)
                            .foregroundColor(colors.text.opacity(0.88))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 4)

                    if hasZnsCta {
                        Button {
                            HapticsManager.lightImpact()
                            viewModel.crmInboxThreadMutationError = nil
                            isZnsInviteSheetPresented = true
                        } label: {
                            Text(CrmInboxLabels.sendZnsInviteCta)
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(theme.primary)
                                .clipShape(Capsule())
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("crm_inbox_banner_zns_cta")
                    } else if hasAttachPhoneCta {
                        Button {
                            HapticsManager.lightImpact()
                            viewModel.crmInboxThreadMutationError = nil
                            isAttachPhoneSheetPresented = true
                        } label: {
                            Text(CrmInboxLabels.attachPhoneBannerCta)
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(theme.primary)
                                .clipShape(Capsule())
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("crm_inbox_banner_attach_phone_cta")
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(colors.bg)
        .overlay(alignment: .bottom) {
            Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
        }
    }

    private func protectedOwnerBannerView(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.caption.weight(.semibold))
                .foregroundColor(SemanticColors.warningText)
                .padding(.top, 1)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundColor(SemanticColors.warningText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(SemanticColors.warningBg)
        .overlay(alignment: .bottom) {
            Rectangle().fill(SemanticColors.warningBorder).frame(height: 0.5)
        }
    }

    // MARK: - Messages Scroll Area (Preserves Scroll Position When Reading Older Messages)

    private func messagesScrollArea(thread: CrmInboxThreadDetail) -> some View {
        let canAttach = thread.canAttachPhone(canManageCrm: isManagerOrAdmin)

        return ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if thread.messages.isEmpty {
                            Text("Chưa có tin nhắn nào trong hội thoại này.")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textMuted)
                                .padding(.vertical, 36)
                        } else {
                            ForEach(thread.messages) { msg in
                                CrmInboxMessageBubbleView(
                                    message: msg,
                                    showAttachPhoneChip: canAttach,
                                    theme: theme,
                                    onAttachExtractedPhone: { extractedPhone in
                                        Task {
                                            _ = await viewModel.attachPhoneToCrmInboxConversation(
                                                conversationId: conversationId,
                                                phone: extractedPhone,
                                                isSharedPhone: false
                                            )
                                        }
                                    }
                                )
                                .id(msg.messageId)
                            }
                        }

                        Color.clear
                            .frame(height: 2)
                            .id(Self.bottomAnchorId)
                            .onAppear {
                                isNearBottom = true
                                hasUnreadScrolledUpIndicator = false
                            }
                            .onDisappear {
                                isNearBottom = false
                            }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .scrollDismissesKeyboard(.interactively)

                if hasUnreadScrolledUpIndicator {
                    Button {
                        HapticsManager.selection()
                        hasUnreadScrolledUpIndicator = false
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(Self.bottomAnchorId, anchor: .bottom)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down")
                                .font(.caption2.weight(.bold))
                            Text("Tin nhắn mới")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(theme.primary))
                        .shadow(color: Color.black.opacity(0.12), radius: 4, x: 0, y: 2)
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .padding(.bottom, 10)
                }
            }
            .onAppear {
                if !didInitialScrollToBottom && !thread.messages.isEmpty {
                    didInitialScrollToBottom = true
                    DispatchQueue.main.async {
                        proxy.scrollTo(Self.bottomAnchorId, anchor: .bottom)
                    }
                }
            }
            .onChange(of: thread.messages.last?.messageId) { newLastId in
                guard newLastId != nil else { return }
                if !didInitialScrollToBottom {
                    didInitialScrollToBottom = true
                    proxy.scrollTo(Self.bottomAnchorId, anchor: .bottom)
                } else if isNearBottom {
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(Self.bottomAnchorId, anchor: .bottom)
                    }
                } else {
                    hasUnreadScrolledUpIndicator = true
                }
            }
        }
    }

    // MARK: - Bottom Dock: SEC-03 Manager Bar, Manual Attach Bar, `/` Quick Replies, Error & Composer

    private func bottomDockArea(thread: CrmInboxThreadDetail) -> some View {
        let canSend = thread.canSendComposerMessage()
        let needsManagerSec03 = thread.requiresManagerClaimOrAssign(canManageCrm: isManagerOrAdmin)

        return VStack(spacing: 0) {
            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)

            // 1. `/` Quick Replies Popup
            if shouldShowQuickRepliesPopup {
                quickRepliesOverlay
            }

            // 2. Manual Attach Phone quick bar when `!has_phone`
            if thread.canAttachPhone(canManageCrm: isManagerOrAdmin) {
                HStack(spacing: 8) {
                    Image(systemName: "phone.badge.plus")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.infoText)
                    Text("Khách hàng chưa gắn số điện thoại vào hồ sơ CRM")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button {
                        HapticsManager.selection()
                        viewModel.crmInboxThreadMutationError = nil
                        isAttachPhoneSheetPresented = true
                    } label: {
                        Text(CrmInboxLabels.attachPhoneManualCta)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(theme.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(SemanticColors.chipSelectedBg)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("crm_inbox_manual_attach_phone_button")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(SemanticColors.canvasCalm)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }

            // 3. CRITICAL `SEC-03` Manager 1-tap Claim / Assign Bar above disabled composer
            if needsManagerSec03 {
                VStack(alignment: .leading, spacing: 8) {
                    Text(CrmInboxLabels.sec03HelperText)
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Button {
                            HapticsManager.lightImpact()
                            Task {
                                await viewModel.assignCrmInboxConversation(
                                    conversationId: conversationId,
                                    action: .claim
                                )
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if viewModel.crmInboxThreadMutating {
                                    ProgressView().scaleEffect(0.8).tint(.white)
                                } else {
                                    Image(systemName: "hand.raised.fill")
                                        .font(.caption.weight(.semibold))
                                }
                                Text(CrmInboxLabels.sec03ClaimNowButton)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(theme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(viewModel.crmInboxThreadMutating)
                        .accessibilityIdentifier("crm_inbox_sec03_claim_button")

                        Button {
                            HapticsManager.selection()
                            assignStaffMode = .assign
                            if (viewModel.crmCatalogs?.crmAssignees ?? []).isEmpty {
                                Task { await viewModel.loadCrmCatalogs() }
                            }
                            isAssignStaffSheetPresented = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "person.badge.plus")
                                    .font(.caption.weight(.semibold))
                                Text(CrmInboxLabels.sec03AssignStaffButton)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(SemanticColors.chipIdleText)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(viewModel.crmInboxThreadMutating)
                        .accessibilityIdentifier("crm_inbox_sec03_assign_button")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }

            // 4. Mutation / `400 CRM_WINDOW_EXPIRED` error banner
            if let err = viewModel.crmInboxThreadMutationError, !err.isEmpty {
                HStack(spacing: 8) {
                    Text(err)
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.dangerText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if viewModel.crmInboxLastSendErrorCode == "CRM_WINDOW_EXPIRED" && thread.canSendZnsInvite {
                        Button {
                            HapticsManager.lightImpact()
                            isZnsInviteSheetPresented = true
                        } label: {
                            Text(CrmInboxLabels.sendZnsInviteCta)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(theme.primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(SemanticColors.dangerBg)
            }

            // 5. Composer Row
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    HapticsManager.selection()
                    isManualQuickReplyOpen.toggle()
                    if isManualQuickReplyOpen {
                        Task { await viewModel.loadCrmInboxQuickRepliesIfNeeded() }
                    }
                } label: {
                    Text("/")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(shouldShowQuickRepliesPopup ? SemanticColors.chipSelectedText : SemanticColors.chipIdleText)
                        .frame(width: 38, height: 38)
                        .background(shouldShowQuickRepliesPopup ? SemanticColors.chipSelectedBg : SemanticColors.chipIdleBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(!canSend)
                .accessibilityLabel("Mẫu trả lời nhanh")
                .accessibilityIdentifier("crm_inbox_quick_reply_button")

                TextField(
                    composerPlaceholder(thread: thread, canSend: canSend, needsManagerSec03: needsManagerSec03),
                    text: $draftText,
                    axis: .vertical
                )
                .lineLimit(1...5)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(SemanticColors.chipIdleBg)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .disabled(!canSend || viewModel.crmInboxSendingMessage)
                .onChange(of: draftText) { newValue in
                    if CrmInboxContract.extractTrailingSlashQuery(from: newValue) != nil {
                        Task { await viewModel.loadCrmInboxQuickRepliesIfNeeded() }
                    }
                }

                let trimmedSendable = CrmInboxContract.sanitizeMessageBody(draftText)
                Button {
                    submitMessage()
                } label: {
                    Group {
                        if viewModel.crmInboxSendingMessage {
                            ProgressView().scaleEffect(0.8).tint(.white)
                        } else {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 15, weight: .semibold))
                        }
                    }
                    .foregroundColor(.white)
                    .frame(width: 40, height: 38)
                    .background((canSend && !trimmedSendable.isEmpty) ? theme.primary : SemanticColors.textMuted.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(!canSend || trimmedSendable.isEmpty || viewModel.crmInboxSendingMessage)
                .accessibilityLabel("Gửi tin nhắn")
                .accessibilityIdentifier("crm_inbox_send_button")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white)
        }
    }

    private var quickRepliesOverlay: some View {
        let items = filteredQuickReplies
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Mẫu trả lời nhanh")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.textSecondary)
                Spacer()
                Button {
                    isManualQuickReplyOpen = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(SemanticColors.textMuted)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)

            if viewModel.crmInboxQuickRepliesLoading && items.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.8)
                    Text("Đang tải mẫu trả lời nhanh...")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            } else if items.isEmpty {
                Text("Không có mẫu trả lời phù hợp.")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textMuted)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(items) { snippet in
                            Button {
                                HapticsManager.selection()
                                draftText = CrmInboxContract.applyQuickReply(
                                    to: draftText,
                                    snippetBody: snippet.body
                                )
                                isManualQuickReplyOpen = false
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        CrmInboxPill(
                                            label: snippet.displaySlashCommand,
                                            textColor: SemanticColors.chipSelectedText,
                                            bgColor: SemanticColors.chipSelectedBg
                                        )
                                        Text(snippet.title)
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                            .lineLimit(1)
                                        if let projName = snippet.projectName, !projName.isEmpty {
                                            Spacer(minLength: 4)
                                            Text(projName)
                                                .font(.caption2)
                                                .foregroundColor(SemanticColors.infoText)
                                                .lineLimit(1)
                                        }
                                    }
                                    Text(snippet.body)
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textSecondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Rectangle()
                                .fill(SemanticColors.cardHairline)
                                .frame(height: 0.5)
                                .padding(.leading, 14)
                        }
                    }
                }
                .frame(maxHeight: 176)
            }
        }
        .background(Color.white)
        .overlay(alignment: .bottom) {
            Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
        }
    }

    private func composerPlaceholder(
        thread: CrmInboxThreadDetail,
        canSend: Bool,
        needsManagerSec03: Bool
    ) -> String {
        if needsManagerSec03 {
            return "Nhận tư vấn để bật khung soạn tin..."
        }
        if !thread.isSec03Satisfied {
            return "Hội thoại chưa thuộc quyền gửi tin..."
        }
        if !canSend {
            return "Cửa sổ chat đã đóng — gửi ZNS để mở lại..."
        }
        return "Nhập tin nhắn (gõ / để chèn mẫu nhanh)..."
    }

    private func submitMessage() {
        let textToSend = draftText
        Task {
            let ok = await viewModel.sendCrmInboxMessage(
                conversationId: conversationId,
                bodyText: textToSend
            )
            if ok {
                HapticsManager.lightImpact()
                draftText = ""
                isManualQuickReplyOpen = false
                isNearBottom = true
            } else {
                HapticsManager.error()
            }
        }
    }

    private func windowStatusColors(_ tone: CrmInboxWindowStatusTone) -> (text: Color, bg: Color) {
        switch tone {
        case .success:
            return (SemanticColors.successText, SemanticColors.successBg)
        case .info:
            return (SemanticColors.infoText, SemanticColors.infoBg)
        case .warning:
            return (SemanticColors.warningText, SemanticColors.warningBg)
        case .neutral:
            return (SemanticColors.textSecondary, SemanticColors.chipIdleBg)
        }
    }

    private func windowStatusIcon(_ kind: CrmInboxWindowStatusKind) -> String {
        switch kind {
        case .noConversation:
            return "bubble.left.and.exclamationmark.bubble.right"
        case .windowExpired:
            return "clock.badge.exclamationmark"
        case .humanActive:
            return "person.wave.2.fill"
        case .freeWindowOpen:
            return "checkmark.message.fill"
        case .apiWindowOpen:
            return "clock.fill"
        }
    }
}

// MARK: - 5 Visual Calm Message Bubble Styles & Phone Extraction Chip

public struct CrmInboxMessageBubbleView: View {
    public let message: CrmInboxMessageItem
    public let showAttachPhoneChip: Bool
    public let theme: MiniBiThemePalette
    public var onAttachExtractedPhone: ((String) -> Void)?

    public init(
        message: CrmInboxMessageItem,
        showAttachPhoneChip: Bool = false,
        theme: MiniBiThemePalette,
        onAttachExtractedPhone: ((String) -> Void)? = nil
    ) {
        self.message = message
        self.showAttachPhoneChip = showAttachPhoneChip
        self.theme = theme
        self.onAttachExtractedPhone = onAttachExtractedPhone
    }

    public var body: some View {
        switch message.senderKind {
        case .systemEvent:
            systemEventRow
        case .inboundCustomer:
            inboundCustomerRow
        case .outboundAgent:
            outboundRow(
                fill: SemanticColors.chipSelectedBg,
                border: SemanticColors.chipSelectedBorder,
                badgeLabel: nil,
                badgeTextColor: SemanticColors.chipSelectedText,
                badgeBgColor: Color.white.opacity(0.8),
                senderCaption: message.senderDisplayName
            )
        case .outboundBot:
            outboundRow(
                fill: SemanticColors.chipIdleBg,
                border: SemanticColors.borderSubtle,
                badgeLabel: CrmInboxLabels.botBadgeLabel,
                badgeTextColor: SemanticColors.chipIdleText,
                badgeBgColor: Color.white.opacity(0.85),
                senderCaption: nil
            )
        case .outboundZns:
            outboundRow(
                fill: SemanticColors.infoBg,
                border: SemanticColors.infoBorder,
                badgeLabel: CrmInboxLabels.znsBadgeLabel,
                badgeTextColor: SemanticColors.infoText,
                badgeBgColor: Color.white.opacity(0.85),
                senderCaption: message.senderDisplayName
            )
        }
    }

    private var systemEventRow: some View {
        HStack {
            Spacer(minLength: 20)
            Text(message.bodyText?.isEmpty == false ? message.bodyText! : "Sự kiện hệ thống")
                .font(.caption2)
                .foregroundColor(SemanticColors.textMuted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(SemanticColors.chipIdleBg))
            Spacer(minLength: 20)
        }
    }

    private var inboundCustomerRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 6) {
                    if let attachment = message.attachmentSummary {
                        attachmentView(attachment)
                    }
                    if let text = message.bodyText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                        Text(text)
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if message.attachmentSummary == nil {
                        Text("(Tin nhắn không có văn bản)")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                    }

                    if !message.createdAt.isEmpty {
                        Text(HrpDateFormatting.isoToDisplayDateTime(message.createdAt))
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(SemanticColors.textMuted)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(SemanticColors.cardHairline, lineWidth: 0.5)
                )

                // 1-tap extracted phone chip (`"Gắn SĐT <phone>"`)
                if showAttachPhoneChip,
                   let extracted = message.extractedPhoneNormalized?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !extracted.isEmpty,
                   !extracted.contains("*"),
                   let onAttachExtractedPhone {
                    Button {
                        HapticsManager.lightImpact()
                        onAttachExtractedPhone(extracted)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "phone.badge.plus")
                                .font(.caption2.weight(.semibold))
                            Text(CrmInboxLabels.attachExtractedPhoneChipLabel(extracted))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                        }
                        .foregroundColor(SemanticColors.chipSelectedText)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(SemanticColors.chipSelectedBg))
                        .overlay(Capsule().stroke(SemanticColors.chipSelectedBorder, lineWidth: 0.8))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("crm_inbox_attach_extracted_\(extracted)")
                }
            }
            Spacer(minLength: 42)
        }
    }

    private func outboundRow(
        fill: Color,
        border: Color,
        badgeLabel: String?,
        badgeTextColor: Color,
        badgeBgColor: Color,
        senderCaption: String?
    ) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            Spacer(minLength: 42)
            VStack(alignment: .trailing, spacing: 4) {
                VStack(alignment: .leading, spacing: 6) {
                    if badgeLabel != nil || (senderCaption?.isEmpty == false) {
                        HStack(spacing: 6) {
                            if let badgeLabel {
                                CrmInboxPill(
                                    label: badgeLabel,
                                    textColor: badgeTextColor,
                                    bgColor: badgeBgColor
                                )
                            }
                            if let senderCaption, !senderCaption.isEmpty {
                                Text(senderCaption)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    if let attachment = message.attachmentSummary {
                        attachmentView(attachment)
                    }

                    if let text = message.bodyText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                        Text(text)
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if message.attachmentSummary == nil {
                        Text("(Tin nhắn không có văn bản)")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                    }

                    HStack(spacing: 6) {
                        if !message.createdAt.isEmpty {
                            Text(HrpDateFormatting.isoToDisplayDateTime(message.createdAt))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        if let statusText = CrmInboxLabels.deliveryStatusLabel(message.deliveryStatus) {
                            Text("· \(statusText)")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(message.isFailedDelivery ? SemanticColors.dangerText : SemanticColors.textSecondary)
                        }
                    }

                    if let failureReason = message.resolvedDeliveryFailureReasonVi {
                        Text(failureReason)
                            .font(.caption2)
                            .foregroundColor(SemanticColors.dangerText)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(fill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(message.isFailedDelivery ? SemanticColors.dangerBorder : border, lineWidth: 0.6)
                )
            }
        }
    }

    @ViewBuilder
    private func attachmentView(_ summary: CrmInboxAttachmentSummary) -> some View {
        let upperType = message.contentType.uppercased()
        VStack(alignment: .leading, spacing: 6) {
            if (upperType == "IMAGE" || upperType == "STICKER"), let url = summary.httpsUrl {
                Link(destination: url) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: 210, maxHeight: 160)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        case .failure:
                            attachmentFallbackChip(summary)
                        case .empty:
                            HStack(spacing: 6) {
                                ProgressView().scaleEffect(0.75)
                                Text(summary.kindLabelVi)
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            .padding(8)
                        @unknown default:
                            attachmentFallbackChip(summary)
                        }
                    }
                }
            } else if let url = summary.httpsUrl {
                Link(destination: url) {
                    attachmentFallbackChip(summary)
                }
            } else {
                attachmentFallbackChip(summary)
            }
        }
    }

    private func attachmentFallbackChip(_ summary: CrmInboxAttachmentSummary) -> some View {
        let icon: String = {
            switch message.contentType.uppercased() {
            case "IMAGE": return "photo"
            case "STICKER": return "face.smiling"
            case "FILE": return "doc.fill"
            case "POSTBACK": return "hand.tap.fill"
            default: return "paperclip"
            }
        }()
        return HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.primary)
            VStack(alignment: .leading, spacing: 1) {
                Text(summary.kindLabelVi)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                if let detail = summary.fileNameOrTitle, !detail.isEmpty {
                    Text(detail)
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(SemanticColors.canvasCalm)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Sheet A: Manager Assign / Reassign Staff Sheet

private struct CrmInboxAssignStaffSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let conversationId: String
    let action: CrmInboxAssignAction
    @Environment(\.dismiss) private var dismiss

    @State private var selectedStaffId: String = ""
    @State private var localError: String? = nil

    var body: some View {
        let theme = viewModel.selectedTheme
        let assignees = viewModel.crmCatalogs?.crmAssignees ?? []

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if assignees.isEmpty {
                        VStack(spacing: 10) {
                            ProgressView().tint(theme.primary)
                            Text("Đang tải danh sách nhân sự CRM...")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        ForEach(assignees) { staff in
                            let isSelected = selectedStaffId == staff.appUserId
                            Button {
                                HapticsManager.selection()
                                selectedStaffId = staff.appUserId
                                localError = nil
                            } label: {
                                HStack(spacing: 10) {
                                    HrpInitialsAvatar(fullName: staff.displayName, tint: theme.primary, size: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(staff.displayName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        if !staff.roles.isEmpty {
                                            Text(staff.roles.map { CrmLabels.roleLabel($0) }.joined(separator: " · "))
                                                .font(.caption2)
                                                .foregroundColor(SemanticColors.textMuted)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(isSelected ? theme.primary : SemanticColors.textMuted)
                                }
                                .padding(12)
                                .hrpCardSurface(
                                    cornerRadius: HrpDesignTokens.radiusMD,
                                    fill: isSelected ? SemanticColors.chipSelectedBg : .white,
                                    borderColor: isSelected ? SemanticColors.chipSelectedBorder : SemanticColors.cardHairline,
                                    lineWidth: isSelected ? 1 : 0.5,
                                    showShadow: false
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let err = localError ?? viewModel.crmInboxThreadMutationError, !err.isEmpty {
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
                    guard !selectedStaffId.isEmpty else {
                        localError = "Vui lòng chọn một nhân sự phụ trách."
                        return
                    }
                    Task {
                        let ok = await viewModel.assignCrmInboxConversation(
                            conversationId: conversationId,
                            action: action,
                            targetAppUserId: selectedStaffId
                        )
                        if ok {
                            HapticsManager.success()
                            dismiss()
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    Text(viewModel.crmInboxThreadMutating ? "Đang phân công..." : "Xác nhận phân công")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmInboxThreadMutating || selectedStaffId.isEmpty)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle(action == .reassign ? CrmInboxLabels.reassignStaffMenuTitle : CrmInboxLabels.sec03AssignStaffButton)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .task {
            if (viewModel.crmCatalogs?.crmAssignees ?? []).isEmpty {
                await viewModel.loadCrmCatalogs()
            }
        }
    }
}

// MARK: - Sheet B: Manual Attach Phone Sheet (`POST /api/crm/inbox/conversations/{id}/attach-phone`)

private struct CrmInboxAttachPhoneSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let conversationId: String
    @Environment(\.dismiss) private var dismiss

    @State private var phoneInput: String = ""
    @State private var isSharedPhone: Bool = false
    @State private var localError: String? = nil

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Số điện thoại khách hàng *")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    TextField("09xxxxxxxx", text: $phoneInput)
                        .keyboardType(.phonePad)
                        .font(.subheadline.monospacedDigit())
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(SemanticColors.chipIdleBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }

                Toggle("Số điện thoại dùng chung người thân", isOn: $isSharedPhone)
                    .font(.subheadline)
                    .tint(theme.primary)

                if let err = localError ?? viewModel.crmInboxThreadMutationError, !err.isEmpty {
                    Text(err)
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.dangerText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }

                Spacer()
            }
            .padding(16)
            .dismissKeyboardOnTapOutside()
            .safeAreaInset(edge: .bottom) {
                Button {
                    KeyboardDismissal.dismiss()
                    localError = nil
                    guard let cleanPhone = CrmContract.normalizePhone(phoneInput) else {
                        localError = "Số điện thoại chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0)."
                        return
                    }
                    Task {
                        let result = await viewModel.attachPhoneToCrmInboxConversation(
                            conversationId: conversationId,
                            phone: cleanPhone,
                            isSharedPhone: isSharedPhone
                        )
                        if result != nil {
                            HapticsManager.success()
                            dismiss()
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    Text(viewModel.crmInboxThreadMutating ? "Đang gắn số..." : "Gắn số điện thoại")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(viewModel.crmInboxThreadMutating)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle(CrmInboxLabels.attachPhoneManualCta)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Sheet C: ZNS Invite Confirmation Sheet (`POST /api/crm/inbox/zns-invite`)

public struct CrmInboxZnsInviteSheet: View {
    @ObservedObject public var viewModel: MiniBiViewModel
    public let thread: CrmInboxThreadDetail
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhone: String = ""

    public init(viewModel: MiniBiViewModel, thread: CrmInboxThreadDetail) {
        self.viewModel = viewModel
        self.thread = thread
        self._selectedPhone = State(initialValue: thread.authorizedAttachedPhones.first ?? "")
    }

    public var body: some View {
        let theme = viewModel.selectedTheme
        let authorizedPhones = thread.authorizedAttachedPhones
        let activePhone = authorizedPhones.contains(selectedPhone)
            ? selectedPhone
            : (authorizedPhones.first ?? "")
        let cycleId = thread.resolvedCareCycleId ?? ""
        let contactId = thread.resolvedContactId ?? ""
        let channelAccountId = thread.conversation?.channelAccountId

        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Mời ứng viên mở lại hội thoại Zalo OA")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Text("Hệ thống sẽ gửi tin nhắn ZNS mời tư vấn tới số điện thoại đã gắn trên hồ sơ của ứng viên. Khi ứng viên phản hồi trên Zalo OA, phiên chat miễn phí sẽ được mở lại.")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Ứng viên")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                        Spacer()
                        Text(thread.resolvedDisplayTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                    }

                    if authorizedPhones.count > 1 {
                        Text("Chọn số điện thoại nhận ZNS")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                        HrpFlowLayout(spacing: 8, rowSpacing: 8) {
                            ForEach(authorizedPhones, id: \.self) { itemPhone in
                                HrpTonalChip(
                                    title: itemPhone,
                                    isSelected: activePhone == itemPhone,
                                    systemImage: "phone.fill"
                                ) {
                                    selectedPhone = itemPhone
                                }
                            }
                        }
                    } else {
                        HStack {
                            Text("Số điện thoại nhận ZNS")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textMuted)
                            Spacer()
                            Text(activePhone.isEmpty ? "—" : activePhone)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundColor(SemanticColors.textPrimary)
                        }
                    }
                }
                .padding(12)
                .background(SemanticColors.canvasCalm)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

                if let err = viewModel.crmInboxThreadMutationError, !err.isEmpty {
                    Text(err)
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.dangerText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }

                Spacer()
            }
            .padding(16)
            .safeAreaInset(edge: .bottom) {
                Button {
                    guard !activePhone.isEmpty else { return }
                    Task {
                        let ok = await viewModel.sendCrmInboxZnsInvite(
                            careCycleId: cycleId,
                            contactId: contactId,
                            channelAccountId: channelAccountId,
                            phone: activePhone
                        )
                        if ok {
                            HapticsManager.success()
                            dismiss()
                        } else {
                            HapticsManager.error()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.crmInboxThreadMutating {
                            ProgressView().scaleEffect(0.85).tint(.white)
                        }
                        Text(viewModel.crmInboxThreadMutating ? "Đang gửi lời mời ZNS..." : CrmInboxLabels.sendZnsInviteCta)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background((thread.canSendZnsInvite && !activePhone.isEmpty) ? theme.primary : SemanticColors.textMuted.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(!thread.canSendZnsInvite || activePhone.isEmpty || viewModel.crmInboxThreadMutating)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.cardHairline).frame(height: 0.5)
                }
            }
            .navigationTitle(CrmInboxLabels.sendZnsInviteCta)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .onAppear {
            if selectedPhone.isEmpty || !authorizedPhones.contains(selectedPhone) {
                selectedPhone = authorizedPhones.first ?? ""
            }
        }
    }
}

// MARK: - Embedded Chat Card in `Hồ sơ 360°` (`GET /api/crm/inbox/thread?care_cycle_id={id}&limit=15`)

public struct CrmLeadEmbeddedChatCard: View {
    @ObservedObject public var viewModel: MiniBiViewModel
    public let detail: CrmCareCycleDetail
    public let onOpenConversation: (String) -> Void
    public let onRequestZnsInvite: (CrmInboxThreadDetail) -> Void

    public init(
        viewModel: MiniBiViewModel,
        detail: CrmCareCycleDetail,
        onOpenConversation: @escaping (String) -> Void,
        onRequestZnsInvite: @escaping (CrmInboxThreadDetail) -> Void
    ) {
        self.viewModel = viewModel
        self.detail = detail
        self.onOpenConversation = onOpenConversation
        self.onRequestZnsInvite = onRequestZnsInvite
    }

    private var theme: MiniBiThemePalette {
        viewModel.selectedTheme
    }

    private var isManagerOrAdmin: Bool {
        viewModel.crmAccess.isManagerOrAdmin
    }

    private var resolvedThread: CrmInboxThreadDetail {
        if let loaded = viewModel.crmLeadEmbeddedThread,
           viewModel.crmLeadEmbeddedThreadCycleId?.caseInsensitiveCompare(detail.cycle.careCycleId) == .orderedSame {
            return loaded
        }
        return CrmInboxThreadDetail(
            conversation: nil,
            messages: [],
            contact: CrmInboxThreadContact(
                contactId: detail.contact.contactId,
                fullName: detail.contact.fullName,
                primaryPhone: detail.primaryPhone,
                phones: detail.phones,
                doNotContact: detail.contact.doNotContact,
                desiredProjectId: detail.contact.desiredProjectId,
                workerId: detail.contact.workerId,
                workerCode: detail.contact.workerCode
            ),
            linkedWorkerProfile: detail.linkedWorkerProfile,
            cycle: CrmInboxThreadCycle(
                careCycleId: detail.cycle.careCycleId,
                contactId: detail.cycle.contactId,
                queueState: detail.cycle.queueState,
                stage: detail.cycle.stage,
                assignedAppUserId: detail.cycle.assignedAppUserId,
                assignedDisplayName: detail.cycle.assignedDisplayName,
                targetProjectId: detail.cycle.targetProjectId,
                targetProjectName: detail.cycle.targetProjectName,
                version: detail.cycle.version,
                tags: detail.cycle.tags
            ),
            phoneMasked: detail.cycle.phoneMasked
        )
    }

    public var body: some View {
        let thread = resolvedThread
        let status = CrmInboxContract.resolveInboxWindowStatus(thread: thread)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Hội thoại Zalo OA / Fanpage")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)
                if let conv = thread.conversation {
                    CrmInboxPill(
                        label: conv.channelKind.shortLabelVi,
                        textColor: conv.channelKind == .zaloOa ? Color(hex: 0x0369A1) : Color(hex: 0x1D4ED8),
                        bgColor: conv.channelKind == .zaloOa ? Color(hex: 0xE0F2FE) : Color(hex: 0xDBEAFE)
                    )
                }
                Spacer()
                if viewModel.crmLeadEmbeddedThreadLoading {
                    ProgressView().scaleEffect(0.75)
                }
            }

            // Window status banner
            VStack(alignment: .leading, spacing: 2) {
                Text(status.title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(embeddedStatusColor(status.tone).text)
                if let secondary = status.secondaryText, !secondary.isEmpty {
                    Text(secondary)
                        .font(.caption2)
                        .foregroundColor(embeddedStatusColor(status.tone).text.opacity(0.88))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(embeddedStatusColor(status.tone).bg)
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

            if let err = viewModel.crmLeadEmbeddedThreadError, !err.isEmpty {
                HStack(spacing: 8) {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                    Spacer()
                    Button("Thử lại") {
                        Task { await viewModel.loadCrmLeadEmbeddedThread(careCycleId: detail.cycle.careCycleId) }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(theme.primary)
                }
            } else if !thread.messages.isEmpty {
                VStack(spacing: 8) {
                    ForEach(thread.messages.suffix(6)) { msg in
                        CrmInboxMessageBubbleView(
                            message: msg,
                            showAttachPhoneChip: false,
                            theme: theme
                        )
                    }
                }
                .padding(10)
                .background(SemanticColors.canvasCalm)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            } else if !viewModel.crmLeadEmbeddedThreadLoading {
                Text("Chưa có tin nhắn Zalo OA hoặc Fanpage gần đây.")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textMuted)
            }

            // Action CTAs (`"Mở khung chat"` or `"Gửi lời mời ZNS"`)
            HStack(spacing: 8) {
                if let convId = thread.conversation?.conversationId, !convId.isEmpty {
                    Button {
                        HapticsManager.lightImpact()
                        onOpenConversation(convId)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.caption.weight(.semibold))
                            Text(CrmInboxLabels.openChatThreadCta)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("crm_detail_open_chat_button")
                }

                if status.recommendZnsInvite && thread.canSendZnsInvite {
                    Button {
                        HapticsManager.lightImpact()
                        viewModel.crmInboxThreadMutationError = nil
                        onRequestZnsInvite(thread)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "paperplane.circle.fill")
                                .font(.caption.weight(.semibold))
                            Text(CrmInboxLabels.sendZnsInviteCta)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundColor(thread.conversation == nil ? .white : theme.primary)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(thread.conversation == nil ? theme.primary : SemanticColors.chipSelectedBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("crm_detail_send_zns_button")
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

    private func embeddedStatusColor(_ tone: CrmInboxWindowStatusTone) -> (text: Color, bg: Color) {
        switch tone {
        case .success: return (SemanticColors.successText, SemanticColors.successBg)
        case .info: return (SemanticColors.infoText, SemanticColors.infoBg)
        case .warning: return (SemanticColors.warningText, SemanticColors.warningBg)
        case .neutral: return (SemanticColors.textSecondary, SemanticColors.chipIdleBg)
        }
    }
}

// MARK: - Internal Calm Pill Helper

private struct CrmInboxPill: View {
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
