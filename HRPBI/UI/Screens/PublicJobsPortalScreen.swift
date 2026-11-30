import SwiftUI

// MARK: - Public Jobs Portal Screen (Pre-Login Standalone & Partner Embedded Mode)
// Connects exclusively to PublicJobsPortalService (https://vieclammienbac.com.vn),
// never touching internal BI cookies or `/api/recruitment-posts*`.

public struct PublicJobsPortalScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    public let isEmbeddedInPartnerShell: Bool

    @State private var searchDraft: String = ""
    @State private var activeEmbeddedInfoSheet: EmbeddedCompanyInfoSheet? = nil
    @State private var showPortalUrlConfigSheet: Bool = false

    private enum EmbeddedCompanyInfoSheet: String, Identifiable {
        case about
        case contact

        var id: String { rawValue }
    }

    private struct FilterMenuOption: Identifiable {
        let id: String
        let title: String
    }

    public init(viewModel: MiniBiViewModel, isEmbeddedInPartnerShell: Bool = false) {
        self.viewModel = viewModel
        self.isEmbeddedInPartnerShell = isEmbeddedInPartnerShell
    }

    public var body: some View {
        let theme = viewModel.selectedTheme

        Group {
            if isEmbeddedInPartnerShell {
                embeddedPartnerContent(theme: theme)
            } else {
                standalonePreLoginScaffold(theme: theme)
            }
        }
        .background(theme.background)
        .dismissKeyboardOnTapOutside()
        .onAppear {
            searchDraft = viewModel.publicJobsQuery.q ?? ""
        }
        .onChange(of: viewModel.publicJobsQuery.q) { newValue in
            let normalized = newValue ?? ""
            if searchDraft != normalized {
                searchDraft = normalized
            }
        }
        .task {
            if viewModel.publicJobs.isEmpty
                && !viewModel.isLoadingPublicJobs
                && viewModel.publicJobsError == nil {
                await viewModel.loadPublicJobs(reset: true)
            }
        }
        // Job detail modal sheet (contains nested quick-apply sheet when opened from detail)
        .sheet(
            isPresented: Binding(
                get: { viewModel.selectedPublicJobSlug != nil },
                set: { isPresented in
                    if !isPresented {
                        viewModel.closePublicJobDetail()
                    }
                }
            )
        ) {
            PublicJobDetailSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        // Feed-level Quick Apply modal sheet (only when detail sheet is not already presenting one)
        .sheet(
            isPresented: Binding(
                get: {
                    viewModel.selectedPublicJobSlug == nil && viewModel.quickApplyTargetJob != nil
                },
                set: { isPresented in
                    if !isPresented {
                        viewModel.closeQuickApply()
                    }
                }
            )
        ) {
            QuickApplyModalSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        // Embedded partner info modal (About / Contact)
        .sheet(item: $activeEmbeddedInfoSheet) { sheet in
            NavigationStack {
                Group {
                    switch sheet {
                    case .about:
                        PublicPortalAboutView(
                            theme: theme,
                            onOpenJobs: { activeEmbeddedInfoSheet = nil },
                            onOpenContact: { activeEmbeddedInfoSheet = .contact }
                        )
                    case .contact:
                        PublicPortalContactView(theme: theme)
                    }
                }
                .navigationTitle(sheet == .about ? "Giới thiệu HRP" : "Liên hệ HRP")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") {
                            activeEmbeddedInfoSheet = nil
                        }
                    }
                }
            }
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        // Optional UAT Portal URL configuration sheet
        .sheet(isPresented: $showPortalUrlConfigSheet) {
            PublicPortalBaseUrlSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium])
        }
    }

    // MARK: - Standalone Pre-Login Mode

    private func standalonePreLoginScaffold(theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 0) {
            standaloneTopBar(theme: theme)

            Group {
                switch viewModel.publicJobsPortalTab {
                case .jobs:
                    jobsFeedSection(theme: theme)
                case .about:
                    PublicPortalAboutView(
                        theme: theme,
                        onOpenJobs: {
                            HapticsManager.selection()
                            viewModel.selectPublicJobsPortalTab(.jobs)
                        },
                        onOpenContact: {
                            HapticsManager.selection()
                            viewModel.selectPublicJobsPortalTab(.contact)
                        }
                    )
                case .contact:
                    PublicPortalContactView(theme: theme)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.85))
                .frame(height: 0.5)

            standaloneBottomBar(theme: theme)
        }
    }

    private func standaloneTopBar(theme: MiniBiThemePalette) -> some View {
        let currentUrl = viewModel.publicJobsService.currentBaseUrl()
        let isCustomUrl = currentUrl.caseInsensitiveCompare(PublicJobsPortalContract.defaultBaseUrl) != .orderedSame

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white)
                            .frame(width: 40, height: 40)
                            .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 1)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(theme.topBarBorder.opacity(0.9), lineWidth: 0.8)
                            )
                        Image("hrpartner_logo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .contextMenu {
                        Button {
                            showPortalUrlConfigSheet = true
                        } label: {
                            Label("Cấu hình URL cổng công khai (UAT)", systemImage: "server.rack")
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text("Sàn Việc Làm Miền Bắc")
                                .font(.system(size: 16, weight: .heavy))
                                .foregroundColor(SemanticColors.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)

                            if isCustomUrl {
                                Button {
                                    HapticsManager.selection()
                                    showPortalUrlConfigSheet = true
                                } label: {
                                    Text("UAT")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(SemanticColors.warningBg)
                                        .foregroundColor(SemanticColors.warningText)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text("HRP Việt Nam")
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                Button {
                    KeyboardDismissal.dismiss()
                    HapticsManager.selection()
                    viewModel.openLoginFromPublicPortal()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Đăng nhập")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(theme.primary)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("prelogin_login_button")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Rectangle().fill(theme.topBar.opacity(0.72))
                }
                .ignoresSafeArea(edges: .top)
            )

            Rectangle()
                .fill(theme.topBarBorder.opacity(0.85))
                .frame(height: 0.5)
        }
    }

    private func standaloneBottomBar(theme: MiniBiThemePalette) -> some View {
        HStack(spacing: 0) {
            ForEach(PublicJobsPortalSectionTab.allCases) { tab in
                let isSelected = viewModel.publicJobsPortalTab == tab
                Button {
                    KeyboardDismissal.dismiss()
                    if !isSelected {
                        HapticsManager.selection()
                    }
                    viewModel.selectPublicJobsPortalTab(tab)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.tabIconName(isSelected: isSelected))
                            .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                            .scaleEffect(isSelected ? 1.04 : 1.0)
                            .animation(.spring(response: 0.26, dampingFraction: 0.78), value: isSelected)
                        Text(tab.titleVi)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 49)
                    .padding(.vertical, 4)
                    .foregroundColor(isSelected ? theme.primary : SemanticColors.textMuted)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("public_portal_tab_\(tab.rawValue)")
            }
        }
        .padding(.horizontal, 6)
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(Color.white.opacity(0.78))
            }
            .ignoresSafeArea(edges: .bottom)
        )
    }

    // MARK: - Embedded Partner Shell Mode

    private func embeddedPartnerContent(theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 0) {
            // Compact 1-line strip matching RecruitmentPostsScreen header aesthetics
            HStack(spacing: 8) {
                Image(systemName: "megaphone.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(theme.primary)

                Text("Tin tuyển dụng công khai")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)

                if let countBadge = resolvedJobsCountBadgeText {
                    Text(countBadge)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(viewModel.publicJobsQuery.hasActiveFilters ? theme.primaryLight : SemanticColors.infoBg)
                        .foregroundColor(viewModel.publicJobsQuery.hasActiveFilters ? theme.primary : SemanticColors.infoText)
                        .clipShape(Capsule())
                        .accessibilityIdentifier("public_jobs_count_badge")
                }

                Spacer(minLength: 4)

                if viewModel.isLoadingMorePublicJobs {
                    ProgressView()
                        .scaleEffect(0.75)
                        .tint(theme.primary)
                }

                Menu {
                    Button {
                        HapticsManager.selection()
                        activeEmbeddedInfoSheet = .about
                    } label: {
                        Label("Giới thiệu HRP Việt Nam", systemImage: "info.circle")
                    }

                    Button {
                        HapticsManager.selection()
                        activeEmbeddedInfoSheet = .contact
                    } label: {
                        Label("Liên hệ HRP Việt Nam", systemImage: "phone.bubble.left")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "info.circle")
                            .font(.caption.weight(.semibold))
                        Text("HRP")
                            .font(.caption2.weight(.bold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(SemanticColors.surfaceMuted)
                    .foregroundColor(SemanticColors.textSecondary)
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .background(Color.white)

            jobsFeedSection(theme: theme)
        }
    }

    // MARK: - 2D Jobs Feed & Filter Workspace

    private var resolvedJobsCountBadgeText: String? {
        let totalPublished = viewModel.publicJobsFacets?.totalPublishedCount
        let matchingTotal = viewModel.publicJobsPagination?.totalCount
        if viewModel.publicJobsQuery.hasActiveFilters {
            guard let matching = matchingTotal ?? (viewModel.publicJobs.isEmpty && viewModel.isLoadingPublicJobs ? nil : viewModel.publicJobs.count) else {
                return nil
            }
            if let total = totalPublished, total > 0 {
                return "\(matching)/\(max(matching, total))"
            }
            return "\(matching)"
        }
        guard let total = totalPublished ?? matchingTotal ?? (viewModel.publicJobs.isEmpty ? nil : viewModel.publicJobs.count) else {
            return nil
        }
        return "\(total)"
    }

    private func jobsFeedSection(theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 0) {
            jobsFilterWorkspace(theme: theme)

            if viewModel.isLoadingPublicJobs && viewModel.publicJobs.isEmpty {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(0..<3, id: \.self) { idx in
                            publicJobSkeletonCard(index: idx + 1)
                        }
                    }
                    .padding(14)
                    .redacted(reason: .placeholder)
                }
            } else {
                ScrollView {
                    if let error = viewModel.publicJobsError, viewModel.publicJobs.isEmpty {
                        PublicPortalStateView(
                            iconName: "wifi.exclamationmark",
                            title: "Không thể tải việc làm",
                            message: error,
                            actionTitle: "Thử lại",
                            theme: theme,
                            accessibilityId: "public_jobs_retry_button"
                        ) {
                            Task { await viewModel.loadPublicJobs(reset: true) }
                        }
                        .frame(minHeight: 360)
                    } else if viewModel.publicJobs.isEmpty {
                        VStack(spacing: 8) {
                            standaloneCountStrip(theme: theme)
                            if viewModel.publicJobsQuery.hasActiveFilters {
                                PublicPortalStateView(
                                    iconName: "line.3.horizontal.decrease.circle",
                                    title: "Không có tin tuyển dụng phù hợp",
                                    message: "Không tìm thấy vị trí nào khớp với từ khóa hoặc bộ lọc đang chọn.",
                                    actionTitle: "Xóa bộ lọc",
                                    theme: theme,
                                    accessibilityId: "public_jobs_clear_empty_button"
                                ) {
                                    Task { await viewModel.clearPublicJobsFilters() }
                                }
                                .frame(minHeight: 320)
                            } else {
                                PublicPortalStateView(
                                    iconName: "briefcase",
                                    title: "Chưa có tin tuyển dụng công khai",
                                    message: "Hiện chưa có vị trí nào đang mở tuyển. Vui lòng kéo xuống để tải lại.",
                                    actionTitle: "Thử lại",
                                    theme: theme,
                                    accessibilityId: "public_jobs_retry_empty_button"
                                ) {
                                    Task { await viewModel.loadPublicJobs(reset: true) }
                                }
                                .frame(minHeight: 320)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                    } else {
                        LazyVStack(spacing: 12) {
                            if let inlineError = viewModel.publicJobsError, !inlineError.isEmpty {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.dangerText)
                                    Text(inlineError)
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.dangerText)
                                    Spacer()
                                    Button("Thử lại") {
                                        HapticsManager.lightImpact()
                                        Task {
                                            if viewModel.publicJobsPagination?.hasMore == true {
                                                await viewModel.loadMorePublicJobs()
                                            } else {
                                                await viewModel.loadPublicJobs(reset: true)
                                            }
                                        }
                                    }
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.primary)
                                }
                                .padding(12)
                                .background(SemanticColors.dangerBg)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }

                            standaloneCountStrip(theme: theme)

                            ForEach(Array(viewModel.publicJobs.enumerated()), id: \.element.id) { idx, job in
                                PublicJobCardView(
                                    index: idx + 1,
                                    job: job,
                                    theme: theme,
                                    onOpenDetail: {
                                        KeyboardDismissal.dismiss()
                                        HapticsManager.selection()
                                        Task { await viewModel.openPublicJobDetail(slug: job.publicSlug) }
                                    },
                                    onQuickApply: {
                                        KeyboardDismissal.dismiss()
                                        HapticsManager.lightImpact()
                                        viewModel.openQuickApply(for: job)
                                    }
                                )
                            }

                            if viewModel.publicJobsPagination?.hasMore == true {
                                let totalMatching = viewModel.publicJobsPagination?.totalCount
                                HrpLoadMoreButton(
                                    loadedCount: viewModel.publicJobs.count,
                                    totalCount: (totalMatching != nil && totalMatching! > viewModel.publicJobs.count) ? totalMatching : nil,
                                    isLoading: viewModel.isLoadingMorePublicJobs,
                                    theme: theme
                                ) {
                                    Task { await viewModel.loadMorePublicJobs() }
                                }
                                .disabled(viewModel.isLoadingPublicJobs || viewModel.isLoadingMorePublicJobs)
                                .accessibilityIdentifier("public_jobs_load_more_button")
                            }
                        }
                        .padding(14)
                    }
                }
                .refreshable {
                    await viewModel.performRefreshable {
                        await viewModel.loadPublicJobs(reset: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func standaloneCountStrip(theme: MiniBiThemePalette) -> some View {
        if !isEmbeddedInPartnerShell, let badgeText = resolvedJobsCountBadgeText {
            HStack(spacing: 6) {
                Text("Tin tuyển dụng đang mở:")
                    .font(.caption.weight(.medium))
                    .foregroundColor(SemanticColors.textSecondary)
                Text(badgeText)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(viewModel.publicJobsQuery.hasActiveFilters ? theme.primaryLight : SemanticColors.infoBg)
                    .foregroundColor(viewModel.publicJobsQuery.hasActiveFilters ? theme.primary : SemanticColors.infoText)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("public_jobs_count_badge")
                Spacer()
                if viewModel.isLoadingPublicJobs {
                    ProgressView()
                        .scaleEffect(0.75)
                        .tint(theme.primary)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func jobsFilterWorkspace(theme: MiniBiThemePalette) -> some View {
        let facets = viewModel.publicJobsFacets
        let provinces = facets?.provinces ?? []
        let allParks = facets?.industrialParks ?? []
        let filteredParks: [PublicJobIndustrialParkFacet] = {
            guard let selectedProvince = viewModel.publicJobsQuery.provinceCode, !selectedProvince.isEmpty else {
                return allParks
            }
            return allParks.filter {
                $0.provinceCode.caseInsensitiveCompare(selectedProvince) == .orderedSame
            }
        }()
        let laborTypes = facets?.laborTypes ?? []
        let shiftKeys = ["DAY_ONLY", "TWO_SHIFTS", "THREE_SHIFTS", "OTHER"]
        let genderKeys = ["ANY", "MALE", "FEMALE"]

        let selectedProvince = provinces.first {
            $0.provinceCode.caseInsensitiveCompare(viewModel.publicJobsQuery.provinceCode ?? "") == .orderedSame
        }
        let selectedPark = filteredParks.first {
            $0.industrialParkCode.caseInsensitiveCompare(viewModel.publicJobsQuery.industrialParkCode ?? "") == .orderedSame
        } ?? allParks.first {
            $0.industrialParkCode.caseInsensitiveCompare(viewModel.publicJobsQuery.industrialParkCode ?? "") == .orderedSame
        }
        let selectedLaborType = laborTypes.first {
            $0.laborTypeKey.caseInsensitiveCompare(viewModel.publicJobsQuery.laborTypeKey ?? "") == .orderedSame
        }
        let selectedShiftLabel: String? = {
            guard let key = viewModel.publicJobsQuery.shiftPattern, !key.isEmpty else { return nil }
            return RecruitmentPostContract.shiftPatternLabels[key] ?? key
        }()
        let selectedGenderLabel: String? = {
            guard let key = viewModel.publicJobsQuery.genderRequirement, !key.isEmpty else { return nil }
            return RecruitmentPostContract.genderRequirementLabels[key] ?? key
        }()

        return VStack(spacing: 8) {
            // Search Bar + Sort Toggle
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(SemanticColors.textMuted)

                    TextField("Tìm công ty, KCN, công việc…", text: $searchDraft)
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textPrimary)
                        .tint(theme.primary)
                        .submitLabel(.search)
                        .onSubmit {
                            applySearchQuery()
                        }
                        .accessibilityIdentifier("public_jobs_search_field")

                    if !searchDraft.isEmpty {
                        Button {
                            HapticsManager.selection()
                            searchDraft = ""
                            if viewModel.publicJobsQuery.q != nil {
                                viewModel.publicJobsQuery.q = nil
                                Task { await viewModel.loadPublicJobs(reset: true) }
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(SemanticColors.textMuted)
                                .frame(minWidth: 28, minHeight: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Xóa từ khóa")
                    }
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 40)
                .background(SemanticColors.surfaceMuted)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.borderSubtle.opacity(0.8), lineWidth: 0.8)
                )

                Menu {
                    ForEach([PublicJobsSortOrder.updatedDesc, PublicJobsSortOrder.publishedDesc], id: \.rawValue) { sortOrder in
                        Button {
                            HapticsManager.selection()
                            KeyboardDismissal.dismiss()
                            viewModel.publicJobsQuery.sort = sortOrder
                            Task { await viewModel.loadPublicJobs(reset: true) }
                        } label: {
                            menuSelectionRow(title: sortOrder.titleVi, isSelected: viewModel.publicJobsQuery.sort == sortOrder)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 11, weight: .bold))
                        Text(viewModel.publicJobsQuery.sort.titleVi)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundColor(theme.primary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 40)
                    .background(theme.primaryLight)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(theme.primary.opacity(0.28), lineWidth: 0.8)
                    )
                }
                .accessibilityIdentifier("public_jobs_sort_menu")
            }

            // Horizontal Filter Pill Bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // 1. Tỉnh/TP
                    Menu {
                        Button {
                            selectProvince(nil)
                        } label: {
                            menuSelectionRow(title: "Tất cả Tỉnh/TP", isSelected: viewModel.publicJobsQuery.provinceCode == nil)
                        }

                        if !provinces.isEmpty {
                            Divider()
                            ForEach(provinces) { province in
                                Button {
                                    selectProvince(province.provinceCode)
                                } label: {
                                    menuSelectionRow(
                                        title: "\(province.displayName) (\(province.jobCount))",
                                        isSelected: selectedProvince?.provinceCode == province.provinceCode
                                    )
                                }
                            }
                        }
                    } label: {
                        filterPillLabel(
                            icon: "map",
                            title: selectedProvince.map { "\($0.displayName) (\($0.jobCount))" } ?? "Tỉnh/TP",
                            isActive: viewModel.publicJobsQuery.provinceCode != nil,
                            hasDropdown: true,
                            theme: theme
                        )
                    }
                    .accessibilityIdentifier("public_jobs_filter_province")

                    // 2. KCN (filtered by selected provinceCode)
                    singleSelectFilterMenu(
                        icon: "building.2",
                        defaultLabel: "KCN",
                        allOptionTitle: "Tất cả KCN",
                        selectedTitle: selectedPark.map { "\($0.displayName) (\($0.jobCount))" },
                        selectedValue: selectedPark?.industrialParkCode,
                        options: filteredParks.map { FilterMenuOption(id: $0.industrialParkCode, title: "\($0.displayName) (\($0.jobCount))") },
                        isActive: viewModel.publicJobsQuery.industrialParkCode != nil,
                        accessibilityId: "public_jobs_filter_kcn",
                        theme: theme
                    ) { newCode in
                        viewModel.publicJobsQuery.industrialParkCode = newCode
                    }

                    // 3. Hình thức
                    singleSelectFilterMenu(
                        icon: "briefcase",
                        defaultLabel: "Hình thức",
                        allOptionTitle: "Tất cả hình thức",
                        selectedTitle: selectedLaborType.map { "\($0.displayName) (\($0.jobCount))" },
                        selectedValue: selectedLaborType?.laborTypeKey,
                        options: laborTypes.map { FilterMenuOption(id: $0.laborTypeKey, title: "\($0.displayName) (\($0.jobCount))") },
                        isActive: viewModel.publicJobsQuery.laborTypeKey != nil,
                        accessibilityId: "public_jobs_filter_labor_type",
                        theme: theme
                    ) { newKey in
                        viewModel.publicJobsQuery.laborTypeKey = newKey
                    }

                    // 4. Ca làm việc
                    singleSelectFilterMenu(
                        icon: "clock",
                        defaultLabel: "Ca làm việc",
                        allOptionTitle: "Tất cả ca làm việc",
                        selectedTitle: selectedShiftLabel,
                        selectedValue: viewModel.publicJobsQuery.shiftPattern,
                        options: shiftKeys.map { FilterMenuOption(id: $0, title: RecruitmentPostContract.shiftPatternLabels[$0] ?? $0) },
                        isActive: viewModel.publicJobsQuery.shiftPattern != nil,
                        accessibilityId: "public_jobs_filter_shift",
                        theme: theme
                    ) { newShift in
                        viewModel.publicJobsQuery.shiftPattern = newShift
                    }

                    // 5. Giới tính
                    singleSelectFilterMenu(
                        icon: "person.2",
                        defaultLabel: "Giới tính",
                        allOptionTitle: "Tất cả giới tính",
                        selectedTitle: selectedGenderLabel,
                        selectedValue: viewModel.publicJobsQuery.genderRequirement,
                        options: genderKeys.map { FilterMenuOption(id: $0, title: RecruitmentPostContract.genderRequirementLabels[$0] ?? $0) },
                        isActive: viewModel.publicJobsQuery.genderRequirement != nil,
                        accessibilityId: "public_jobs_filter_gender",
                        theme: theme
                    ) { newGender in
                        viewModel.publicJobsQuery.genderRequirement = newGender
                    }

                    // 6. Có ứng lương toggle pill
                    Button {
                        HapticsManager.selection()
                        KeyboardDismissal.dismiss()
                        viewModel.publicJobsQuery.salaryAdvanceAvailableOnly.toggle()
                        Task { await viewModel.loadPublicJobs(reset: true) }
                    } label: {
                        filterPillLabel(
                            icon: viewModel.publicJobsQuery.salaryAdvanceAvailableOnly ? "checkmark.circle.fill" : "banknote",
                            title: "Có ứng lương",
                            isActive: viewModel.publicJobsQuery.salaryAdvanceAvailableOnly,
                            hasDropdown: false,
                            theme: theme
                        )
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("public_jobs_filter_salary_advance")

                    // 7. Xóa lọc
                    if viewModel.publicJobsQuery.hasActiveFilters {
                        Button {
                            HapticsManager.selection()
                            KeyboardDismissal.dismiss()
                            searchDraft = ""
                            Task { await viewModel.clearPublicJobsFilters() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("Xóa lọc")
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(.horizontal, 11)
                            .frame(minHeight: 34)
                            .background(SemanticColors.dangerBg)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("public_jobs_filter_clear")
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, isEmbeddedInPartnerShell ? 4 : 10)
        .padding(.bottom, 8)
        .background(Color.white)
        .overlay(
            Rectangle()
                .frame(height: 0.5)
                .foregroundColor(SemanticColors.borderSubtle.opacity(0.65)),
            alignment: .bottom
        )
    }

    private func singleSelectFilterMenu(
        icon: String,
        defaultLabel: String,
        allOptionTitle: String,
        selectedTitle: String?,
        selectedValue: String?,
        options: [FilterMenuOption],
        isActive: Bool,
        accessibilityId: String,
        theme: MiniBiThemePalette,
        onSelect: @escaping (String?) -> Void
    ) -> some View {
        Menu {
            Button {
                HapticsManager.selection()
                KeyboardDismissal.dismiss()
                onSelect(nil)
                Task { await viewModel.loadPublicJobs(reset: true) }
            } label: {
                menuSelectionRow(title: allOptionTitle, isSelected: selectedValue == nil)
            }

            if !options.isEmpty {
                Divider()
                ForEach(options) { option in
                    Button {
                        HapticsManager.selection()
                        KeyboardDismissal.dismiss()
                        onSelect(option.id)
                        Task { await viewModel.loadPublicJobs(reset: true) }
                    } label: {
                        menuSelectionRow(title: option.title, isSelected: selectedValue == option.id)
                    }
                }
            }
        } label: {
            filterPillLabel(
                icon: icon,
                title: selectedTitle ?? defaultLabel,
                isActive: isActive,
                hasDropdown: true,
                theme: theme
            )
        }
        .accessibilityIdentifier(accessibilityId)
    }

    @ViewBuilder
    private func menuSelectionRow(title: String, isSelected: Bool) -> some View {
        if isSelected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    private func filterPillLabel(
        icon: String,
        title: String,
        isActive: Bool,
        hasDropdown: Bool,
        theme: MiniBiThemePalette
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
            if hasDropdown {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
        }
        .foregroundColor(isActive ? theme.primary : SemanticColors.textPrimary)
        .padding(.horizontal, 11)
        .frame(minHeight: 34)
        .background(isActive ? theme.primaryLight : SemanticColors.surfaceMuted)
        .overlay(
            Capsule()
                .stroke(isActive ? theme.primary.opacity(0.45) : SemanticColors.borderSubtle, lineWidth: 0.9)
        )
        .clipShape(Capsule())
        .contentShape(Capsule())
    }

    private func applySearchQuery() {
        KeyboardDismissal.dismiss()
        let cleaned = searchDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        viewModel.publicJobsQuery.q = cleaned.isEmpty ? nil : cleaned
        Task { await viewModel.loadPublicJobs(reset: true) }
    }

    private func selectProvince(_ provinceCode: String?) {
        HapticsManager.selection()
        KeyboardDismissal.dismiss()
        viewModel.publicJobsQuery.provinceCode = provinceCode
        if let provinceCode,
           let currentParkCode = viewModel.publicJobsQuery.industrialParkCode,
           !currentParkCode.isEmpty {
            let parks = viewModel.publicJobsFacets?.industrialParks ?? []
            let parkBelongsToProvince = parks.contains {
                $0.industrialParkCode.caseInsensitiveCompare(currentParkCode) == .orderedSame
                    && $0.provinceCode.caseInsensitiveCompare(provinceCode) == .orderedSame
            }
            if !parkBelongsToProvince {
                viewModel.publicJobsQuery.industrialParkCode = nil
            }
        }
        Task { await viewModel.loadPublicJobs(reset: true) }
    }

    private func publicJobSkeletonCard(index: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(index). Công ty TNHH Sản xuất Linh kiện Điện tử")
                .font(.headline.weight(.bold))
            Text("KCN Quế Võ · Bắc Ninh")
                .font(.caption)
            Text("Thu nhập: 9.000.000 đ – 13.000.000 đ")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.surfaceMuted)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            HStack(spacing: 8) {
                Text("Chính thức")
                    .font(.caption2.weight(.semibold))
                Text("Hai ca")
                    .font(.caption2.weight(.semibold))
                Text("SL: 100 người")
                    .font(.caption2.weight(.semibold))
                Spacer()
            }
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .fill(SemanticColors.surfaceMuted)
                    .frame(height: 40)
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .fill(SemanticColors.surfaceMuted)
                    .frame(height: 40)
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }
}

// MARK: - 2D Public Job Card

private struct PublicJobCardView: View {
    let index: Int
    let job: PublicJobItem
    let theme: MiniBiThemePalette
    let onOpenDetail: () -> Void
    let onQuickApply: () -> Void

    var body: some View {
        let baseSalaryDisplay = RecruitmentPostContract.formatVnd(job.compensation.baseSalaryVnd)
        let incomeDisplay = RecruitmentPostContract.formatIncomeRange(
            minVnd: job.compensation.averageIncomeMinVnd,
            maxVnd: job.compensation.averageIncomeMaxVnd
        )
        let shiftLabel = RecruitmentPostContract.shiftPatternLabels[job.general.shiftPattern]
            ?? RecruitmentPostContract.formatText(job.general.shiftPattern)
        let headcountDisplay = RecruitmentPostContract.formatHeadcount(job.general.expectedHeadcount)
        let locationLine = "\(job.location.industrialParkName) · \(job.location.provinceName)"

        VStack(alignment: .leading, spacing: 10) {
            // Tappable header & specs region opens Detail Sheet
            Button(action: onOpenDetail) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(index). \(job.general.customerName)")
                        .font(.headline.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(theme.primary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 6) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textMuted)
                        Text(locationLine)
                            .font(.caption.weight(.medium))
                            .foregroundColor(SemanticColors.textSecondary)
                            .lineLimit(2)
                    }

                    // Highlight Income & Base Salary Box
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            salaryMetricPair(
                                label: "LCB:",
                                value: baseSalaryDisplay,
                                labelColor: SemanticColors.textSecondary,
                                valueColor: SemanticColors.textPrimary,
                                valueWeight: .semibold
                            )
                            .fixedSize(horizontal: true, vertical: false)

                            Text("·")
                                .font(.caption.weight(.bold))
                                .foregroundColor(SemanticColors.textMuted)

                            salaryMetricPair(
                                label: "Thu nhập:",
                                value: incomeDisplay,
                                labelColor: SemanticColors.successText,
                                valueColor: SemanticColors.successText,
                                valueWeight: .bold
                            )
                            .fixedSize(horizontal: true, vertical: false)

                            Spacer(minLength: 0)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            salaryMetricPair(
                                label: "LCB:",
                                value: baseSalaryDisplay,
                                labelColor: SemanticColors.textSecondary,
                                valueColor: SemanticColors.textPrimary,
                                valueWeight: .semibold
                            )
                            salaryMetricPair(
                                label: "Thu nhập:",
                                value: incomeDisplay,
                                labelColor: SemanticColors.successText,
                                valueColor: SemanticColors.successText,
                                valueWeight: .bold
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(SemanticColors.successBg.opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                            .stroke(SemanticColors.successText.opacity(0.18), lineWidth: 0.8)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

                    // Chips Row: Labor Types, Shift Pattern, Headcount, Salary Advance
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(job.general.laborTypes) { lt in
                                Text(lt.displayName)
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(SemanticColors.surfaceMuted)
                                    .foregroundColor(SemanticColors.textPrimary)
                                    .clipShape(Capsule())
                            }

                            Text(shiftLabel)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(SemanticColors.surfaceMuted)
                                .foregroundColor(SemanticColors.textSecondary)
                                .clipShape(Capsule())

                            if job.general.expectedHeadcount != nil {
                                Text("SL: \(headcountDisplay)")
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(theme.primaryLight)
                                    .foregroundColor(theme.primary)
                                    .clipShape(Capsule())
                            }

                            if job.compensation.salaryAdvanceAvailable {
                                HStack(spacing: 3) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 10))
                                    Text("Có ứng lương")
                                }
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(SemanticColors.infoBg)
                                .foregroundColor(SemanticColors.infoText)
                                .clipShape(Capsule())
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Action Footer: Chi tiết + Ứng tuyển nhanh
            HStack(spacing: 10) {
                Button(action: onOpenDetail) {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.caption.weight(.semibold))
                        Text("Chi tiết")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(theme.primary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(theme.primaryLight)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(theme.primary.opacity(0.25), lineWidth: 0.8)
                    )
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("public_job_detail_btn_\(job.publicSlug)")

                Button(action: onQuickApply) {
                    HStack(spacing: 5) {
                        Image(systemName: "paperplane.fill")
                            .font(.caption.weight(.semibold))
                        Text("Ứng tuyển nhanh")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("public_job_apply_btn_\(job.publicSlug)")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    private func salaryMetricPair(
        label: String,
        value: String,
        labelColor: Color,
        valueColor: Color,
        valueWeight: Font.Weight
    ) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundColor(labelColor)
            Text(value)
                .font(.caption.weight(valueWeight))
                .monospacedDigit()
                .foregroundColor(valueColor)
        }
    }
}

// MARK: - 2D Public Job Detail Sheet

private struct PublicJobDetailSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel

    private func isProvided(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != RecruitmentPostContract.unprovidedLabel
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        let detail = viewModel.selectedPublicJobDetail

        NavigationStack {
            ZStack(alignment: .bottom) {
                theme.background.ignoresSafeArea()

                if viewModel.isLoadingPublicJobDetail && detail == nil {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(theme.primary)
                        Text("Đang tải chi tiết việc làm…")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = viewModel.publicJobDetailError, detail == nil {
                    PublicPortalStateView(
                        iconName: "exclamationmark.circle",
                        title: "Không thể tải chi tiết",
                        message: error,
                        actionTitle: "Thử lại",
                        theme: theme,
                        accessibilityId: "public_job_detail_retry_button"
                    ) {
                        if let slug = viewModel.selectedPublicJobSlug {
                            Task { await viewModel.openPublicJobDetail(slug: slug) }
                        }
                    }
                } else if let detail {
                    let job = detail.item

                    VStack(spacing: 0) {
                        if viewModel.isLoadingPublicJobDetail {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .scaleEffect(0.75)
                                    .tint(theme.primary)
                                Text("Đang cập nhật thông tin…")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(SemanticColors.textSecondary)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.white)
                        }

                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                // 1. Hero Highlight
                                heroOverviewCard(job: job, theme: theme)

                                // 2. Mô tả công việc & Môi trường / Tư thế / Ca / Thời gian cung ứng
                                jobAndEnvironmentCard(job: job, theme: theme)

                                // 3. Lương, thưởng chuyên cần, phụ cấp & đơn giá ca
                                compensationAndShiftRatesCard(comp: job.compensation, theme: theme)

                                // 4. Yêu cầu ứng viên
                                candidateRequirementsCard(candidate: job.candidate, theme: theme)

                                // 5. Hồ sơ cần chuẩn bị
                                applicationDocumentsCard(docs: job.documents, theme: theme)

                                // 6. Việc làm liên quan
                                if !detail.relatedItems.isEmpty {
                                    relatedJobsCard(relatedItems: detail.relatedItems, theme: theme)
                                }

                                // Footer Metadata Tile
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Ngày đăng: \(RecruitmentPostContract.formatTimestampVi(job.publishedAt))")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundColor(SemanticColors.textSecondary)
                                    Text("Cập nhật gần nhất: \(RecruitmentPostContract.formatTimestampVi(job.updatedAt))")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundColor(SemanticColors.textSecondary)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
                            }
                            .padding(14)
                        }

                        // Sticky Bottom Quick Apply Bar
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(SemanticColors.borderSubtle.opacity(0.65))
                                .frame(height: 0.5)

                            Button {
                                HapticsManager.lightImpact()
                                viewModel.openQuickApply(for: job)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "paperplane.fill")
                                        .font(.subheadline.weight(.bold))
                                    Text("Ứng tuyển nhanh")
                                        .font(.headline.weight(.bold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(theme.primary)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .accessibilityIdentifier("public_job_detail_apply_button")
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .background(.ultraThinMaterial)
                    }
                }
            }
            .navigationTitle(detail?.item.general.customerName ?? "Chi tiết việc làm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        viewModel.closePublicJobDetail()
                    }
                }
            }
        }
        // Stack Quick Apply cleanly over Detail Sheet when triggered from Detail
        .sheet(
            isPresented: Binding(
                get: { viewModel.quickApplyTargetJob != nil },
                set: { isPresented in
                    if !isPresented {
                        viewModel.closeQuickApply()
                    }
                }
            )
        ) {
            QuickApplyModalSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
    }

    // MARK: - 1. Hero Highlight Card

    private func heroOverviewCard(job: PublicJobItem, theme: MiniBiThemePalette) -> some View {
        let incomeDisplay = RecruitmentPostContract.formatIncomeRange(
            minVnd: job.compensation.averageIncomeMinVnd,
            maxVnd: job.compensation.averageIncomeMaxVnd
        )
        let baseSalaryDisplay = RecruitmentPostContract.formatVnd(job.compensation.baseSalaryVnd)
        let baseSalaryConditions = RecruitmentPostContract.formatText(job.compensation.baseSalaryConditions)
        let headcountDisplay = RecruitmentPostContract.formatHeadcount(job.general.expectedHeadcount)
        let shiftDisplay = RecruitmentPostContract.shiftPatternLabels[job.general.shiftPattern]
            ?? RecruitmentPostContract.formatText(job.general.shiftPattern)
        let ageDisplay = RecruitmentPostContract.formatAgeRange(ageMin: job.candidate.ageMin, ageMax: job.candidate.ageMax)
        let genderDisplay = resolvedGenderLabel(job.candidate)
        let eduDisplay = RecruitmentPostContract.educationRequirementLabels[job.candidate.educationRequirement]
            ?? RecruitmentPostContract.formatText(job.candidate.educationRequirement)
        let expDisplay = job.candidate.experienceRequired ? "Có" : "Không"
        let laborDisplay = job.general.laborTypes.isEmpty
            ? RecruitmentPostContract.unprovidedLabel
            : job.general.laborTypes.map(\.displayName).joined(separator: ", ")

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(job.general.customerName)
                    .font(.title3.weight(.bold))
                    .foregroundColor(theme.primary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                    Text("\(job.location.industrialParkName) · \(job.location.provinceName)")
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.textSecondary)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text(laborDisplay)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(theme.primaryLight)
                        .foregroundColor(theme.primary)
                        .clipShape(Capsule())

                    if let origin = job.general.investmentOrigin, isProvided(origin) {
                        Text("Vốn: \(origin)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(SemanticColors.surfaceMuted)
                            .foregroundColor(SemanticColors.textSecondary)
                            .clipShape(Capsule())
                    }

                    if job.compensation.salaryAdvanceAvailable {
                        Text("Có ứng lương")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(SemanticColors.infoBg)
                            .foregroundColor(SemanticColors.infoText)
                            .clipShape(Capsule())
                    }

                    if job.compensation.weeklySalaryAvailable {
                        Text("Có lương tuần")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(SemanticColors.successBg)
                            .foregroundColor(SemanticColors.successText)
                            .clipShape(Capsule())
                    }
                }
            }

            // Highlight Income & Base Salary Box
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("THU NHẬP DỰ KIẾN")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(SemanticColors.successText.opacity(0.85))
                    Text(incomeDisplay)
                        .font(.title3.weight(.heavy))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.successText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(SemanticColors.successText.opacity(0.18))

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Lương cơ bản:")
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.textSecondary)
                    Text(baseSalaryDisplay)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textPrimary)
                }

                if isProvided(baseSalaryConditions) {
                    Text(baseSalaryConditions)
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.successBg)
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .stroke(SemanticColors.successText.opacity(0.22), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))

            // 2x2 Core Metrics Grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                heroMetricTile(
                    icon: "person.3.fill",
                    label: "Số lượng tuyển",
                    value: headcountDisplay,
                    tint: theme.primary
                )
                heroMetricTile(
                    icon: "person.text.rectangle.fill",
                    label: "Độ tuổi & Giới tính",
                    value: "\(ageDisplay) · \(genderDisplay)",
                    tint: theme.primary
                )
                heroMetricTile(
                    icon: "clock.fill",
                    label: "Ca làm việc",
                    value: shiftDisplay,
                    tint: theme.primary
                )
                heroMetricTile(
                    icon: "graduationcap.fill",
                    label: "Học vấn & KN",
                    value: "\(eduDisplay) · KN: \(expDisplay)",
                    tint: theme.primary
                )
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    private func heroMetricTile(icon: String, label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                    .foregroundColor(tint)
                Text(label)
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textSecondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundColor(SemanticColors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
    }

    // MARK: - 2. Job & Work Environment Card

    private func jobAndEnvironmentCard(job: PublicJobItem, theme: MiniBiThemePalette) -> some View {
        let envDisplay = job.general.environmentTypes.isEmpty
            ? RecruitmentPostContract.unprovidedLabel
            : job.general.environmentTypes.map { RecruitmentPostContract.environmentTypeLabels[$0] ?? $0 }.joined(separator: ", ")
        let postureDisplay = job.general.workPostures.isEmpty
            ? RecruitmentPostContract.unprovidedLabel
            : job.general.workPostures.map { RecruitmentPostContract.workPostureLabels[$0] ?? $0 }.joined(separator: ", ")
        let shiftDisplay = RecruitmentPostContract.shiftPatternLabels[job.general.shiftPattern]
            ?? RecruitmentPostContract.formatText(job.general.shiftPattern)

        let rows: [(String, String)] = [
            ("Môi trường làm việc", envDisplay),
            ("Tư thế làm việc", postureDisplay),
            ("Ca làm việc", shiftDisplay),
            ("Chi tiết ca làm", RecruitmentPostContract.formatText(job.general.shiftDetails)),
            ("Thời gian cung ứng", RecruitmentPostContract.formatText(job.general.supplyScheduleText)),
            ("Ngành nghề SX", RecruitmentPostContract.formatText(job.general.manufacturingIndustry))
        ].filter { isProvided($0.1) }

        return VStack(alignment: .leading, spacing: 10) {
            sectionHeader(icon: "briefcase.fill", title: "Công việc & Môi trường làm việc", theme: theme)

            VStack(alignment: .leading, spacing: 4) {
                Text("Mô tả công việc")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(SemanticColors.textMuted)
                Text(RecruitmentPostContract.formatText(job.general.jobDescription))
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)

            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                PublicJobMetaRow(label: row.0, value: row.1)
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    // MARK: - 3. Compensation, Allowances & Shift Rates Card

    private func compensationAndShiftRatesCard(comp: RecruitmentPostCompensationSection, theme: MiniBiThemePalette) -> some View {
        let allowances: [(title: String, amount: String, condition: String)] = [
            ("Thưởng chuyên cần", RecruitmentPostContract.formatVnd(comp.attendanceBonusVnd), RecruitmentPostContract.formatText(comp.attendanceBonusConditions)),
            ("Phụ cấp sinh hoạt", RecruitmentPostContract.formatVnd(comp.livingAllowanceVnd), RecruitmentPostContract.formatText(comp.livingAllowanceConditions)),
            ("Phụ cấp thâm niên", RecruitmentPostContract.formatVnd(comp.seniorityAllowanceVnd), RecruitmentPostContract.formatText(comp.seniorityAllowanceConditions)),
            ("Phụ cấp độc hại / thị lực", RecruitmentPostContract.formatVnd(comp.eyesightAllowanceVnd), RecruitmentPostContract.formatText(comp.eyesightAllowanceConditions)),
            ("Phụ cấp khác", RecruitmentPostContract.formatText(comp.otherAllowanceText), RecruitmentPostContract.unprovidedLabel)
        ].filter { isProvided($0.amount) || isProvided($0.condition) }

        let shiftRates: [(label: String, value: String)] = [
            ("Ca ngày 8h", RecruitmentPostContract.formatVnd(comp.dayShift8hVnd)),
            ("Ca ngày 11h", RecruitmentPostContract.formatVnd(comp.dayShift11hVnd)),
            ("Ca đêm 8h", RecruitmentPostContract.formatVnd(comp.nightShift8hVnd)),
            ("Ca đêm 11h", RecruitmentPostContract.formatVnd(comp.nightShift11hVnd)),
            ("Chủ nhật ngày 11h", RecruitmentPostContract.formatVnd(comp.sundayDay11hVnd)),
            ("Chủ nhật đêm 11h", RecruitmentPostContract.formatVnd(comp.sundayNight11hVnd)),
            ("Ngày lễ ngày 11h", RecruitmentPostContract.formatVnd(comp.holidayDay11hVnd)),
            ("Ngày lễ đêm 11h", RecruitmentPostContract.formatVnd(comp.holidayNight11hVnd))
        ].filter { isProvided($0.value) }

        let salaryAdvanceSummary: String = {
            if !comp.salaryAdvanceAvailable { return "Không" }
            let details = [
                RecruitmentPostContract.formatVnd(comp.salaryAdvanceAmountVnd),
                RecruitmentPostContract.formatText(comp.salaryAdvanceSchedule)
            ].filter { isProvided($0) }
            return details.isEmpty ? "Có" : "Có (\(details.joined(separator: " · ")))"
        }()

        let weeklySalarySummary: String = {
            if !comp.weeklySalaryAvailable { return "Không" }
            let sched = RecruitmentPostContract.formatText(comp.weeklySalaryPaymentSchedule)
            return isProvided(sched) ? "Có (\(sched))" : "Có"
        }()

        let ppeSummary: String = {
            let base = comp.ppeProvided ? "Có cấp phát" : "Không"
            let details = RecruitmentPostContract.formatText(comp.ppeDetails)
            return isProvided(details) ? "\(base) · \(details)" : base
        }()

        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "banknote.fill", title: "Lương, Phụ cấp & Đơn giá ca", theme: theme)

            VStack(alignment: .leading, spacing: 8) {
                Text("Thưởng & Phụ cấp")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textSecondary)

                if allowances.isEmpty {
                    Text("Chưa cung cấp phụ cấp chi tiết.")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                } else {
                    ForEach(Array(allowances.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .top) {
                                Text(item.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                                if isProvided(item.amount) {
                                    Text(item.amount)
                                        .font(.caption.weight(.bold))
                                        .monospacedDigit()
                                        .foregroundColor(SemanticColors.successText)
                                }
                            }
                            if isProvided(item.condition) {
                                Text(item.condition)
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                        }
                        .padding(8)
                        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                    }
                }
            }

            if !shiftRates.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Đơn giá theo ca")
                        .font(.caption.weight(.bold))
                        .foregroundColor(SemanticColors.textSecondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(Array(shiftRates.enumerated()), id: \.offset) { _, rate in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rate.label)
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)
                                Text(rate.value)
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundColor(SemanticColors.textPrimary)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                        }
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                PublicJobMetaRow(label: "Thanh toán lương", value: RecruitmentPostContract.formatText(comp.salaryPaymentSchedule))
                PublicJobMetaRow(label: "Ứng lương", value: salaryAdvanceSummary)
                PublicJobMetaRow(label: "Lương tuần", value: weeklySalarySummary)
                PublicJobMetaRow(label: "BHLĐ / Đồng phục", value: ppeSummary)
                let otherBenefits = RecruitmentPostContract.formatText(comp.otherBenefits)
                if isProvided(otherBenefits) {
                    PublicJobMetaRow(label: "Phúc lợi khác", value: otherBenefits)
                }
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    // MARK: - 4. Candidate Requirements Card

    private func candidateRequirementsCard(candidate: PublicJobCandidate, theme: MiniBiThemePalette) -> some View {
        let ageDisplay = RecruitmentPostContract.formatAgeRange(ageMin: candidate.ageMin, ageMax: candidate.ageMax)
        let genderDisplay = resolvedGenderLabel(candidate)
        let eduDisplay = RecruitmentPostContract.educationRequirementLabels[candidate.educationRequirement]
            ?? RecruitmentPostContract.formatText(candidate.educationRequirement)
        let expSummary: String = {
            if !candidate.experienceRequired {
                return "Không yêu cầu kinh nghiệm"
            }
            let details = RecruitmentPostContract.formatText(candidate.experienceDetails)
            return isProvided(details) ? "Có · \(details)" : "Có"
        }()

        return VStack(alignment: .leading, spacing: 10) {
            sectionHeader(icon: "person.badge.shield.checkmark.fill", title: "Yêu cầu ứng viên", theme: theme)

            PublicJobMetaRow(label: "Độ tuổi", value: ageDisplay)
            PublicJobMetaRow(label: "Giới tính", value: genderDisplay)
            PublicJobMetaRow(label: "Trình độ học vấn", value: eduDisplay)
            PublicJobMetaRow(label: "Kinh nghiệm", value: expSummary)

            HStack(alignment: .center, spacing: 8) {
                Text("Nhận NLĐ cũ:")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
                    .frame(width: 128, alignment: .leading)
                Text(candidate.acceptFormerCustomerWorkers ? "Có nhận" : "Không nhận")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(candidate.acceptFormerCustomerWorkers ? SemanticColors.successBg : SemanticColors.warningBg)
                    .foregroundColor(candidate.acceptFormerCustomerWorkers ? SemanticColors.successText : SemanticColors.warningText)
                    .clipShape(Capsule())
                Spacer()
            }

            let entryTest = RecruitmentPostContract.formatText(candidate.entryAssessmentText)
            if isProvided(entryTest) {
                PublicJobMetaRow(label: "Kiểm tra đầu vào", value: entryTest)
            }
            let otherReqs = RecruitmentPostContract.formatText(candidate.otherRequirementsText)
            if isProvided(otherReqs) {
                PublicJobMetaRow(label: "Yêu cầu khác", value: otherReqs)
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    // MARK: - 5. Application Documents Card

    private func applicationDocumentsCard(docs: RecruitmentPostDocumentsSection, theme: MiniBiThemePalette) -> some View {
        let otherDocLabel: String = {
            let text = RecruitmentPostContract.formatText(docs.otherDocumentsText)
            if docs.requireOtherDocuments && isProvided(text) {
                return "Giấy tờ khác: \(text)"
            }
            return "Giấy tờ khác"
        }()

        let allDocs: [(label: String, required: Bool)] = [
            ("CCCD gốc & bản sao", docs.requireOriginalCccdAndCopy),
            ("Sơ yếu lý lịch công chứng", docs.requireCertifiedResume),
            ("Giấy khám sức khỏe (6 tháng)", docs.requireHealthCertificateWithin6Months),
            ("Ảnh 3x4", docs.requirePhoto3x4),
            ("Bằng cấp/chứng chỉ", docs.requireDegreeOrCertificate),
            ("Sổ BHXH", docs.requireSocialInsuranceBook),
            (otherDocLabel, docs.requireOtherDocuments)
        ]
        let requiredDocs = allDocs.filter { $0.required }
        let optionalDocs = allDocs.filter { !$0.required }

        return VStack(alignment: .leading, spacing: 10) {
            sectionHeader(icon: "checklist", title: "Hồ sơ cần chuẩn bị", theme: theme)

            if requiredDocs.isEmpty {
                Text("Không yêu cầu hồ sơ bắt buộc.")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(requiredDocs.enumerated()), id: \.offset) { _, doc in
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundColor(SemanticColors.successText)
                            Text(doc.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                        }
                    }
                }
            }

            if !optionalDocs.isEmpty {
                Divider()
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "minus.circle")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                    Text("Không bắt buộc: \(optionalDocs.map(\.label).joined(separator: ", "))")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    // MARK: - 6. Related Jobs Card

    private func relatedJobsCard(relatedItems: [PublicJobItem], theme: MiniBiThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(icon: "sparkles.rectangle.stack.fill", title: "Việc làm liên quan", theme: theme)

            ForEach(relatedItems) { related in
                let income = RecruitmentPostContract.formatIncomeRange(
                    minVnd: related.compensation.averageIncomeMinVnd,
                    maxVnd: related.compensation.averageIncomeMaxVnd
                )
                Button {
                    HapticsManager.selection()
                    Task { await viewModel.openPublicJobDetail(slug: related.publicSlug) }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(related.general.customerName)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            Text("\(related.location.industrialParkName) · \(related.location.provinceName)")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                                .lineLimit(1)

                            Text("Thu nhập: \(income)")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundColor(SemanticColors.successText)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.textMuted)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
                }
                .buttonStyle(HrpPressableButtonStyle())
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    private func resolvedGenderLabel(_ candidate: PublicJobCandidate) -> String {
        let label = candidate.genderLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !label.isEmpty {
            return label
        }
        return RecruitmentPostContract.genderRequirementLabels[candidate.genderRequirement]
            ?? RecruitmentPostContract.formatText(candidate.genderRequirement)
    }

    private func sectionHeader(icon: String, title: String, theme: MiniBiThemePalette) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundColor(theme.primary)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundColor(theme.primary)
        }
    }
}

private struct PublicJobMetaRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(label):")
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)
                .frame(width: 128, alignment: .leading)
            Text(value)
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundColor(SemanticColors.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Quick Apply Modal Sheet

private struct QuickApplyModalSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel

    private enum FocusField: Hashable {
        case name
        case phone
    }

    @FocusState private var focusedField: FocusField?

    var body: some View {
        let theme = viewModel.selectedTheme
        let job = viewModel.quickApplyTargetJob

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let job {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Vị trí ứng tuyển")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(theme.primary)
                            Text(job.general.customerName)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(job.location.industrialParkName) · \(job.location.provinceName)")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD, fill: theme.primaryLight.opacity(0.65), borderColor: theme.primary.opacity(0.25))
                    }

                    if let result = viewModel.quickApplyResult, result.status == "ACCEPTED" {
                        quickApplySuccessCard(result: result, theme: theme)
                    } else {
                        quickApplyFormCard(theme: theme)
                    }
                }
                .padding(14)
            }
            .background(theme.background)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Ứng tuyển nhanh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        KeyboardDismissal.dismiss()
                        viewModel.closeQuickApply()
                    }
                }
            }
        }
    }

    private func quickApplyFormCard(theme: MiniBiThemePalette) -> some View {
        let isNameError = viewModel.quickApplyFieldError == "applicant_name"
        let isPhoneError = viewModel.quickApplyFieldError == "applicant_phone"
        let hasError = (viewModel.quickApplyErrorMessage?.isEmpty == false)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Họ và tên")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textSecondary)

                HStack(spacing: 8) {
                    Image(systemName: "person.fill")
                        .font(.caption)
                        .foregroundColor(isNameError ? SemanticColors.dangerText : theme.primary)
                    TextField("Nhập họ và tên (VD: Nguyễn Văn A)", text: $viewModel.quickApplyApplicantName)
                        .focused($focusedField, equals: .name)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .phone }
                        .foregroundColor(SemanticColors.textPrimary)
                        .tint(theme.primary)
                        .accessibilityIdentifier("quick_apply_name_field")
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(
                            isNameError ? SemanticColors.dangerText : (focusedField == .name ? theme.primary : SemanticColors.borderSubtle),
                            lineWidth: (isNameError || focusedField == .name) ? 1.4 : 0.9
                        )
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Số điện thoại")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textSecondary)

                HStack(spacing: 8) {
                    Image(systemName: "phone.fill")
                        .font(.caption)
                        .foregroundColor(isPhoneError ? SemanticColors.dangerText : theme.primary)
                    TextField("Nhập số điện thoại", text: $viewModel.quickApplyApplicantPhone)
                        .focused($focusedField, equals: .phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .foregroundColor(SemanticColors.textPrimary)
                        .tint(theme.primary)
                        .accessibilityIdentifier("quick_apply_phone_field")
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(
                            isPhoneError ? SemanticColors.dangerText : (focusedField == .phone ? theme.primary : SemanticColors.borderSubtle),
                            lineWidth: (isPhoneError || focusedField == .phone) ? 1.4 : 0.9
                        )
                )

                Text("Hỗ trợ 0xxx / +84xxx")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
            }

            if let errorMsg = viewModel.quickApplyErrorMessage, !errorMsg.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.dangerText)
                    Text(errorMsg)
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.dangerText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(SemanticColors.dangerBg)
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                )
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }

            Button {
                focusedField = nil
                KeyboardDismissal.dismiss()
                HapticsManager.lightImpact()
                Task {
                    await viewModel.submitQuickApply()
                    if viewModel.quickApplyResult != nil {
                        HapticsManager.success()
                    } else if viewModel.quickApplyErrorMessage != nil {
                        HapticsManager.error()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isSubmittingQuickApply {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.85)
                    } else {
                        Image(systemName: hasError ? "arrow.clockwise" : "paperplane.fill")
                            .font(.subheadline.weight(.bold))
                    }
                    Text(viewModel.isSubmittingQuickApply ? "Đang gửi…" : (hasError ? "Gửi lại" : "Gửi đơn ứng tuyển"))
                        .font(.subheadline.weight(.bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(theme.primary)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .disabled(viewModel.isSubmittingQuickApply)
            .accessibilityIdentifier("quick_apply_submit_button")
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
    }

    private func quickApplySuccessCard(result: PublicQuickApplyResponse, theme: MiniBiThemePalette) -> some View {
        VStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .fill(SemanticColors.successBg)
                    .frame(width: 60, height: 60)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(SemanticColors.successText)
            }

            Text("Ứng tuyển thành công")
                .font(.title3.weight(.bold))
                .foregroundColor(SemanticColors.textPrimary)

            VStack(spacing: 6) {
                Text("Mã đơn: \(result.applicationId)")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(theme.primary)
                    .textSelection(.enabled)

                Text("Thời gian tiếp nhận: \(RecruitmentPostContract.formatTimestampVi(result.submittedAt))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textSecondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)

            if result.idempotentReplay {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.caption)
                        .foregroundColor(SemanticColors.infoText)
                    Text("Đơn ứng tuyển đã được ghi nhận trước đó (không tạo trùng)")
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.infoText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(SemanticColors.infoBg)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }

            Button {
                HapticsManager.selection()
                viewModel.closeQuickApply()
            } label: {
                Text("Đóng")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityIdentifier("quick_apply_close_button")
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusHero)
    }
}

// MARK: - About View (Verbatim HrpCompanyProfileData)

private struct PublicPortalAboutView: View {
    let theme: MiniBiThemePalette
    let onOpenJobs: (() -> Void)?
    let onOpenContact: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Hero Corporate Identity Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .fill(Color.white)
                                .frame(width: 56, height: 56)
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(theme.topBarBorder, lineWidth: 0.9)
                                )
                            Image("hrpartner_logo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(HrpCompanyProfileData.legalName)
                                .font(.headline.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("MST: \(HrpCompanyProfileData.taxCode)")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(theme.primaryLight)
                                .foregroundColor(theme.primary)
                                .clipShape(Capsule())
                        }
                    }

                    Text(HrpCompanyProfileData.tagline)
                        .font(.subheadline.weight(.semibold))
                        .italic()
                        .foregroundColor(theme.primary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusHero)

                // Narrative Sections
                ForEach(Array(HrpCompanyProfileData.aboutSections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "building.2.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.primary)
                            Text(section.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                            Text(paragraph)
                                .font(.subheadline)
                                .foregroundColor(SemanticColors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
                }

                // Services Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(theme.primary)
                        Text("Dịch vụ của HRP Việt Nam")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(theme.primary)
                    }

                    ForEach(Array(HrpCompanyProfileData.services.enumerated()), id: \.offset) { idx, service in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .frame(width: 22, height: 22)
                                .background(theme.primaryLight)
                                .foregroundColor(theme.primary)
                                .clipShape(Circle())
                            Text(service)
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(SemanticColors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)

                if onOpenJobs != nil || onOpenContact != nil {
                    HStack(spacing: 10) {
                        if let onOpenJobs {
                            Button(action: onOpenJobs) {
                                HStack(spacing: 6) {
                                    Image(systemName: "briefcase.fill")
                                    Text("Xem việc đang tuyển")
                                }
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(theme.primary)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                        }
                        if let onOpenContact {
                            Button(action: onOpenContact) {
                                HStack(spacing: 6) {
                                    Image(systemName: "phone.fill")
                                    Text("Liên hệ")
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.primary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(theme.primaryLight)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                        }
                    }
                }
            }
            .padding(14)
        }
        .background(theme.background)
    }
}

// MARK: - Contact View (Verbatim HrpCompanyProfileData)

private struct PublicPortalContactView: View {
    let theme: MiniBiThemePalette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Header Summary Card
                VStack(alignment: .leading, spacing: 6) {
                    Text(HrpCompanyProfileData.legalName)
                        .font(.headline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Text("MST: \(HrpCompanyProfileData.taxCode) · \(HrpCompanyProfileData.tagline)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(theme.primary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusHero)

                // Address Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(theme.primary)
                        Text("Địa chỉ văn phòng")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(theme.primary)
                    }

                    Text(HrpCompanyProfileData.address)
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let mapUrl = URL(string: HrpCompanyProfileData.mapUrl) {
                        Link(destination: mapUrl) {
                            HStack(spacing: 8) {
                                Image(systemName: "map.fill")
                                Text("Mở bản đồ Google Maps")
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(theme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .accessibilityIdentifier("public_contact_map_link")
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)

                // Direct Channels Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "phone.bubble.left.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(theme.primary)
                        Text("Kênh liên hệ trực tiếp")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(theme.primary)
                    }

                    // Hotlines
                    ForEach(Array(HrpCompanyProfileData.hotlines.enumerated()), id: \.offset) { idx, hotline in
                        let sanitizedTel = hotline.tel.filter { $0.isNumber || $0 == "+" }
                        if let telUrl = URL(string: "tel:\(sanitizedTel)") {
                            Link(destination: telUrl) {
                                contactLinkRow(
                                    icon: "phone.fill",
                                    label: idx == 0 ? "Hotline văn phòng" : "Hotline hỗ trợ tuyển dụng",
                                    value: hotline.display,
                                    theme: theme
                                )
                            }
                        }
                    }

                    // Email
                    if let emailUrl = URL(string: "mailto:\(HrpCompanyProfileData.email)") {
                        Link(destination: emailUrl) {
                            contactLinkRow(
                                icon: "envelope.fill",
                                label: "Email",
                                value: HrpCompanyProfileData.email,
                                theme: theme
                            )
                        }
                    }

                    // Website
                    if let webUrl = URL(string: HrpCompanyProfileData.website) {
                        Link(destination: webUrl) {
                            contactLinkRow(
                                icon: "globe",
                                label: "Website",
                                value: HrpCompanyProfileData.website,
                                theme: theme
                            )
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
            }
            .padding(14)
        }
        .background(theme.background)
    }

    private func contactLinkRow(
        icon: String,
        label: String,
        value: String,
        theme: MiniBiThemePalette
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                    .fill(theme.primaryLight)
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.primary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundColor(SemanticColors.textSecondary)
                Text(value)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Image(systemName: "arrow.up.right.square")
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.primary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
    }
}

// MARK: - Optional UAT Portal URL Configuration Sheet

private struct PublicPortalBaseUrlSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var urlInput: String = ""
    @State private var urlError: String? = nil

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Nhập URL cổng công khai để kiểm thử UAT (để trống hoặc đặt lại để dùng mặc định \(PublicJobsPortalContract.defaultBaseUrl)).")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)

                TextField(PublicJobsPortalContract.defaultBaseUrl, text: $urlInput)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .onChange(of: urlInput) { _ in
                        urlError = nil
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(urlError != nil ? SemanticColors.dangerText : SemanticColors.borderSubtle, lineWidth: urlError != nil ? 1.3 : 0.9)
                    )

                if let urlError {
                    Text(urlError)
                        .font(.caption.weight(.medium))
                        .foregroundColor(SemanticColors.dangerText)
                }

                HStack(spacing: 10) {
                    Button {
                        HapticsManager.selection()
                        viewModel.publicJobsService.setBaseUrlOverride(nil)
                        urlError = nil
                        dismiss()
                        Task { await viewModel.loadPublicJobs(reset: true) }
                    } label: {
                        Text("Dùng mặc định")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.primary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(theme.primaryLight)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())

                    Button {
                        HapticsManager.lightImpact()
                        let cleaned = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        let updated = viewModel.publicJobsService.setBaseUrlOverride(cleaned.isEmpty ? nil : cleaned)
                        if updated {
                            urlError = nil
                            dismiss()
                            Task { await viewModel.loadPublicJobs(reset: true) }
                        } else {
                            HapticsManager.error()
                            urlError = "URL không hợp lệ (chỉ hỗ trợ https:// hoặc http://localhost)."
                        }
                    } label: {
                        Text("Áp dụng")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(theme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .background(theme.background)
            .navigationTitle("URL Cổng Việc Làm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                urlInput = viewModel.publicJobsService.currentBaseUrl()
                urlError = nil
            }
        }
    }
}

// MARK: - Shared State View

private struct PublicPortalStateView: View {
    let iconName: String
    let title: String
    let message: String
    let actionTitle: String?
    let theme: MiniBiThemePalette
    let accessibilityId: String?
    let onAction: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: iconName)
                .font(.system(size: 32, weight: .semibold))
                .foregroundColor(SemanticColors.textMuted)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundColor(SemanticColors.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.caption)
                .foregroundColor(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let onAction {
                let button = Button {
                    HapticsManager.lightImpact()
                    onAction()
                } label: {
                    Text(actionTitle)
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 40)
                        .background(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())

                if let accessibilityId {
                    button.accessibilityIdentifier(accessibilityId)
                } else {
                    button
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
