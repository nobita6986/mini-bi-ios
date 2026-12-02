import SwiftUI

// MARK: - Partner Finance Screen (Vendor Only — Sổ công nợ)
// Renders inside MainContainerView's shared HRP Partner shell:
// below the fixed HRPartner Top Bar and above the 5-tab Partner Footer.
// SECURITY:
// - Strictly gated by `viewModel.canAccessPartnerFinance` (Vendor only).
// - Zero `.task` network loads when unauthorized.
// - Lazy-loads ONLY the active sub-tab (`Công nợ hiện tại` | `Lịch sử giao dịch` | `Báo cáo tháng`).
// - Pure String formatting for all `*_minor` values via `PartnerFinanceContract.formatMinorVnd(_:)`.
// - Zero persistence, zero `print`/`NSLog`, zero client-side netting across ledgers.

public struct PartnerFinanceScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Namespace private var financeTabNamespace

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let theme = viewModel.selectedTheme

        Group {
            if viewModel.canAccessPartnerFinance {
                authorizedContent(theme: theme)
                    .task {
                        await viewModel.loadActivePartnerFinanceSubTabIfNeeded()
                    }
            } else {
                restrictedAccessView(theme: theme)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background)
        .navigationBarHidden(true)
        .dismissKeyboardOnTapOutside()
    }

    // MARK: - Restricted Access Fallback (Zero Network Calls)

    private func restrictedAccessView(theme: MiniBiThemePalette) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(SemanticColors.dangerBg)
                            .frame(width: 60, height: 60)
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundColor(SemanticColors.dangerText)
                    }

                    Text("Không có quyền truy cập")
                        .font(.headline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .multilineTextAlignment(.center)

                    Text("Tính năng Sổ công nợ chỉ khả dụng cho tài khoản đối tác Vendor đã được cấp quyền.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 26)
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    borderColor: SemanticColors.dangerBorder.opacity(0.75)
                )
            }
            .padding(16)
        }
        .accessibilityIdentifier("partner_finance_restricted_view")
    }

    // MARK: - Authorized Main Container

    private func authorizedContent(theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 0) {
            headerStrip(theme: theme)
            segmentedSubTabBar(theme: theme)
            activeFilterBar(theme: theme)

            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.65))
                .frame(height: 0.5)

            switch viewModel.selectedPartnerFinanceSubTab {
            case .overview:
                overviewScrollView(theme: theme)
            case .transactions:
                transactionsScrollView(theme: theme)
            case .monthly:
                monthlyScrollView(theme: theme)
            }
        }
        .accessibilityIdentifier("partner_finance_screen")
    }

    // MARK: - Header Strip

    private var activeVendorDisplayName: String? {
        let name = viewModel.partnerFinanceOverview?.vendor.displayName
            ?? viewModel.partnerFinanceMonthlyReport?.vendor.displayName
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var activeAuthorizationDate: String? {
        let raw = viewModel.partnerFinanceOverview?.authorizationDate
            ?? viewModel.partnerFinanceMonthlyReport?.authorizationDate
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var isActiveSubTabLoading: Bool {
        switch viewModel.selectedPartnerFinanceSubTab {
        case .overview:
            return viewModel.isLoadingPartnerFinanceOverview
        case .transactions:
            return viewModel.isLoadingPartnerFinanceTransactions
        case .monthly:
            return viewModel.isLoadingPartnerFinanceMonthly
        }
    }

    private func headerStrip(theme: MiniBiThemePalette) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "banknote.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(theme.primary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text("Sổ công nợ")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)

                if activeVendorDisplayName != nil || activeAuthorizationDate != nil {
                    HStack(spacing: 5) {
                        if let vendorName = activeVendorDisplayName {
                            Text(vendorName)
                                .font(.caption2.weight(.medium))
                                .foregroundColor(SemanticColors.textSecondary)
                                .lineLimit(1)
                        }
                        if activeVendorDisplayName != nil && activeAuthorizationDate != nil {
                            Text("·")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        if let authDate = activeAuthorizationDate {
                            Text("Chốt \(formatDisplayDate(authDate))")
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .foregroundColor(SemanticColors.textMuted)
                                .lineLimit(1)
                        }
                    }
                }
            }

            Spacer(minLength: 6)

            if isActiveSubTabLoading {
                ProgressView()
                    .scaleEffect(0.78)
                    .tint(theme.primary)
                    .frame(width: 32, height: 32)
            } else {
                Button {
                    KeyboardDismissal.dismiss()
                    HapticsManager.lightImpact()
                    Task { await viewModel.loadActivePartnerFinanceSubTabIfNeeded(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .foregroundColor(theme.primary)
                        .frame(width: 32, height: 32)
                        .background(SemanticColors.surfaceMuted.opacity(0.75))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 0.7)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityLabel("Làm mới sổ công nợ")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Color.white)
    }

    // MARK: - 3-Sub-Tab Segmented Control (Matches DashboardScreen Pill Style)

    private func segmentedSubTabBar(theme: MiniBiThemePalette) -> some View {
        let activeTab = viewModel.selectedPartnerFinanceSubTab

        return HStack(spacing: 4) {
            ForEach(PartnerFinanceSubTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    KeyboardDismissal.dismiss()
                    if !isSelected {
                        HapticsManager.selection()
                    }
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        viewModel.selectPartnerFinanceSubTab(tab)
                    }
                } label: {
                    Text(tab.titleVi)
                        .font(.caption.weight(isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.white)
                                    .shadow(color: Color.black.opacity(0.06), radius: 2, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "partner_finance_subtab_pill", in: financeTabNamespace)
                            } else {
                                Color.clear
                            }
                        }
                        .foregroundColor(isSelected ? theme.primary : SemanticColors.textSecondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("partner_finance_subtab_\(tab.rawValue)")
            }
        }
        .padding(3)
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(hex: 0xF1F5F9))
        )
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(Color.white)
    }

    // MARK: - Shared & Per-Sub-Tab Filter Bars

    @ViewBuilder
    private func activeFilterBar(theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 8) {
            if viewModel.selectedPartnerFinanceSubTab == .monthly {
                monthlyMonthStepperRow(theme: theme)
            }

            HStack(spacing: 8) {
                projectFilterMenu(theme: theme)
                contractTypeFilterMenu(theme: theme)
            }

            if viewModel.selectedPartnerFinanceSubTab == .transactions {
                transactionsExtraFilterRow(theme: theme)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .background(Color.white)
    }

    private var selectedProjectButtonLabel: String {
        guard let selectedId = viewModel.partnerFinanceProjectId, !selectedId.isEmpty else {
            return "Tất cả dự án"
        }
        if let matched = viewModel.partnerFinanceAvailableProjects.first(where: { $0.projectId == selectedId }) {
            return formattedProjectMenuLabel(matched)
        }
        return "Dự án đã chọn"
    }

    private func formattedProjectMenuLabel(_ project: PartnerFinanceAvailableProject) -> String {
        let name = project.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = name.isEmpty ? project.projectId : name
        return project.active ? resolvedName : "\(resolvedName) (Ngừng hoạt động)"
    }

    private func projectFilterMenu(theme: MiniBiThemePalette) -> some View {
        let isFiltered = viewModel.partnerFinanceProjectId != nil
        return Menu {
            Button {
                HapticsManager.selection()
                Task { await viewModel.setPartnerFinanceProjectFilter(nil) }
            } label: {
                if viewModel.partnerFinanceProjectId == nil {
                    Label("Tất cả dự án", systemImage: "checkmark")
                } else {
                    Text("Tất cả dự án")
                }
            }

            if !viewModel.partnerFinanceAvailableProjects.isEmpty {
                Divider()
                ForEach(viewModel.partnerFinanceAvailableProjects) { proj in
                    Button {
                        HapticsManager.selection()
                        Task { await viewModel.setPartnerFinanceProjectFilter(proj.projectId) }
                    } label: {
                        let label = formattedProjectMenuLabel(proj)
                        if viewModel.partnerFinanceProjectId == proj.projectId {
                            Label(label, systemImage: "checkmark")
                        } else {
                            Text(label)
                        }
                    }
                }
            }
        } label: {
            filterMenuPill(
                icon: "folder.fill",
                text: selectedProjectButtonLabel,
                isActive: isFiltered,
                theme: theme
            )
        }
        .accessibilityIdentifier("partner_finance_project_filter")
    }

    private func contractTypeFilterMenu(theme: MiniBiThemePalette) -> some View {
        let isFiltered = viewModel.partnerFinanceContractType != .all
        return Menu {
            ForEach(PartnerFinanceContractTypeFilter.allCases, id: \.self) { option in
                Button {
                    HapticsManager.selection()
                    Task { await viewModel.setPartnerFinanceContractTypeFilter(option) }
                } label: {
                    if viewModel.partnerFinanceContractType == option {
                        Label(option.titleVi, systemImage: "checkmark")
                    } else {
                        Text(option.titleVi)
                    }
                }
            }
        } label: {
            filterMenuPill(
                icon: "doc.text.fill",
                text: isFiltered ? viewModel.partnerFinanceContractType.titleVi : "Loại HĐ: Tất cả",
                isActive: isFiltered,
                theme: theme
            )
        }
        .accessibilityIdentifier("partner_finance_contract_type_filter")
    }

    private func transactionsExtraFilterRow(theme: MiniBiThemePalette) -> some View {
        let selectedMonth = viewModel.partnerFinanceTransactionMonth
        let isCategoryFiltered = viewModel.partnerFinanceTransactionCategory != .all

        return HStack(spacing: 8) {
            // Month toggle / stepper (`Toàn kỳ` or `YYYY-MM`)
            HStack(spacing: 4) {
                if let month = selectedMonth {
                    Button {
                        HapticsManager.selection()
                        let prev = PartnerFinanceContract.shiftYearMonth(month, byMonths: -1)
                        Task { await viewModel.setPartnerFinanceTransactionMonth(prev) }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(theme.primary)
                            .frame(width: 26, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tháng trước")

                    Button {
                        HapticsManager.selection()
                        Task { await viewModel.setPartnerFinanceTransactionMonth(nil) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(PartnerFinanceContract.formatYearMonthVi(month))
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundColor(theme.primary)
                                .lineLimit(1)
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(theme.primary.opacity(0.75))
                        }
                        .padding(.horizontal, 4)
                        .frame(height: 30)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Bỏ lọc tháng, xem toàn kỳ")

                    Button {
                        HapticsManager.selection()
                        let next = PartnerFinanceContract.shiftYearMonth(month, byMonths: 1)
                        Task { await viewModel.setPartnerFinanceTransactionMonth(next) }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(theme.primary)
                            .frame(width: 26, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tháng sau")
                } else {
                    Button {
                        HapticsManager.selection()
                        let current = PartnerFinanceContract.currentHcmYearMonth()
                        Task { await viewModel.setPartnerFinanceTransactionMonth(current) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Text("Tháng: Toàn kỳ")
                                .font(.caption.weight(.medium))
                                .foregroundColor(SemanticColors.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text("Chọn")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(theme.primary)
                        }
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(selectedMonth != nil ? theme.primaryLight : SemanticColors.surfaceMuted.opacity(0.75))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                    .stroke(
                        selectedMonth != nil ? theme.primary.opacity(0.45) : SemanticColors.borderSubtle,
                        lineWidth: 0.8
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            .accessibilityIdentifier("partner_finance_tx_month_filter")

            // Transaction category menu
            Menu {
                ForEach(PartnerFinanceTransactionCategoryFilter.allCases, id: \.self) { category in
                    Button {
                        HapticsManager.selection()
                        Task { await viewModel.setPartnerFinanceTransactionCategory(category) }
                    } label: {
                        if viewModel.partnerFinanceTransactionCategory == category {
                            Label(category.titleVi, systemImage: "checkmark")
                        } else {
                            Text(category.titleVi)
                        }
                    }
                }
            } label: {
                filterMenuPill(
                    icon: "line.3.horizontal.decrease.circle.fill",
                    text: isCategoryFiltered ? viewModel.partnerFinanceTransactionCategory.titleVi : "Nhóm GD: Tất cả",
                    isActive: isCategoryFiltered,
                    theme: theme
                )
            }
            .accessibilityIdentifier("partner_finance_tx_category_filter")
        }
    }

    private func monthlyMonthStepperRow(theme: MiniBiThemePalette) -> some View {
        let currentMonth = viewModel.partnerFinanceMonthlyMonth
        let hcmTodayMonth = PartnerFinanceContract.currentHcmYearMonth()

        return HStack(spacing: 8) {
            Button {
                HapticsManager.selection()
                let prev = PartnerFinanceContract.shiftYearMonth(currentMonth, byMonths: -1)
                Task { await viewModel.setPartnerFinanceMonthlyMonth(prev) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(SemanticColors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityLabel("Tháng trước")

            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(theme.primary)
                Text("Tháng \(PartnerFinanceContract.formatYearMonthVi(currentMonth))")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textPrimary)
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(theme.primaryLight.opacity(0.65))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                    .stroke(theme.primary.opacity(0.3), lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

            if currentMonth != hcmTodayMonth {
                Button {
                    HapticsManager.selection()
                    Task { await viewModel.setPartnerFinanceMonthlyMonth(hcmTodayMonth) }
                } label: {
                    Text("Tháng này")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(theme.primary)
                        .padding(.horizontal, 8)
                        .frame(height: 34)
                        .background(theme.primaryLight)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
            }

            Button {
                HapticsManager.selection()
                let next = PartnerFinanceContract.shiftYearMonth(currentMonth, byMonths: 1)
                Task { await viewModel.setPartnerFinanceMonthlyMonth(next) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(SemanticColors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityLabel("Tháng sau")
        }
        .accessibilityIdentifier("partner_finance_monthly_month_stepper")
    }

    private func filterMenuPill(
        icon: String,
        text: String,
        isActive: Bool,
        theme: MiniBiThemePalette
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isActive ? theme.primary : SemanticColors.textSecondary)

            Text(text)
                .font(.caption.weight(isActive ? .semibold : .medium))
                .foregroundColor(isActive ? theme.primary : SemanticColors.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 2)

            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(isActive ? theme.primary : SemanticColors.textMuted)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 34)
        .background(isActive ? theme.primaryLight : SemanticColors.surfaceMuted.opacity(0.75))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                .stroke(isActive ? theme.primary.opacity(0.45) : SemanticColors.borderSubtle, lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
        .contentShape(Rectangle())
    }

    // MARK: - Sub-Tab 1: Công nợ hiện tại (Overview)

    private func overviewScrollView(theme: MiniBiThemePalette) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                if viewModel.isLoadingPartnerFinanceOverview && viewModel.partnerFinanceOverview == nil {
                    overviewSkeletonPlaceholder(theme: theme)
                } else if let err = viewModel.partnerFinanceOverviewError, !viewModel.isLoadingPartnerFinanceOverview {
                    errorStateCard(
                        kind: viewModel.partnerFinanceOverviewErrorKind,
                        message: err,
                        theme: theme
                    ) {
                        Task { await viewModel.loadPartnerFinanceOverview(force: true) }
                    }
                } else if let overview = viewModel.partnerFinanceOverview {
                    if !overview.summary.hasAnyLedger {
                        emptyStateCard(
                            icon: "book.closed.fill",
                            title: "Chưa có sổ công nợ nào",
                            subtitle: "Khi phát sinh công nợ hoặc tạm ứng với HRP, số liệu sổ công nợ của bạn sẽ hiển thị tại đây.",
                            theme: theme,
                            accessibilityId: "partner_finance_overview_empty"
                        )
                    } else {
                        overviewKpiSection(summary: overview.summary, theme: theme)

                        if overview.subLedgers.isEmpty {
                            emptyStateCard(
                                icon: "tray.fill",
                                title: "Chưa có sổ công nợ nào",
                                subtitle: "Không có sổ công nợ khớp với bộ lọc dự án và loại hợp đồng hiện tại.",
                                theme: theme,
                                accessibilityId: "partner_finance_overview_filtered_empty"
                            )
                        } else {
                            overviewSubLedgersSection(subLedgers: overview.subLedgers, theme: theme)
                        }
                    }
                }
            }
            .padding(14)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.loadPartnerFinanceOverview(force: true)
            }
        }
    }

    private func overviewKpiSection(summary: PartnerFinanceSummary, theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 10) {
            // 1. HRP còn phải trả (strictly separate, NEVER netted)
            financeKpiCard(
                title: "HRP còn phải trả",
                value: PartnerFinanceContract.formatMinorVnd(summary.payableMinor),
                subtitle: "Tổng phải trả từ \(summary.subLedgerCount) sổ công nợ",
                icon: "arrow.down.left.circle.fill",
                accentColor: SemanticColors.successText,
                accentBg: SemanticColors.successBg,
                borderColor: SemanticColors.successBorder.opacity(0.8),
                accessibilityId: "partner_finance_kpi_payable"
            )

            // 2. Dư ứng theo sổ (strictly separate, NEVER netted)
            financeKpiCard(
                title: "Dư ứng theo sổ",
                value: PartnerFinanceContract.formatMinorVnd(summary.subLedgerAdvanceMinor),
                subtitle: "Số dư tạm ứng đang ghi nhận trên từng sổ dự án",
                icon: "arrow.up.right.circle.fill",
                accentColor: SemanticColors.warningText,
                accentBg: SemanticColors.warningBg,
                borderColor: SemanticColors.warningBorder.opacity(0.9),
                accessibilityId: "partner_finance_kpi_subledger_advance"
            )

            // 3. Dư ứng chung chưa phân bổ (strictly separate, NEVER netted)
            financeKpiCard(
                title: "Dư ứng chung chưa phân bổ",
                value: PartnerFinanceContract.formatMinorVnd(summary.sharedAdvanceBalanceMinor),
                subtitle: "\(summary.sharedAdvanceMovementCount) giao dịch",
                icon: "tray.full.fill",
                accentColor: SemanticColors.infoText,
                accentBg: SemanticColors.infoBg,
                borderColor: SemanticColors.infoBorder.opacity(0.8),
                accessibilityId: "partner_finance_kpi_shared_advance"
            )
        }
    }

    private func financeKpiCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        accentColor: Color,
        accentBg: Color,
        borderColor: Color,
        accessibilityId: String
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .fill(accentBg)
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(accentColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.textSecondary)

                Text(value)
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
                    .foregroundColor(accentColor)
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)
                    .fixedSize(horizontal: false, vertical: true)

                Text(subtitle)
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            borderColor: borderColor
        )
        .accessibilityIdentifier(accessibilityId)
    }

    private func overviewSubLedgersSection(
        subLedgers: [PartnerFinanceSubLedger],
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Danh sách sổ công nợ")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                Text("\(subLedgers.count) sổ")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(theme.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(theme.primaryLight)
                    .clipShape(Capsule())
            }

            ForEach(subLedgers) { ledger in
                subLedgerCard(ledger: ledger, theme: theme)
            }
        }
    }

    private func subLedgerCard(ledger: PartnerFinanceSubLedger, theme: MiniBiThemePalette) -> some View {
        let isLegacy = ledger.ledgerScope == .legacyUnallocated
        let title: String = {
            if isLegacy {
                return "Sổ chưa phân bổ (Legacy)"
            }
            let clean = ledger.projectDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return clean.isEmpty ? (ledger.projectId ?? "Dự án") : clean
        }()

        return VStack(alignment: .leading, spacing: 10) {
            // Header: title + direction badge
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    // Chips row: inactive + legacy + contract type
                    HStack(spacing: 6) {
                        if !isLegacy && !ledger.projectActive {
                            statusChip(
                                text: "Ngừng hoạt động",
                                foreground: SemanticColors.warningText,
                                background: SemanticColors.warningBg
                            )
                        }
                        if isLegacy {
                            statusChip(
                                text: "Legacy",
                                foreground: SemanticColors.warningText,
                                background: SemanticColors.warningBg
                            )
                        }
                        statusChip(
                            text: PartnerFinanceContract.contractTypeLabel(ledger.contractType),
                            foreground: SemanticColors.textSecondary,
                            background: SemanticColors.surfaceMuted
                        )
                    }
                }

                Spacer(minLength: 4)

                directionBadge(ledger.balanceDirection)
            }

            // Current Balance Row
            HStack(alignment: .firstTextBaseline) {
                Text("Số dư hiện tại")
                    .font(.caption.weight(.medium))
                    .foregroundColor(SemanticColors.textSecondary)
                Spacer(minLength: 8)
                Text(PartnerFinanceContract.formatMinorVnd(ledger.currentBalanceMinor))
                    .font(.headline.weight(.heavy))
                    .monospacedDigit()
                    .foregroundColor(directionAccentColor(ledger.balanceDirection))
                    .multilineTextAlignment(.trailing)
            }

            // Separate Payable / Advance breakdown tiles
            HStack(spacing: 8) {
                miniAmountTile(
                    label: "HRP còn phải trả",
                    value: PartnerFinanceContract.formatMinorVnd(ledger.payableMinor),
                    valueColor: isZeroMinor(ledger.payableMinor) ? SemanticColors.textMuted : SemanticColors.successText
                )
                miniAmountTile(
                    label: "Dư ứng",
                    value: PartnerFinanceContract.formatMinorVnd(ledger.advanceMinor),
                    valueColor: isZeroMinor(ledger.advanceMinor) ? SemanticColors.textMuted : SemanticColors.warningText
                )
            }

            // Footer Metadata
            HStack(spacing: 8) {
                Label("\(ledger.entryCount) bút toán", systemImage: "list.bullet.rectangle")
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textMuted)

                if ledger.hasOpeningEntry {
                    statusChip(
                        text: "Có đầu kỳ",
                        foreground: SemanticColors.infoText,
                        background: SemanticColors.infoBg
                    )
                }

                Spacer(minLength: 4)

                if let latest = ledger.latestEffectiveDate, !latest.isEmpty {
                    Text(formatDisplayDate(latest))
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textMuted)
                }
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    // MARK: - Sub-Tab 2: Lịch sử giao dịch (Transactions)

    private func transactionsScrollView(theme: MiniBiThemePalette) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if viewModel.isLoadingPartnerFinanceTransactions && viewModel.partnerFinanceTransactionsPage == nil {
                    transactionsSkeletonPlaceholder()
                } else if let err = viewModel.partnerFinanceTransactionsError, !viewModel.isLoadingPartnerFinanceTransactions {
                    errorStateCard(
                        kind: viewModel.partnerFinanceTransactionsErrorKind,
                        message: err,
                        theme: theme
                    ) {
                        Task { await viewModel.loadPartnerFinanceTransactions(force: true) }
                    }
                } else if let page = viewModel.partnerFinanceTransactionsPage {
                    if page.items.isEmpty {
                        emptyStateCard(
                            icon: "doc.text.magnifyingglass",
                            title: "Chưa có giao dịch phù hợp",
                            subtitle: "Thử thay đổi bộ lọc dự án, loại hợp đồng, tháng hoặc nhóm giao dịch.",
                            theme: theme,
                            accessibilityId: "partner_finance_transactions_empty"
                        )
                    } else {
                        ForEach(page.items) { item in
                            transactionCard(item: item, theme: theme)
                        }

                        transactionsPaginationFooter(pagination: page.pagination, theme: theme)
                    }
                }
            }
            .padding(14)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.loadPartnerFinanceTransactions(force: true)
            }
        }
    }

    private func transactionCard(item: PartnerFinanceTransactionItem, theme: MiniBiThemePalette) -> some View {
        let isReversalEntry = item.transactionCategory.uppercased() == "REVERSAL"
        let isReversedOrReversal = item.isReversed || isReversalEntry

        let scopeLabel: String = {
            switch item.ledgerScope {
            case .sharedAdvance:
                return "Quỹ ứng chung"
            case .legacyUnallocated:
                return "Sổ chưa phân bổ (Legacy)"
            case .projectAccountant:
                let clean = item.projectDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return clean.isEmpty ? (item.projectId ?? "Dự án") : clean
            }
        }()

        let sourceKindLabel = item.sourceKind.titleVi

        let categoryLabel = PartnerFinanceContract.transactionCategoryLabel(item.transactionCategory)
        let typeLabel = PartnerFinanceContract.transactionTypeLabel(item.transactionType)
        let categoryColors = transactionCategoryPalette(category: item.transactionCategory, isReversed: item.isReversed)

        return VStack(alignment: .leading, spacing: 10) {
            // Top Row: Document No & Effective Date + Category / Reversed badges
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.documentNo.isEmpty ? item.transactionId : item.documentNo)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(item.isReversed ? SemanticColors.textMuted : SemanticColors.textPrimary)
                        .strikethrough(item.isReversed, color: SemanticColors.dangerText)

                    Text(formatDisplayDate(item.effectiveDate))
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textMuted)
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    if item.isReversed {
                        statusChip(
                            text: "Đã đảo",
                            foreground: SemanticColors.dangerText,
                            background: SemanticColors.dangerBg
                        )
                    }
                    statusChip(
                        text: categoryLabel,
                        foreground: categoryColors.fg,
                        background: categoryColors.bg
                    )
                }
            }

            // Scope, Source Kind, Contract Type & Transaction Type
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(scopeLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(item.isReversed ? SemanticColors.textMuted : SemanticColors.textPrimary)
                        .lineLimit(2)

                    Spacer(minLength: 4)

                    statusChip(
                        text: sourceKindLabel,
                        foreground: item.sourceKind == .sharedAdvance ? SemanticColors.infoText : SemanticColors.textSecondary,
                        background: item.sourceKind == .sharedAdvance ? SemanticColors.infoBg : SemanticColors.surfaceMuted
                    )
                }

                HStack(spacing: 6) {
                    Text(typeLabel)
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)

                    if let ct = item.contractType, !ct.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("·")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                        Text(PartnerFinanceContract.contractTypeLabel(ct))
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                    }
                }
            }

            // Reversed Transaction Callout Banner
            if let reversedDoc = item.reversedDocumentNo?.trimmingCharacters(in: .whitespacesAndNewlines),
               !reversedDoc.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.caption)
                        .foregroundColor(item.isReversed ? SemanticColors.dangerText : SemanticColors.warningText)
                    Text("Chứng từ đảo: \(reversedDoc)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(item.isReversed ? SemanticColors.dangerText : SemanticColors.warningText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(item.isReversed ? SemanticColors.dangerBg : SemanticColors.warningBg)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            } else if item.isReversed {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                    Text("Giao dịch đã bị đảo bút toán")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.dangerText)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            }

            // Financial Figures (pure String formatting, zero numeric conversion)
            VStack(spacing: 6) {
                HStack {
                    Text("Số tiền giao dịch")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer(minLength: 8)
                    Text(PartnerFinanceContract.formatMinorVnd(item.amountMinor))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(item.isReversed ? SemanticColors.textMuted : SemanticColors.textPrimary)
                        .strikethrough(item.isReversed, color: SemanticColors.dangerText)
                }

                HStack {
                    Text("Biến động số dư")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer(minLength: 8)
                    Text(formatSignedDelta(item.balanceDeltaMinor))
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(deltaColor(item.balanceDeltaMinor, muted: item.isReversed))
                }

                HStack {
                    Text("Số dư sau giao dịch")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer(minLength: 8)
                    Text(PartnerFinanceContract.formatMinorVnd(item.balanceAfterMinor))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textPrimary)
                }
            }
            .padding(10)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
        }
        .padding(14)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            fill: item.isReversed ? SemanticColors.surfaceMuted.opacity(0.65) : .white,
            borderColor: isReversedOrReversal
                ? SemanticColors.dangerBorder.opacity(0.75)
                : SemanticColors.borderSubtle.opacity(0.85)
        )
    }

    private func transactionsPaginationFooter(
        pagination: PartnerFinancePagination,
        theme: MiniBiThemePalette
    ) -> some View {
        let safeTotalPages = max(1, pagination.totalPages)
        let isLoading = viewModel.isLoadingPartnerFinanceTransactions

        return VStack(spacing: 10) {
            Text("Trang \(pagination.page)/\(safeTotalPages) · \(pagination.totalCount) giao dịch")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundColor(SemanticColors.textSecondary)

            HStack(spacing: 10) {
                Button {
                    HapticsManager.selection()
                    Task {
                        await viewModel.loadPartnerFinanceTransactions(
                            page: max(1, pagination.page - 1),
                            force: true
                        )
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                        Text("Trang trước")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundColor(pagination.hasPrevious && !isLoading ? theme.primary : SemanticColors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(pagination.hasPrevious && !isLoading ? theme.primaryLight : SemanticColors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(!pagination.hasPrevious || isLoading)
                .accessibilityIdentifier("partner_finance_tx_prev_page")

                Button {
                    HapticsManager.selection()
                    Task {
                        await viewModel.loadPartnerFinanceTransactions(
                            page: pagination.page + 1,
                            force: true
                        )
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text("Trang sau")
                            .font(.caption.weight(.bold))
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundColor(pagination.hasNext && !isLoading ? .white : SemanticColors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(pagination.hasNext && !isLoading ? theme.primary : SemanticColors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(!pagination.hasNext || isLoading)
                .accessibilityIdentifier("partner_finance_tx_next_page")
            }
        }
        .padding(12)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    // MARK: - Sub-Tab 3: Báo cáo tháng (Monthly)

    private func monthlyScrollView(theme: MiniBiThemePalette) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                if viewModel.isLoadingPartnerFinanceMonthly && viewModel.partnerFinanceMonthlyReport == nil {
                    monthlySkeletonPlaceholder()
                } else if let err = viewModel.partnerFinanceMonthlyError, !viewModel.isLoadingPartnerFinanceMonthly {
                    errorStateCard(
                        kind: viewModel.partnerFinanceMonthlyErrorKind,
                        message: err,
                        theme: theme
                    ) {
                        Task { await viewModel.loadPartnerFinanceMonthlyReport(force: true) }
                    }
                } else if let report = viewModel.partnerFinanceMonthlyReport {
                    if report.rows.isEmpty && report.legacyRows.isEmpty {
                        emptyStateCard(
                            icon: "calendar.badge.exclamationmark",
                            title: "Chưa có số liệu báo cáo tháng này",
                            subtitle: "Không có số liệu công nợ cho tháng \(PartnerFinanceContract.formatYearMonthVi(report.filters.month)) theo bộ lọc đang chọn.",
                            theme: theme,
                            accessibilityId: "partner_finance_monthly_empty"
                        )
                    } else {
                        monthlyTotalsCard(report: report, theme: theme)

                        if !report.rows.isEmpty {
                            monthlyRowsSection(rows: report.rows, theme: theme)
                        }

                        if !report.legacyRows.isEmpty {
                            monthlyLegacySection(legacyRows: report.legacyRows, theme: theme)
                        }
                    }
                }
            }
            .padding(14)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.loadPartnerFinanceMonthlyReport(force: true)
            }
        }
    }

    private func monthlyTotalsCard(report: PartnerFinanceMonthlyReport, theme: MiniBiThemePalette) -> some View {
        let totals = report.totals
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tổng hợp tháng \(PartnerFinanceContract.formatYearMonthVi(report.filters.month))")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Text("Số liệu tổng hợp tách riêng phải trả và dư ứng")
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textMuted)
                }
                Spacer(minLength: 6)
                Text("\(totals.subLedgerCount) sổ")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(theme.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(theme.primaryLight)
                    .clipShape(Capsule())
            }

            // Highlighted Closing Payable & Closing Advance (strictly separate, zero netting)
            HStack(spacing: 8) {
                miniAmountTile(
                    label: "Cuối kỳ phải trả",
                    value: PartnerFinanceContract.formatMinorVnd(totals.closingPayableMinor),
                    valueColor: SemanticColors.successText,
                    fill: SemanticColors.successBg.opacity(0.65),
                    borderColor: SemanticColors.successBorder.opacity(0.8)
                )
                miniAmountTile(
                    label: "Cuối kỳ dư ứng",
                    value: PartnerFinanceContract.formatMinorVnd(totals.closingAdvanceMinor),
                    valueColor: SemanticColors.warningText,
                    fill: SemanticColors.warningBg.opacity(0.65),
                    borderColor: SemanticColors.warningBorder.opacity(0.8)
                )
            }

            // Opening / Before-Month group
            VStack(alignment: .leading, spacing: 6) {
                Text("Đầu kỳ & Trước tháng")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textSecondary)

                metricRow("Trước tháng (Phải trả)", totals.balanceBeforeMonthPayableMinor)
                metricRow("Trước tháng (Dư ứng)", totals.balanceBeforeMonthAdvanceMinor)
                if !isZeroMinor(totals.openingPayableInMonthMinor) {
                    metricRow("Đầu kỳ ghi trong tháng (Phải trả)", totals.openingPayableInMonthMinor)
                }
                if !isZeroMinor(totals.openingAdvanceInMonthMinor) {
                    metricRow("Đầu kỳ ghi trong tháng (Dư ứng)", totals.openingAdvanceInMonthMinor)
                }
                metricRow("Tổng đầu kỳ (Phải trả)", totals.openingPayableMinor)
                metricRow("Tổng đầu kỳ (Dư ứng)", totals.openingAdvanceMinor)
            }
            .padding(10)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)

            // In-Month Movements group
            VStack(alignment: .leading, spacing: 6) {
                Text("Phát sinh trong tháng")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textSecondary)

                metricRow("Phát sinh nợ trong tháng", totals.obligationsInMonthMinor, valueColor: SemanticColors.textPrimary)
                metricRow("Đã thanh toán", totals.paidInMonthMinor)
                metricRow("Đã tạm ứng", totals.advancedInMonthMinor)
                metricRow("Bù trừ tạm ứng", totals.advanceOffsetInMonthMinor)
                Divider()
                metricRow(
                    "Tổng đã trả & tạm ứng",
                    totals.paidAndAdvancedInMonthMinor,
                    valueColor: theme.primary,
                    isBold: true
                )
            }
            .padding(10)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
        .accessibilityIdentifier("partner_finance_monthly_totals")
    }

    private func monthlyRowsSection(
        rows: [PartnerFinanceMonthlyReportRow],
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Chi tiết theo sổ dự án")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                Text("\(rows.count) sổ")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(theme.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(theme.primaryLight)
                    .clipShape(Capsule())
            }

            ForEach(rows) { row in
                monthlyProjectRowCard(row: row, theme: theme)
            }
        }
    }

    private func monthlyProjectRowCard(
        row: PartnerFinanceMonthlyReportRow,
        theme: MiniBiThemePalette
    ) -> some View {
        let projectName = row.projectDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(projectName.isEmpty ? row.projectId : projectName)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        if !row.projectActive {
                            statusChip(
                                text: "Ngừng hoạt động",
                                foreground: SemanticColors.warningText,
                                background: SemanticColors.warningBg
                            )
                        }
                        statusChip(
                            text: PartnerFinanceContract.contractTypeLabel(row.contractType),
                            foreground: SemanticColors.textSecondary,
                            background: SemanticColors.surfaceMuted
                        )
                    }
                }

                Spacer(minLength: 4)

                directionBadge(row.closingDirection)
            }

            // Closing Balance & Current Balance highlights
            HStack(spacing: 8) {
                miniAmountTile(
                    label: "Số dư cuối tháng",
                    value: PartnerFinanceContract.formatMinorVnd(row.closingBalanceMinor),
                    valueColor: directionAccentColor(row.closingDirection)
                )
                miniAmountTile(
                    label: "Số dư hiện tại",
                    value: PartnerFinanceContract.formatMinorVnd(row.currentBalanceMinor),
                    valueColor: SemanticColors.textPrimary
                )
            }

            // Monthly breakdown
            VStack(spacing: 5) {
                metricRow("Số dư trước tháng", row.balanceBeforeMonthMinor)
                if !isZeroMinor(row.openingPayableMinor) {
                    metricRow("Đầu kỳ (Phải trả)", row.openingPayableMinor)
                }
                if !isZeroMinor(row.openingAdvanceMinor) {
                    metricRow("Đầu kỳ (Dư ứng)", row.openingAdvanceMinor)
                }
                metricRow("Phát sinh nợ trong tháng", row.obligationsInMonthMinor)
                metricRow("Thanh toán", row.paidInMonthMinor)
                metricRow("Tạm ứng", row.advancedInMonthMinor)
                metricRow("Bù trừ ứng", row.advanceOffsetInMonthMinor)
                metricRow("Tổng trả & tạm ứng", row.paidAndAdvancedInMonthMinor, isBold: true)
                metricRow("Biến động thuần", row.netChangeInMonthMinor, isSigned: true)
            }
            .padding(10)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)

            HStack {
                Label(
                    "\(row.inMonthEntryCount) bút toán trong tháng · \(row.totalEntryCount) tổng bút toán",
                    systemImage: "doc.plaintext"
                )
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundColor(SemanticColors.textMuted)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    private func monthlyLegacySection(
        legacyRows: [PartnerFinanceMonthlyLegacyRow],
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "archivebox.fill")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.warningText)
                Text("Sổ chưa phân bổ (Legacy)")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                Text("\(legacyRows.count) dòng")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.warningText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(SemanticColors.warningBg)
                    .clipShape(Capsule())
            }

            ForEach(legacyRows) { legacy in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        statusChip(
                            text: "Legacy chưa phân bổ",
                            foreground: SemanticColors.warningText,
                            background: SemanticColors.warningBg
                        )
                        Spacer()
                        directionBadge(legacy.closingDirection)
                    }

                    VStack(spacing: 5) {
                        metricRow("Số dư trước tháng", legacy.balanceBeforeMonthMinor)
                        metricRow("Phát sinh nợ trong tháng", legacy.obligationsInMonthMinor)
                        metricRow("Đã trả & tạm ứng trong tháng", legacy.paidAndAdvancedInMonthMinor)
                        Divider()
                        metricRow(
                            "Số dư cuối tháng",
                            legacy.closingBalanceMinor,
                            valueColor: directionAccentColor(legacy.closingDirection),
                            isBold: true
                        )
                    }
                    .padding(10)
                    .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)

                    Label("\(legacy.inMonthEntryCount) bút toán trong tháng", systemImage: "doc.plaintext")
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(14)
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    borderColor: SemanticColors.warningBorder.opacity(0.85)
                )
            }
        }
        .accessibilityIdentifier("partner_finance_legacy_section")
    }

    // MARK: - Error, Empty & Loading Skeleton States

    private func errorStateCard(
        kind: PartnerFinanceErrorKind?,
        message: String,
        theme: MiniBiThemePalette,
        onRetry: @escaping () -> Void
    ) -> some View {
        let meta = errorDisplayMeta(kind: kind)

        return VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(meta.bg)
                    .frame(width: 56, height: 56)
                Image(systemName: meta.icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(meta.fg)
            }

            Text(meta.title)
                .font(.headline.weight(.bold))
                .foregroundColor(SemanticColors.textPrimary)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.subheadline)
                .foregroundColor(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                HapticsManager.lightImpact()
                onRetry()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                    Text("Thử lại")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 22)
                .frame(minHeight: 40)
                .background(theme.primary)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityIdentifier("partner_finance_error_retry")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .hrpCardSurface(
            cornerRadius: HrpDesignTokens.radiusCard,
            borderColor: meta.border
        )
        .accessibilityIdentifier("partner_finance_error_card")
    }

    private func errorDisplayMeta(
        kind: PartnerFinanceErrorKind?
    ) -> (icon: String, title: String, fg: Color, bg: Color, border: Color) {
        switch kind {
        case .forbidden:
            return (
                "lock.shield.fill",
                "Không có quyền truy cập",
                SemanticColors.dangerText,
                SemanticColors.dangerBg,
                SemanticColors.dangerBorder.opacity(0.8)
            )
        case .notFound:
            return (
                "server.rack",
                "Máy chủ chưa hỗ trợ Sổ công nợ",
                SemanticColors.infoText,
                SemanticColors.infoBg,
                SemanticColors.infoBorder.opacity(0.8)
            )
        case .unavailable, .network:
            return (
                "wifi.exclamationmark",
                "Tạm thời không thể kết nối",
                SemanticColors.warningText,
                SemanticColors.warningBg,
                SemanticColors.warningBorder.opacity(0.9)
            )
        case .unauthorized, .invalid, .none:
            return (
                "exclamationmark.triangle.fill",
                "Không thể tải dữ liệu",
                SemanticColors.dangerText,
                SemanticColors.dangerBg,
                SemanticColors.dangerBorder.opacity(0.8)
            )
        }
    }

    private func emptyStateCard(
        icon: String,
        title: String,
        subtitle: String,
        theme: MiniBiThemePalette,
        accessibilityId: String
    ) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(theme.primaryLight)
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(theme.primary)
            }

            Text(title)
                .font(.headline.weight(.bold))
                .foregroundColor(SemanticColors.textPrimary)
                .multilineTextAlignment(.center)

            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 26)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
        .accessibilityIdentifier(accessibilityId)
    }

    private func overviewSkeletonPlaceholder(theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 12) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 6) {
                    Text("HRP còn phải trả")
                        .font(.caption.weight(.semibold))
                    Text("125.000.000 ₫")
                        .font(.title3.weight(.heavy))
                    Text("Tổng công nợ từ 4 sổ dự án")
                        .font(.caption2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
            }

            ForEach(0..<2, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 8) {
                    Text("Dự án mẫu công nợ Vendor")
                        .font(.subheadline.weight(.bold))
                    Text("48.500.000 ₫")
                        .font(.headline.weight(.heavy))
                    Text("12 bút toán · Cập nhật 30/11/2026")
                        .font(.caption2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
            }
        }
        .redacted(reason: .placeholder)
    }

    private func transactionsSkeletonPlaceholder() -> some View {
        VStack(spacing: 10) {
            ForEach(0..<4, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("PC-2026-0001")
                            .font(.subheadline.weight(.bold))
                        Spacer()
                        Text("Thanh toán")
                            .font(.caption.weight(.semibold))
                    }
                    Text("Dự án sản xuất mẫu · Sổ công nợ")
                        .font(.caption)
                    Text("15.000.000 ₫")
                        .font(.subheadline.weight(.bold))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
            }
        }
        .redacted(reason: .placeholder)
    }

    private func monthlySkeletonPlaceholder() -> some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tổng hợp tháng 11/2026")
                    .font(.subheadline.weight(.bold))
                Text("85.000.000 ₫")
                    .font(.title3.weight(.heavy))
                Text("Phát sinh nợ · Đã thanh toán · Cuối kỳ")
                    .font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)

            ForEach(0..<2, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 8) {
                    Text("Dự án báo cáo tháng mẫu")
                        .font(.subheadline.weight(.bold))
                    Text("32.000.000 ₫")
                        .font(.headline.weight(.bold))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
            }
        }
        .redacted(reason: .placeholder)
    }

    // MARK: - Reusable Micro Components

    private func statusChip(text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundColor(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background)
            .clipShape(Capsule())
    }

    private func directionBadge(_ direction: PartnerFinanceBalanceDirection) -> some View {
        let palette: (Color, Color) = {
            switch direction {
            case .payable:
                return (SemanticColors.successText, SemanticColors.successBg)
            case .advance:
                return (SemanticColors.warningText, SemanticColors.warningBg)
            case .balanced:
                return (SemanticColors.textSecondary, SemanticColors.surfaceMuted)
            }
        }()
        return statusChip(text: direction.titleVi, foreground: palette.0, background: palette.1)
    }

    private func directionAccentColor(_ direction: PartnerFinanceBalanceDirection) -> Color {
        switch direction {
        case .payable:
            return SemanticColors.successText
        case .advance:
            return SemanticColors.warningText
        case .balanced:
            return SemanticColors.textSecondary
        }
    }

    private func miniAmountTile(
        label: String,
        value: String,
        valueColor: Color,
        fill: Color = SemanticColors.surfaceMuted,
        borderColor: Color = SemanticColors.borderSubtle.opacity(0.7)
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundColor(SemanticColors.textMuted)
                .lineLimit(1)
            Text(value)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundColor(valueColor)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .hrpMutedTile(
            cornerRadius: HrpDesignTokens.radiusMD,
            fill: fill,
            borderColor: borderColor
        )
    }

    private func metricRow(
        _ label: String,
        _ rawMinor: String,
        valueColor: Color? = nil,
        isBold: Bool = false,
        isSigned: Bool = false
    ) -> some View {
        let displayText = isSigned
            ? formatSignedDelta(rawMinor)
            : PartnerFinanceContract.formatMinorVnd(rawMinor)
        let resolvedColor: Color = {
            if let valueColor { return valueColor }
            if isZeroMinor(rawMinor) { return SemanticColors.textMuted }
            return SemanticColors.textPrimary
        }()

        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.caption.weight(isBold ? .semibold : .regular))
                .foregroundColor(SemanticColors.textSecondary)
            Spacer(minLength: 6)
            Text(displayText)
                .font(.caption.weight(isBold ? .bold : .semibold))
                .monospacedDigit()
                .foregroundColor(resolvedColor)
                .multilineTextAlignment(.trailing)
        }
    }

    private func transactionCategoryPalette(
        category: String,
        isReversed: Bool
    ) -> (fg: Color, bg: Color) {
        if isReversed {
            return (SemanticColors.textMuted, SemanticColors.surfaceMuted)
        }
        switch category.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "REVERSAL":
            return (SemanticColors.dangerText, SemanticColors.dangerBg)
        case "PAYMENT":
            return (SemanticColors.successText, SemanticColors.successBg)
        case "ADVANCE", "OFFSET", "REFUND":
            return (SemanticColors.warningText, SemanticColors.warningBg)
        case "OBLIGATION", "OPENING":
            return (SemanticColors.infoText, SemanticColors.infoBg)
        default:
            return (SemanticColors.textSecondary, SemanticColors.surfaceMuted)
        }
    }

    // MARK: - Pure String Helpers (Zero Numeric Parsing)

    private func isZeroMinor(_ raw: String) -> Bool {
        raw.trimmingCharacters(in: .whitespacesAndNewlines) == "0"
    }

    private func formatSignedDelta(_ raw: String) -> String {
        let formatted = PartnerFinanceContract.formatMinorVnd(raw)
        guard formatted != "—" else { return formatted }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "0" || trimmed.hasPrefix("-") {
            return formatted
        }
        return "+\(formatted)"
    }

    private func deltaColor(_ raw: String, muted: Bool) -> Color {
        if muted { return SemanticColors.textMuted }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "0" { return SemanticColors.textMuted }
        if trimmed.hasPrefix("-") { return SemanticColors.warningText }
        return SemanticColors.successText
    }

    private func formatDisplayDate(_ isoDate: String) -> String {
        let trimmed = isoDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let datePart = trimmed.split(separator: "T").first.map(String.init) ?? trimmed
        let parts = datePart.split(separator: "-")
        if parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 {
            return "\(parts[2])/\(parts[1])/\(parts[0])"
        }
        return trimmed
    }
}
