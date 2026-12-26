import SwiftUI

// MARK: - Universal BI Home Screen (Visual Calm Canvas, Overview Switcher, Quick-Launch, Card 0 & 8 Ranked Cards)

public struct HomeScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Namespace private var overviewSwitcherNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isQuickLaunchPinPickerPresented: Bool = false
    @State private var isQuietSectionExpanded: Bool = false

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    private var canShowOverviewSwitcher: Bool {
        viewModel.homeSummary?.capabilities.hasRecruitmentReportingScope == true
    }

    private var heroFullName: String {
        if let actorName = viewModel.homeSummary?.actor.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
           !actorName.isEmpty {
            return actorName
        }
        if let userFull = viewModel.currentUser?.fullName.trimmingCharacters(in: .whitespacesAndNewlines),
           !userFull.isEmpty {
            return userFull
        }
        let headerName = viewModel.headerUserDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !headerName.isEmpty {
            return headerName
        }
        return viewModel.currentUser?.username ?? "Bạn"
    }

    public var body: some View {
        let theme = viewModel.selectedTheme

        Group {
            if viewModel.isHomeSummaryUnavailable {
                // Rollout Fallback 404: seamlessly render Deep Reporting Dashboard with ZERO error banner
                DeepReportingDashboardContent(viewModel: viewModel)
            } else {
                VStack(spacing: 0) {
                    if canShowOverviewSwitcher {
                        overviewModeSwitcherBar(theme: theme)
                    }

                    if canShowOverviewSwitcher && viewModel.overviewDisplayMode == .deepReporting {
                        DeepReportingDashboardContent(viewModel: viewModel)
                    } else {
                        mySpaceScrollView(theme: theme)
                    }
                }
                .background(SemanticColors.canvasCalm)
            }
        }
        .dismissKeyboardOnTapOutside()
        .onAppear {
            if viewModel.isAuthenticated
                && !viewModel.isHomeSummaryUnavailable
                && viewModel.homeSummary == nil
                && !viewModel.homeLoading {
                Task { await viewModel.loadHomeSummary() }
            }
        }
        .sheet(isPresented: $viewModel.isHrpProfileSheetPresented) {
            HrpProfileReadOnlySheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: $isQuickLaunchPinPickerPresented) {
            HomeQuickLaunchPinPickerSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
    }

    // MARK: - 50/50 Overview Mode Switcher

    private func overviewModeSwitcherBar(theme: MiniBiThemePalette) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                overviewModeSegment(
                    mode: .mySpace,
                    title: HomeLabels.overviewModeHomeLabel,
                    theme: theme,
                    accessibilityId: "home_mode_my_space"
                )
                overviewModeSegment(
                    mode: .deepReporting,
                    title: HomeLabels.overviewModeReportingLabel,
                    theme: theme,
                    accessibilityId: "home_mode_deep_reporting"
                )
            }
            .padding(3)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .fill(SemanticColors.switcherTrackBg)
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.white)

            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)
        }
    }

    private func overviewModeSegment(
        mode: OverviewDisplayMode,
        title: String,
        theme: MiniBiThemePalette,
        accessibilityId: String
    ) -> some View {
        let isSelected = viewModel.overviewDisplayMode == mode
        return Button {
            KeyboardDismissal.dismiss()
            if !isSelected {
                HapticsManager.selection()
            }
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.26, dampingFraction: 0.84)) {
                viewModel.setOverviewDisplayMode(mode)
            }
        } label: {
            Text(title)
                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? SemanticColors.textPrimary : SemanticColors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.86)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.white)
                            .shadow(color: Color.black.opacity(0.06), radius: 2, x: 0, y: 1)
                            .matchedGeometryEffect(id: "home_overview_mode_thumb", in: overviewSwitcherNamespace)
                    } else {
                        Color.clear
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityId)
    }

    // MARK: - My Space Main Canvas ScrollView

    private func mySpaceScrollView(theme: MiniBiThemePalette) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                // 1. Hero directly on Visual Calm canvas
                heroHeaderSection(theme: theme)
                    .padding(.horizontal, 16)
                    .padding(.top, 14)

                // 2. Calm Server Notice (e.g. HTTP 503 dynamic maintenance message or network failure)
                if let errorMessage = viewModel.homeError?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !errorMessage.isEmpty {
                    homeErrorNoticeCard(message: errorMessage, theme: theme)
                        .padding(.horizontal, 16)
                }

                // 3. Loading Skeleton on initial fetch
                if viewModel.homeLoading && viewModel.homeSummary == nil {
                    homeSkeletonPlaceholder
                        .padding(.horizontal, 16)
                } else if let summary = viewModel.homeSummary {
                    // 4. Smart Quick-Launch directly on canvas (NO outer card box)
                    let allowedQuickLaunchCount = HomeQuickLaunchStore.filterZeroLeakEntries(
                        capabilities: summary.capabilities
                    ).count
                    if !viewModel.homeQuickLaunchSlots.isEmpty || allowedQuickLaunchCount > 0 {
                        smartQuickLaunchSection(theme: theme)
                    }

                    // 5. Card 0: Personal Profile Banner (Read-Only Sheet)
                    if let banner = summary.profileBanner {
                        profileBannerCard(banner: banner, theme: theme)
                            .padding(.horizontal, 16)
                    }

                    // 5b. My Assets Summary Card ("Tài sản của tôi" — PR #142 / Migration #386)
                    if let myAssets = summary.myAssetsSummary, myAssets.hasVisibleAssetsOrPending {
                        myAssetsSummaryCard(myAssets: myAssets, theme: theme)
                            .padding(.horizontal, 16)
                    }

                    // 6. Ranked Business Cards (`P0 -> card_bod_0pii -> P1 -> card_attendance_self`)
                    let sections = summary.mobileCardSections()
                    ForEach(sections.primary) { rankedCard in
                        businessCardView(rankedCard: rankedCard, summary: summary, theme: theme)
                            .padding(.horizontal, 16)
                    }

                    // 7. Quiet Collapsed Section ("Không có việc tồn đọng") — never contains attendance_self or bod
                    if !sections.quietCollapsed.isEmpty {
                        quietCollapsedCardsSection(
                            cards: sections.quietCollapsed,
                            summary: summary,
                            theme: theme
                        )
                        .padding(.horizontal, 16)
                    }
                } else if viewModel.homeError == nil {
                    homeEmptyCalmCard(theme: theme)
                        .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
        }
        .background(SemanticColors.canvasCalm)
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.loadHomeSummary(fresh: true)
            }
        }
    }

    // MARK: - Hero on Canvas (Never Truncates Full Name, Borderless Refresh Icon)

    private func heroHeaderSection(theme: MiniBiThemePalette) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Xin chào, \(heroFullName)")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home_hero_greeting")

                switch HomeLabels.resolveHeroSubtitle(banner: viewModel.homeSummary?.profileBanner) {
                case .bio(let bioText):
                    if viewModel.homeSummary?.profileBanner?.readOnly == false {
                        Button {
                            HapticsManager.selection()
                            Task { await viewModel.openHrpProfileSheet(startInEditMode: false) }
                        } label: {
                            Text(bioText)
                                .font(.footnote.weight(.medium))
                                .foregroundColor(SemanticColors.textSecondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home_hero_subtitle")
                    } else {
                        Text(bioText)
                            .font(.footnote.weight(.medium))
                            .foregroundColor(SemanticColors.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("home_hero_subtitle")
                    }
                case .addBioPrompt:
                    Button {
                        HapticsManager.selection()
                        Task { await viewModel.openHrpProfileSheet(startInEditMode: true) }
                    } label: {
                        Text("+ Thêm Bio cá nhân…")
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(theme.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home_hero_add_bio_button")
                case .hidden:
                    EmptyView()
                }
            }

            Spacer(minLength: 8)

            Button {
                KeyboardDismissal.dismiss()
                HapticsManager.lightImpact()
                Task { await viewModel.loadHomeSummary(fresh: true) }
            } label: {
                Group {
                    if viewModel.homeLoading {
                        ProgressView()
                            .scaleEffect(0.85)
                            .tint(theme.primary)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.homeLoading)
            .accessibilityLabel("Làm mới không gian làm việc")
            .accessibilityIdentifier("home_refresh_icon_button")
        }
    }

    // MARK: - Calm Notice & Skeleton

    private func homeErrorNoticeCard(message: String, theme: MiniBiThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.body.weight(.semibold))
                    .foregroundColor(SemanticColors.warningText)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Thông báo hệ thống")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Text(message)
                        .font(.footnote)
                        .foregroundColor(SemanticColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("home_error_server_message")
                }
            }

            HStack {
                Spacer()
                Button {
                    HapticsManager.lightImpact()
                    Task { await viewModel.loadHomeSummary(fresh: true) }
                } label: {
                    Text("Thử lại")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(theme.primary)
                        .frame(minHeight: 36)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    private func myAssetsSummaryCard(myAssets: HomeMyAssetsSummary, theme: MiniBiThemePalette) -> some View {
        let hasUnack = myAssets.unacknowledgedCount > 0
        return Button {
            HapticsManager.selection()
            Task { await viewModel.openMyAssetsSheet() }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "laptopcomputer.and.iphone")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(hasUnack ? SemanticColors.warningText : theme.primary)
                    .frame(width: 36, height: 36)
                    .background(hasUnack ? SemanticColors.warningBg : theme.primaryLight)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Tài sản của tôi")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)

                        if hasUnack {
                            Text("\(myAssets.unacknowledgedCount) chờ ký nhận")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(SemanticColors.warningBg)
                                .foregroundColor(SemanticColors.warningText)
                                .clipShape(Capsule())
                        }
                    }

                    let valueSuffix = myAssets.totalEstimatedValueVnd > 0
                        ? " · \(AssetHoldingsContract.formatEstimatedVnd(myAssets.totalEstimatedValueVnd))"
                        : ""
                    Text("Đang giữ \(myAssets.activeCount) tài sản\(valueSuffix)")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textMuted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeCalmCardSurface()
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                    .stroke(hasUnack ? SemanticColors.warningBorder : Color.clear, lineWidth: hasUnack ? 1.2 : 0)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home_my_assets_summary_card")
    }

    private func homeEmptyCalmCard(theme: MiniBiThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Không gian làm việc chưa có dữ liệu")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(SemanticColors.textPrimary)
            Text("Kéo xuống hoặc chạm biểu tượng làm mới để tải thông tin mới nhất.")
                .font(.footnote)
                .foregroundColor(SemanticColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                HapticsManager.lightImpact()
                Task { await viewModel.loadHomeSummary(fresh: true) }
            } label: {
                Text("Tải dữ liệu")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(theme.primary)
                    .frame(minHeight: 36)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .homeCalmCardSurface()
    }

    private var homeSkeletonPlaceholder: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 12) {
                    Text("Đang tải nhóm công việc ưu tiên")
                        .font(.subheadline.weight(.bold))
                    HStack(spacing: 12) {
                        ForEach(0..<3, id: \.self) { _ in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Chỉ số")
                                    .font(.caption2)
                                Text("12")
                                    .font(.title3.weight(.bold))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Text("Đang đồng bộ danh sách công việc cần xử lý hôm nay")
                        .font(.caption)
                }
                .padding(16)
                .homeCalmCardSurface()
            }
        }
        .redacted(reason: .placeholder)
    }

    // MARK: - Smart Quick-Launch (No Outer Card Frame, Horizontal Scroll, Max 2 Pins / Max 5 Slots)

    private func smartQuickLaunchSection(theme: MiniBiThemePalette) -> some View {
        let pinnedCount = viewModel.homePinnedQuickLaunchIds.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text("Truy cập nhanh")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(SemanticColors.textSecondary)

                Spacer()

                Button {
                    HapticsManager.selection()
                    isQuickLaunchPinPickerPresented = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "pin")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Ghim (\(pinnedCount)/\(HomeQuickLaunchStore.maxPinnedItems))")
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                    }
                    .foregroundColor(theme.primary)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home_quick_launch_pin_button")
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.homeQuickLaunchSlots) { slot in
                        Button {
                            HapticsManager.selection()
                            viewModel.executeHomeQuickLaunch(slot)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: slot.sfSymbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(slot.pinned ? SemanticColors.chipSelectedText : theme.primary)
                                Text(slot.shortLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(slot.pinned ? SemanticColors.chipSelectedText : SemanticColors.textPrimary)
                                    .lineLimit(1)
                                if slot.pinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundColor(SemanticColors.chipSelectedText.opacity(0.85))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(minHeight: 36)
                            .background(
                                Capsule()
                                    .fill(slot.pinned ? SemanticColors.chipSelectedBg : Color.white)
                            )
                            .overlay(
                                Capsule()
                                    .stroke(
                                        slot.pinned ? SemanticColors.chipSelectedBorder : SemanticColors.cardHairline,
                                        lineWidth: slot.pinned ? 1 : 0.5
                                    )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.96))
                        .accessibilityIdentifier("home_ql_chip_\(slot.entryId)")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 1)
            }
        }
    }

    // MARK: - Card 0: Personal Profile Banner (Single Clean Tappable Row)

    private func profileBannerCard(banner: HomeProfileBanner, theme: MiniBiThemePalette) -> some View {
        let titleText: String = {
            if banner.isUnlinked {
                return "Hồ sơ nhân sự · Chưa liên kết"
            }
            if banner.missingCount > 0 {
                return "Hồ sơ nhân sự · Thiếu \(banner.missingCount) mục"
            }
            return "Hồ sơ nhân sự · Đầy đủ"
        }()

        let accentTint: Color = (banner.isUnlinked || banner.missingCount > 0)
            ? SemanticColors.warningText
            : theme.primary

        let iconBg: Color = (banner.isUnlinked || banner.missingCount > 0)
            ? SemanticColors.warningBg
            : SemanticColors.chipSelectedBg

        return Button {
            HapticsManager.selection()
            Task { await viewModel.openHrpProfileSheet() }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(iconBg)
                        .frame(width: 38, height: 38)
                    Image(systemName: "person.text.rectangle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(accentTint)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(titleText)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textPrimary)
                        .lineLimit(1)

                    Text((banner.readOnly || banner.isUnlinked) ? HomeLabels.readOnlyProfileNotice : HomeLabels.selfEditableProfileNotice)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(SemanticColors.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.textMuted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeCalmCardSurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.985))
        .accessibilityIdentifier("home_profile_banner_row")
    }

    // MARK: - Business Card Router

    @ViewBuilder
    private func businessCardView(
        rankedCard: HomeRankedCard,
        summary: HomeSummaryPayload,
        theme: MiniBiThemePalette
    ) -> some View {
        switch rankedCard.id {
        case .cardCrmOperate:
            if let card = summary.cardCrmOperate {
                crmOperateCard(card: card, ranked: rankedCard, capabilities: summary.capabilities, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        case .cardCrmManage:
            if let card = summary.cardCrmManage {
                crmManageCard(card: card, ranked: rankedCard, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        case .cardRecruitOps:
            if let card = summary.cardRecruitOps {
                recruitOpsCard(card: card, ranked: rankedCard, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        case .cardManagerPeople:
            if let card = summary.cardManagerPeople {
                managerPeopleCard(card: card, ranked: rankedCard, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        case .cardAttendanceSelf:
            if let card = summary.cardAttendanceSelf {
                attendanceSelfCard(card: card, ranked: rankedCard, capabilities: summary.capabilities, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        case .cardPartnerFinance:
            if let card = summary.cardPartnerFinance {
                partnerFinanceCard(card: card, ranked: rankedCard, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        case .cardAdmin:
            if let card = summary.cardAdmin {
                adminCard(card: card, ranked: rankedCard, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        case .cardBod0Pii:
            if let card = summary.cardBod0Pii {
                bodExecutiveCard(card: card, ranked: rankedCard, capabilities: summary.capabilities, theme: theme)
            } else {
                degradedPlaceholderCard(ranked: rankedCard)
            }
        }
    }

    // MARK: - Card 1: CRM Operate (`card_crm_operate`)

    private func crmOperateCard(
        card: HomeCardCrmOperate,
        ranked: HomeRankedCard,
        capabilities: HomeCapabilitiesSummary,
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: ranked.id.titleVi,
                badgeText: card.mismatchOrDisputeCount > 0
                    ? "\(card.mismatchOrDisputeCount) lệch / khiếu nại"
                    : (ranked.urgentCount > 0 ? "\(ranked.urgentCount) cần xử lý" : nil),
                badgeIsDanger: card.mismatchOrDisputeCount > 0 || card.overdueCount > 0,
                isDegraded: ranked.status == .degraded,
                actionTitle: "Mở CRM",
                theme: theme
            ) {
                viewModel.crmSelectedSubTab = .profiles
                viewModel.navigateTo(.crm)
            }

            // Borderless 3-column KPIs
            HStack(alignment: .top, spacing: 8) {
                homeNumericKpiColumn(
                    label: "Quá hạn",
                    value: "\(card.overdueCount)",
                    subtitle: card.slaBreachedCount > 0 ? "Quá SLA: \(card.slaBreachedCount)" : nil,
                    valueColor: card.overdueCount > 0 ? SemanticColors.dangerText : SemanticColors.textPrimary
                )
                homeNumericKpiColumn(
                    label: "Hôm nay",
                    value: "\(card.dueTodayCount)",
                    subtitle: "Đang chăm: \(card.totalActiveCount)",
                    valueColor: card.dueTodayCount > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                )
                homeNumericKpiColumn(
                    label: "Lịch hẹn",
                    value: "\(card.todayAppointmentsCount)",
                    subtitle: card.mismatchOrDisputeCount > 0 ? "Lệch: \(card.mismatchOrDisputeCount)" : nil,
                    valueColor: card.todayAppointmentsCount > 0 ? theme.primary : SemanticColors.textPrimary
                )
            }

            if !card.disputeAttentionItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.disputeAttentionItems.prefix(3))) { item in
                        homeHairlineActionRow(
                            title: item.fullName,
                            subtitle: [
                                item.isOpenDispute ? "Khiếu nại đang mở" : "Lệch thông tin đầu vào",
                                item.projectName ?? item.targetProjectName,
                                item.qldaResponseStatusLabelVi
                            ]
                            .compactMap { $0?.isEmpty == false ? $0 : nil }
                            .joined(separator: " · "),
                            pillText: item.isOpenDispute ? "Khiếu nại" : "Cần đối chiếu",
                            pillColor: SemanticColors.dangerText,
                            pillBg: SemanticColors.dangerBg
                        ) {
                            if item.isOpenDispute && (capabilities.canManageCrm || capabilities.canResolveCrmDisputes) {
                                viewModel.crmSelectedSubTab = .manage
                                viewModel.navigateTo(.crm)
                                Task { await viewModel.loadCrmDisputes(page: 1, status: .open) }
                            } else {
                                viewModel.crmSelectedSubTab = .profiles
                                viewModel.navigateTo(.crm)
                                if let cycleId = item.careCycleId, !cycleId.isEmpty {
                                    Task { await viewModel.loadCrmLeadDetail(careCycleId: cycleId) }
                                }
                            }
                        }
                    }
                }
            }

            if !card.items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.items.prefix(5))) { item in
                        VStack(spacing: 0) {
                            homeHairlineDivider
                            HStack(alignment: .center, spacing: 8) {
                                Button {
                                    HapticsManager.selection()
                                    viewModel.crmSelectedSubTab = .profiles
                                    viewModel.navigateTo(.crm)
                                    Task { await viewModel.loadCrmLeadDetail(careCycleId: item.careCycleId) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(item.fullName)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(SemanticColors.textPrimary)
                                                .lineLimit(1)
                                            if let protection = item.protectionLabelVi {
                                                homeTonalStatusTag(
                                                    text: protection,
                                                    textColor: SemanticColors.infoText,
                                                    bgColor: SemanticColors.infoBg
                                                )
                                            }
                                        }
                                        Text(crmOperateItemSubtitle(item))
                                            .font(.caption)
                                            .monospacedDigit()
                                            .foregroundColor(SemanticColors.textSecondary)
                                            .lineLimit(2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                // Borderless Quick-Log trigger setting `viewModel.crmQuickLogTarget`
                                Button {
                                    HapticsManager.selection()
                                    viewModel.crmQuickLogTarget = makeCrmCareCycleItem(from: item)
                                    viewModel.crmSelectedSubTab = .profiles
                                    viewModel.navigateTo(.crm)
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "square.and.pencil")
                                            .font(.system(size: 13, weight: .semibold))
                                        Text("Ghi log")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .foregroundColor(theme.primary)
                                    .frame(minHeight: 44)
                                    .padding(.horizontal, 4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Ghi nhận nhanh cho \(item.fullName)")
                            }
                        }
                    }
                }
            }

            if !card.managedProjectAppointments.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.managedProjectAppointments.prefix(2))) { appt in
                        homeHairlineActionRow(
                            title: appt.fullName,
                            subtitle: [
                                "Hẹn lịch: \(appt.scheduledAtDisplay)",
                                appt.projectName,
                                appt.assignedDisplayName
                            ]
                            .compactMap { $0?.isEmpty == false ? $0 : nil }
                            .joined(separator: " · ")
                        ) {
                            viewModel.crmSelectedSubTab = .profiles
                            viewModel.navigateTo(.crm)
                            Task { await viewModel.loadCrmLeadDetail(careCycleId: appt.careCycleId) }
                        }
                    }
                }
            }

            if !card.inboxItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.inboxItems.prefix(2))) { inbox in
                        let effectiveUnread = viewModel.effectiveCrmInboxUnreadCount(
                            conversationId: inbox.conversationId,
                            serverUnreadCount: inbox.unreadCount,
                            serverTimestamps: [inbox.lastMessageAt, inbox.waitingAgentReplySince]
                        )
                        homeHairlineActionRow(
                            title: inbox.displayTitle,
                            subtitle: inbox.lastMessagePreview ?? "Hội thoại đang chờ phản hồi",
                            pillText: inbox.slaBreached ? "Quá SLA" : (effectiveUnread > 0 ? "\(effectiveUnread) mới" : nil),
                            pillColor: inbox.slaBreached ? SemanticColors.dangerText : theme.primary,
                            pillBg: inbox.slaBreached ? SemanticColors.dangerBg : SemanticColors.chipSelectedBg,
                            trailingActionText: "Trả lời",
                            trailingActionColor: theme.primary
                        ) {
                            viewModel.openNativeCrmInbox(conversationId: inbox.conversationId)
                        }
                    }
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    private func crmOperateItemSubtitle(_ item: HomeCrmOperateItem) -> String {
        var parts: [String] = [item.stageLabelVi]
        if let project = item.targetProjectName?.trimmingCharacters(in: .whitespacesAndNewlines), !project.isEmpty {
            parts.append(project)
        }
        if item.nextActionDueDisplay != "—" {
            parts.append("Hạn: \(item.nextActionDueDisplay)")
        }
        if item.hasNewInboundTouch {
            parts.append("Có phản hồi mới")
        }
        return parts.joined(separator: " · ")
    }

    private func makeCrmCareCycleItem(from item: HomeCrmOperateItem) -> CrmCareCycleItem {
        CrmCareCycleItem(
            careCycleId: item.careCycleId,
            contactId: item.contactId,
            fullName: item.fullName,
            primaryPhone: item.primaryPhone,
            queueState: .assigned,
            stage: CrmStage.fromRaw(item.stage) ?? .contacting,
            assignmentOrigin: CrmAssignmentOrigin.fromRaw(item.assignmentOrigin),
            lastAttemptAt: item.lastContactAt,
            nextActionDueAt: item.nextActionDueAt,
            latestSourceChannel: CrmSourceChannel.fromRaw(item.latestSourceChannel),
            targetProjectId: item.targetProjectId,
            targetProjectName: item.targetProjectName,
            hasNewInboundTouch: item.hasNewInboundTouch,
            stopCareProposedAt: item.stopCareProposedAt,
            version: item.version
        )
    }

    // MARK: - Card 2: CRM Manage (`card_crm_manage`)

    private func crmManageCard(
        card: HomeCardCrmManage,
        ranked: HomeRankedCard,
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: card.resolverOnlyMode ? "Giải quyết khiếu nại CRM" : ranked.id.titleVi,
                badgeText: card.openDisputesCount > 0 ? "\(card.openDisputesCount) khiếu nại mở" : nil,
                badgeIsDanger: card.openDisputesCount > 0 || card.inboxSlaBreachedCount > 0,
                isDegraded: ranked.status == .degraded,
                actionTitle: "Mở quản lý",
                theme: theme
            ) {
                viewModel.crmSelectedSubTab = .manage
                viewModel.navigateTo(.crm)
                Task { await viewModel.loadCrmDisputes(page: 1, status: .open) }
            }

            if card.resolverOnlyMode {
                HStack(alignment: .top, spacing: 8) {
                    homeNumericKpiColumn(
                        label: "Khiếu nại mở",
                        value: "\(card.openDisputesCount)",
                        valueColor: card.openDisputesCount > 0 ? SemanticColors.dangerText : SemanticColors.textPrimary
                    )
                    homeNumericKpiColumn(
                        label: "Chờ đối soát",
                        value: "\(card.pendingReconcileCount)",
                        valueColor: card.pendingReconcileCount > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                    )
                    homeNumericKpiColumn(
                        label: "Phạm vi",
                        value: "Xử lý",
                        subtitle: "Khiếu nại CRM",
                        isStatusText: true,
                        valueColor: SemanticColors.textPrimary
                    )
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    homeNumericKpiColumn(
                        label: "Kho chung",
                        value: "\(card.commonPoolQueued)",
                        subtitle: card.vendorQueuedAvailable > 0 ? "Nguồn đối tác: \(card.vendorQueuedAvailable)" : nil
                    )
                    homeNumericKpiColumn(
                        label: "Khiếu nại mở",
                        value: "\(card.openDisputesCount)",
                        subtitle: card.pendingReconcileCount > 0 ? "Đối soát: \(card.pendingReconcileCount)" : nil,
                        valueColor: card.openDisputesCount > 0 ? SemanticColors.dangerText : SemanticColors.textPrimary
                    )
                    homeNumericKpiColumn(
                        label: "Hộp thư quá SLA",
                        value: "\(card.inboxSlaBreachedCount)",
                        subtitle: card.inboxNeedsAssignmentCount > 0 ? "Chưa gán: \(card.inboxNeedsAssignmentCount)" : nil,
                        valueColor: card.inboxSlaBreachedCount > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                    )
                }

                if card.stopCareProposedCount > 0 {
                    Text("Đề xuất dừng chăm sóc chờ duyệt: \(card.stopCareProposedCount)")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textSecondary)
                }
            }

            if !card.openDisputeItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.openDisputeItems.prefix(4))) { dispute in
                        homeHairlineActionRow(
                            title: dispute.fullName,
                            subtitle: [
                                dispute.projectName,
                                dispute.claimantDisplayName.isEmpty ? nil : "Đề nghị: \(dispute.claimantDisplayName)",
                                dispute.qldaResponseStatusLabelVi
                            ]
                            .compactMap { $0?.isEmpty == false ? $0 : nil }
                            .joined(separator: " · "),
                            pillText: "Khiếu nại",
                            pillColor: SemanticColors.dangerText,
                            pillBg: SemanticColors.dangerBg
                        ) {
                            viewModel.crmSelectedSubTab = .manage
                            viewModel.navigateTo(.crm)
                            Task { await viewModel.loadCrmDisputes(page: 1, status: .open) }
                        }
                    }
                }
            }

            if !card.resolverOnlyMode && !card.reconcileItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.reconcileItems.prefix(2))) { rec in
                        homeHairlineActionRow(
                            title: rec.fullName,
                            subtitle: [
                                "Chờ đối soát chuyển đổi",
                                rec.targetProjectName
                            ]
                            .compactMap { $0?.isEmpty == false ? $0 : nil }
                            .joined(separator: " · ")
                        ) {
                            viewModel.crmSelectedSubTab = .manage
                            viewModel.navigateTo(.crm)
                        }
                    }
                }
            }

            if !card.resolverOnlyMode && !card.unassignedInboxItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.unassignedInboxItems.prefix(2))) { inbox in
                        homeHairlineActionRow(
                            title: inbox.contactFullName ?? inbox.externalDisplayName ?? "Hội thoại chưa phân công",
                            subtitle: inbox.slaBreached ? "Đã vượt thời gian phản hồi" : "Hội thoại chờ phân công",
                            pillText: inbox.slaBreached ? "Quá SLA" : nil,
                            pillColor: SemanticColors.dangerText,
                            pillBg: SemanticColors.dangerBg,
                            trailingActionText: "Phân công",
                            trailingActionColor: theme.primary
                        ) {
                            viewModel.openNativeCrmInbox(
                                conversationId: inbox.conversationId,
                                preferredBucket: .needsAssignment
                            )
                        }
                    }
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    // MARK: - Card 3: Recruitment & Project Ops (`card_recruit_ops`)

    private func recruitOpsCard(
        card: HomeCardRecruitOps,
        ranked: HomeRankedCard,
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: ranked.id.titleVi,
                badgeText: ranked.urgentCount > 0 ? "\(ranked.urgentCount) cần xử lý" : nil,
                badgeIsDanger: card.transferUnreadCount > 0 || (card.crmPendingHandoffs?.qldaDisputesCount ?? 0) > 0,
                isDegraded: ranked.status == .degraded,
                actionTitle: "Danh sách NLĐ",
                theme: theme
            ) {
                viewModel.navigateTo(.workers)
            }

            HStack(alignment: .top, spacing: 8) {
                homeNumericKpiColumn(
                    label: "Tuyển tháng",
                    value: "\(card.myHiredMonthCount)",
                    subtitle: "Tuần: \(card.myHiredWeekCount)"
                )
                homeNumericKpiColumn(
                    label: "Chờ xác nhận",
                    value: "\(card.pendingConfirmationCount)",
                    subtitle: card.transferUnreadCount > 0 ? "Thông báo: \(card.transferUnreadCount)" : nil,
                    valueColor: card.pendingConfirmationCount > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                )
                homeNumericKpiColumn(
                    label: "Rà soát CCCD",
                    value: "\(card.cccdNeedsReviewCount)",
                    subtitle: card.openPostsCount > 0 ? "Tin mở: \(card.openPostsCount)" : nil,
                    valueColor: card.cccdNeedsReviewCount > 0 ? SemanticColors.dangerText : SemanticColors.textPrimary
                )
            }

            // Pending items (Temporary Loan strictly opens TemporaryLoanDecisionSheet via handleHomeRecruitPendingItemTap)
            if !card.pendingItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.pendingItems.prefix(5))) { item in
                        homeHairlineActionRow(
                            title: item.workerName,
                            subtitle: recruitPendingItemSubtitle(item),
                            pillText: item.issueLabelVi,
                            pillColor: item.isTemporaryLoanNotification
                                ? SemanticColors.infoText
                                : (item.isTransferNotification ? SemanticColors.dangerText : SemanticColors.warningText),
                            pillBg: item.isTemporaryLoanNotification
                                ? SemanticColors.infoBg
                                : (item.isTransferNotification ? SemanticColors.dangerBg : SemanticColors.warningBg)
                        ) {
                            Task { await viewModel.handleHomeRecruitPendingItemTap(item) }
                        }
                    }
                }
            }

            // CRM Pending Handoffs & QLDA Disputes
            if let handoffs = card.crmPendingHandoffs,
               handoffs.actionableTotalCount > 0 || !handoffs.items.isEmpty || !handoffs.qldaDisputes.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    homeHairlineDivider
                    HStack(alignment: .center) {
                        Text("Bàn giao CRM & Khiếu nại dự án (\(handoffs.actionableTotalCount))")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundColor(SemanticColors.textSecondary)
                        Spacer()
                        Button {
                            HapticsManager.selection()
                            viewModel.isCrmHandoffsSheetPresented = true
                            Task {
                                await viewModel.loadCrmHandoffs()
                                await viewModel.loadCrmDisputes(page: 1, status: .open)
                            }
                        } label: {
                            Text("Xem tất cả")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.primary)
                                .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 2)

                    ForEach(Array(handoffs.items.prefix(3))) { handoff in
                        homeHairlineActionRow(
                            title: handoff.fullName,
                            subtitle: [
                                handoff.targetProjectName.isEmpty ? nil : "Dự án: \(handoff.targetProjectName)",
                                handoff.advisorDisplayName.isEmpty ? nil : "Tư vấn: \(handoff.advisorDisplayName)",
                                handoff.createdAtDisplay == "—" ? nil : handoff.createdAtDisplay
                            ]
                            .compactMap { $0 }
                            .joined(separator: " · "),
                            trailingActionText: "Tiếp nhận",
                            trailingActionColor: theme.primary
                        ) {
                            viewModel.acceptHomeCrmHandoffToDirectEntry(handoff)
                        }
                    }

                    ForEach(Array(handoffs.qldaDisputes.prefix(3))) { dispute in
                        homeHairlineActionRow(
                            title: dispute.displayWorkerName,
                            subtitle: [
                                dispute.projectName.isEmpty ? nil : dispute.projectName,
                                dispute.claimantDisplayName.isEmpty ? nil : "Đề nghị: \(dispute.claimantDisplayName)",
                                dispute.firstWorkDateDisplay == "—" ? nil : "Ngày vào: \(dispute.firstWorkDateDisplay)"
                            ]
                            .compactMap { $0 }
                            .joined(separator: " · "),
                            pillText: "Phản hồi QLDA",
                            pillColor: SemanticColors.dangerText,
                            pillBg: SemanticColors.dangerBg
                        ) {
                            viewModel.isCrmHandoffsSheetPresented = true
                            Task {
                                await viewModel.loadCrmHandoffs()
                                await viewModel.loadCrmDisputes(page: 1, status: .open)
                            }
                        }
                    }
                }
            }

            // QLDA Salary Advance attention
            if let sa = card.qldaSalaryAdvanceAttention, sa.totalAttentionCount > 0 {
                homeHairlineActionRow(
                    title: "Ứng lương NLĐ cần xử lý (\(sa.totalAttentionCount))",
                    subtitle: "Thiếu thông tin: \(sa.needsInfoCount) · Chụp lại: \(sa.retakeRequiredCount) · Chờ tải chứng từ: \(sa.notUploadedCount)"
                ) {
                    if !viewModel.visibleWorkerTabs.isEmpty {
                        viewModel.navigateTo(.workers)
                    }
                    Task { await viewModel.openSalaryAdvanceSheet() }
                }
            }

            // Worker attendance anomalies
            if let anomalies = card.workerAttendanceAnomalies, anomalies.openCount > 0 {
                homeHairlineActionRow(
                    title: "Bất thường chấm công NLĐ (\(anomalies.openCount))",
                    subtitle: "Thiếu giờ ra: \(anomalies.missingCheckoutCount) · Đổi dự án giữa ca: \(anomalies.projectChangedMidShiftCount)"
                ) {
                    viewModel.openWebPath("/attendance/workers")
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    private func recruitPendingItemSubtitle(_ item: HomeRecruitOpsPendingItem) -> String {
        var parts: [String] = []
        let src = (item.sourceProjectName ?? item.projectName)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let dst = item.targetProjectName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !src.isEmpty && !dst.isEmpty && src != dst {
            parts.append("\(src) → \(dst)")
        } else if !dst.isEmpty {
            parts.append(dst)
        } else if !src.isEmpty {
            parts.append(src)
        }
        if item.firstWorkDateDisplay != "—" {
            parts.append("Ngày vào: \(item.firstWorkDateDisplay)")
        }
        return parts.isEmpty ? "Chạm để xem và xử lý" : parts.joined(separator: " · ")
    }

    // MARK: - Card 4: Manager People (`card_manager_people`)

    private func managerPeopleCard(
        card: HomeCardManagerPeople,
        ranked: HomeRankedCard,
        theme: MiniBiThemePalette
    ) -> some View {
        let headerActionTitle: String = {
            if card.canApproveLeave { return "Duyệt phép" }
            if card.canReviewWorkReports { return "Duyệt báo cáo" }
            return "Chấm công"
        }()

        return VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: ranked.id.titleVi,
                badgeText: ranked.urgentCount > 0 ? "\(ranked.urgentCount) chờ duyệt" : nil,
                badgeIsDanger: false,
                isDegraded: ranked.status == .degraded,
                actionTitle: headerActionTitle,
                theme: theme
            ) {
                if card.canApproveLeave {
                    viewModel.navigateTo(.attendance)
                    viewModel.selectAttendanceTab(.leaveApproval)
                } else if card.canReviewWorkReports {
                    viewModel.selectedWorkReportsSubTab = .reviewQueue
                    viewModel.navigateTo(.workReports)
                } else {
                    viewModel.navigateTo(.attendance)
                }
            }

            HStack(alignment: .top, spacing: 8) {
                homeNumericKpiColumn(
                    label: "Đơn phép",
                    value: "\(card.leavePendingCount)",
                    valueColor: card.leavePendingCount > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                )
                homeNumericKpiColumn(
                    label: "Giải trình",
                    value: "\(card.explanationPendingCount)",
                    valueColor: card.explanationPendingCount > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                )
                homeNumericKpiColumn(
                    label: "Báo cáo chờ",
                    value: "\(card.workReportPendingCount)",
                    valueColor: card.workReportPendingCount > 0 ? theme.primary : SemanticColors.textPrimary
                )
            }

            if let todayAtt = card.todayAttendance {
                homeHairlineActionRow(
                    title: "Chấm công tổ/phòng (\(todayAtt.businessDateDisplay))",
                    subtitle: "\(todayAtt.checkedInEmployeesCount) nhân sự đã chấm công · \(todayAtt.approvedLeaveTodayCount) nghỉ phép"
                ) {
                    if card.canViewAttendanceReport {
                        viewModel.openWebPath("/admin/attendance")
                    } else {
                        viewModel.navigateTo(.attendance)
                    }
                }
            }

            if !card.leavePendingItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.leavePendingItems.prefix(3))) { item in
                        homeHairlineActionRow(
                            title: item.employeeName,
                            subtitle: "Xin nghỉ \(item.requestedDaysDisplay) ngày (\(item.startDateDisplay) – \(item.endDateDisplay))",
                            pillText: "Đơn phép",
                            pillColor: SemanticColors.warningText,
                            pillBg: SemanticColors.warningBg
                        ) {
                            viewModel.navigateTo(.attendance)
                            viewModel.selectAttendanceTab(.leaveApproval)
                        }
                    }
                }
            }

            if !card.explanationPendingItems.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.explanationPendingItems.prefix(3))) { item in
                        homeHairlineActionRow(
                            title: item.employeeName,
                            subtitle: "Giải trình ngày \(item.businessDateDisplay) · \(item.slotLabel.isEmpty ? item.targetTime : item.slotLabel)",
                            pillText: "Giải trình",
                            pillColor: SemanticColors.infoText,
                            pillBg: SemanticColors.infoBg
                        ) {
                            viewModel.navigateTo(.attendance)
                            viewModel.selectAttendanceTab(.explanationApproval)
                        }
                    }
                }
            }

            // Work Reports formatted strictly dd/MM/yyyy (`item.periodKeyDisplay`), grouped cleanly
            if !card.workReportPendingItems.isEmpty || card.workReportPendingCount > 0 {
                VStack(spacing: 0) {
                    ForEach(Array(card.workReportPendingItems.prefix(3))) { report in
                        homeHairlineActionRow(
                            title: "\(report.assigneeName) · \(report.templateName)",
                            subtitle: [
                                "Kỳ ngày \(report.periodKeyDisplay)",
                                report.teamName
                            ]
                            .compactMap { $0?.isEmpty == false ? $0 : nil }
                            .joined(separator: " · "),
                            pillText: report.isLate ? "Trễ hạn" : nil,
                            pillColor: SemanticColors.dangerText,
                            pillBg: SemanticColors.dangerBg
                        ) {
                            viewModel.selectedWorkReportsSubTab = .reviewQueue
                            viewModel.navigateTo(.workReports)
                        }
                    }

                    if card.workReportPendingCount > 0 {
                        homeHairlineActionRow(
                            title: "Xem tất cả báo cáo (\(card.workReportPendingCount))",
                            subtitle: "Mở hàng đợi duyệt báo cáo công việc",
                            titleColor: theme.primary
                        ) {
                            viewModel.selectedWorkReportsSubTab = .reviewQueue
                            viewModel.navigateTo(.workReports)
                        }
                    }
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    // MARK: - Card 5: Attendance & Personal Self (`card_attendance_self`) — ALWAYS Primary

    private func attendanceSelfCard(
        card: HomeCardAttendanceSelf,
        ranked: HomeRankedCard,
        capabilities: HomeCapabilitiesSummary,
        theme: MiniBiThemePalette
    ) -> some View {
        let checkinStatusText = card.todayCheckin.checkedIn ? "Đã chấm công" : "Chưa chấm công"
        let checkinStatusSub: String = card.todayCheckin.checkedIn
            ? "\(card.todayCheckin.checkinCount) lượt hôm nay"
            : card.todayDisplay

        return VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: ranked.id.titleVi,
                badgeText: card.myWorkReports.overdueCount > 0 ? "\(card.myWorkReports.overdueCount) quá hạn" : nil,
                badgeIsDanger: card.myWorkReports.overdueCount > 0,
                isDegraded: ranked.status == .degraded,
                actionTitle: "Công & Phép",
                theme: theme
            ) {
                viewModel.navigateTo(.attendance)
                viewModel.selectAttendanceTab(.checkIn)
            }

            // Borderless 3-column KPIs — 13.5pt Bold lineLimit(2) for status text so "Chưa chấm công" NEVER clips at 390pt
            HStack(alignment: .top, spacing: 8) {
                homeNumericKpiColumn(
                    label: "Hôm nay",
                    value: checkinStatusText,
                    subtitle: checkinStatusSub,
                    isStatusText: true,
                    valueColor: card.todayCheckin.checkedIn ? SemanticColors.successText : SemanticColors.warningText
                )
                homeNumericKpiColumn(
                    label: "Công tháng",
                    value: "\(card.monthAttendance.checkedInDays) ngày",
                    subtitle: "\(card.monthAttendance.totalCheckins) lượt chấm"
                )
                homeNumericKpiColumn(
                    label: "Phép còn",
                    value: card.leave.profileConfigured ? "\(card.leave.availableDaysDisplay) ngày" : "—",
                    subtitle: card.leave.pendingRequestsCount > 0
                        ? "\(card.leave.pendingRequestsCount) đơn chờ"
                        : HomeLabels.employmentStatusLabel(card.leave.employmentStatus)
                )
            }

            // Full-row clickable navigation rows with 0.5pt hairline + chevron (ZERO boxed buttons!)
            VStack(spacing: 0) {
                homeHairlineActionRow(
                    title: "Chấm công hôm nay",
                    subtitle: card.todayCheckin.checkedIn
                        ? "Lượt đầu lúc \(card.todayCheckin.firstCheckinDisplay) · \(card.todayCheckin.checkinCount) lượt"
                        : "Chạm để mở màn hình chấm công GPS"
                ) {
                    viewModel.navigateTo(.attendance)
                    viewModel.selectAttendanceTab(.checkIn)
                }

                if capabilities.canAccessLeave || card.leave.profileConfigured {
                    homeHairlineActionRow(
                        title: "Nghỉ phép của tôi",
                        subtitle: card.leave.pendingRequestsCount > 0
                            ? "Khả dụng \(card.leave.availableDaysDisplay) ngày · \(card.leave.pendingRequestsCount) đơn đang chờ duyệt"
                            : "Khả dụng \(card.leave.availableDaysDisplay) ngày"
                    ) {
                        viewModel.navigateTo(.attendance)
                        viewModel.selectAttendanceTab(.leaveRequest)
                    }
                }

                if capabilities.canAccessLeave
                    || card.myExplanations.pendingCount > 0
                    || card.myExplanations.todayEligibleMissingOrLateCount > 0 {
                    let expSub: String = {
                        if card.myExplanations.pendingCount > 0 {
                            return "\(card.myExplanations.pendingCount) đơn giải trình đang chờ duyệt"
                        }
                        if card.myExplanations.todayEligibleMissingOrLateCount > 0 {
                            return "\(card.myExplanations.todayEligibleMissingOrLateCount) mốc công hôm nay cần giải trình"
                        }
                        return "Xem và gửi giải trình chấm công"
                    }()
                    homeHairlineActionRow(
                        title: "Giải trình công",
                        subtitle: expSub
                    ) {
                        viewModel.navigateTo(.attendance)
                        viewModel.selectAttendanceTab(.explanation)
                    }
                }

                if card.myWorkReports.hasObligations || !card.myWorkReports.items.isEmpty {
                    let wrSub: String = {
                        if card.myWorkReports.overdueCount > 0 {
                            return "\(card.myWorkReports.overdueCount) báo cáo quá hạn · \(card.myWorkReports.activeCount) cần nộp"
                        }
                        if card.myWorkReports.rejectedCount > 0 {
                            return "\(card.myWorkReports.rejectedCount) báo cáo cần chỉnh sửa lại"
                        }
                        return "\(card.myWorkReports.activeCount) báo cáo cần hoàn thành"
                    }()
                    homeHairlineActionRow(
                        title: "Báo cáo công việc của tôi",
                        subtitle: wrSub,
                        pillText: card.myWorkReports.overdueCount > 0 ? "Quá hạn" : nil,
                        pillColor: SemanticColors.dangerText,
                        pillBg: SemanticColors.dangerBg
                    ) {
                        viewModel.selectedWorkReportsSubTab = .actionable
                        viewModel.navigateTo(.workReports)
                    }

                    ForEach(Array(card.myWorkReports.items.prefix(2))) { item in
                        homeHairlineActionRow(
                            title: item.templateName,
                            subtitle: "Kỳ \(item.periodKeyDisplay) · Hạn \(item.dueDateDisplay) · \(item.submissionStateLabelVi)",
                            pillText: item.isOverdue ? "Trễ hạn" : nil,
                            pillColor: SemanticColors.dangerText,
                            pillBg: SemanticColors.dangerBg
                        ) {
                            viewModel.selectedWorkReportsSubTab = .actionable
                            viewModel.navigateTo(.workReports)
                        }
                    }
                }

                homeHairlineActionRow(
                    title: "Bản tin HRPartner",
                    subtitle: card.bulletins.unreadCount > 0
                        ? "\(card.bulletins.unreadCount) bản tin chưa đọc"
                        : "Xem thông báo và chính sách nội bộ",
                    pillText: card.bulletins.unreadCount > 0 ? "\(card.bulletins.unreadCount) mới" : nil,
                    pillColor: theme.primary,
                    pillBg: SemanticColors.chipSelectedBg
                ) {
                    viewModel.selectedBulletinDetailId = nil
                    viewModel.isBulletinSheetPresented = true
                }

                ForEach(Array(card.bulletins.items.prefix(2))) { bulletin in
                    homeHairlineActionRow(
                        title: bulletin.title,
                        subtitle: "Ngày đăng: \(bulletin.publishedAtDisplay)",
                        pillText: bulletin.isUnread ? "Mới" : nil,
                        pillColor: theme.primary,
                        pillBg: SemanticColors.chipSelectedBg
                    ) {
                        viewModel.selectedBulletinDetailId = bulletin.bulletinId
                        viewModel.isBulletinSheetPresented = true
                    }
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    // MARK: - Card 6: Partner Finance (`card_partner_finance`) — Summary Only + SFSafariViewController

    private func partnerFinanceCard(
        card: HomeCardPartnerFinance,
        ranked: HomeRankedCard,
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: ranked.id.titleVi,
                badgeText: (card.vendorFinance?.overdueEntryCount ?? 0) > 0
                    ? "\(card.vendorFinance?.overdueEntryCount ?? 0) quá hạn"
                    : nil,
                badgeIsDanger: (card.vendorFinance?.overdueEntryCount ?? 0) > 0,
                isDegraded: ranked.status == .degraded,
                actionTitle: card.canViewVendorFinance ? HomeLabels.openOnWebAction : "Mở ứng lương",
                theme: theme
            ) {
                if card.canViewVendorFinance {
                    viewModel.openWebPath(HomeCardPartnerFinance.webVendorFinancePath)
                } else {
                    if !viewModel.visibleWorkerTabs.isEmpty {
                        viewModel.navigateTo(.workers)
                    }
                    Task { await viewModel.openSalaryAdvanceSheet() }
                }
            }

            if card.canViewVendorFinance, let vf = card.vendorFinance {
                HStack(alignment: .top, spacing: 8) {
                    homeNumericKpiColumn(
                        label: "Quá hạn trả",
                        value: HomeLabels.formatVnd(vf.overduePayableMinor),
                        subtitle: "\(vf.overdueEntryCount) khoản",
                        isStatusText: true,
                        valueColor: vf.overduePayableMinor > 0 ? SemanticColors.dangerText : SemanticColors.textPrimary
                    )
                    homeNumericKpiColumn(
                        label: "Đến hạn hôm nay",
                        value: HomeLabels.formatVnd(vf.dueTodayPayableMinor),
                        subtitle: "\(vf.dueTodayEntryCount) khoản",
                        isStatusText: true,
                        valueColor: vf.dueTodayPayableMinor > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                    )
                    homeNumericKpiColumn(
                        label: "Đối tác quá hạn",
                        value: "\(vf.partnersWithOverdueCount)",
                        subtitle: card.canViewSharedAdvance ? "Tạm ứng: \(HomeLabels.formatVnd(vf.sharedAdvanceBalanceMinor))" : nil
                    )
                }

                if !vf.hotSubledgers.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(vf.hotSubledgers.prefix(3))) { item in
                            let displayAmount = item.overduePayableMinor > 0
                                ? item.overduePayableMinor
                                : item.currentBalanceMinor
                            homeHairlineActionRow(
                                title: item.partnerDisplayName,
                                subtitle: [
                                    item.projectDisplayName,
                                    item.contractTypeLabelVi,
                                    HomeLabels.formatVnd(displayAmount)
                                ]
                                .compactMap { $0?.isEmpty == false ? $0 : nil }
                                .joined(separator: " · ")
                            ) {
                                viewModel.openWebPath(HomeCardPartnerFinance.webVendorFinancePath)
                            }
                        }
                    }
                }
            }

            if let sa = card.salaryAdvanceAccountant {
                homeHairlineActionRow(
                    title: "Ứng lương NLĐ (Kế toán)",
                    subtitle: "Đang mở: \(sa.openCount) (\(HomeLabels.formatVnd(sa.openAmountVnd))) · Chờ đối chiếu: \(sa.pendingReviewCount)"
                ) {
                    if !viewModel.visibleWorkerTabs.isEmpty {
                        viewModel.navigateTo(.workers)
                    }
                    Task { await viewModel.openSalaryAdvanceSheet() }
                }
            }

            if card.canViewVendorFinance {
                homeHairlineActionRow(
                    title: "Báo cáo công nợ đối tác",
                    subtitle: "Xem chi tiết và đối chiếu trên giao diện Web"
                ) {
                    viewModel.openWebPath(HomeCardPartnerFinance.webFinanceReportsPath)
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    // MARK: - Card 7: System Administration (`card_admin`) — Summary Counts + SFSafariViewController

    private func adminCard(
        card: HomeCardAdmin,
        ranked: HomeRankedCard,
        theme: MiniBiThemePalette
    ) -> some View {
        let totalReviewAttention = card.openReviewHoldsCount + card.cccdNeedsReviewCount

        return VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: ranked.id.titleVi,
                badgeText: card.maintenance.hasAnyMaintenanceActive ? "Đang bảo trì" : nil,
                badgeIsDanger: card.maintenance.hasAnyMaintenanceActive,
                isDegraded: ranked.status == .degraded,
                actionTitle: HomeLabels.openOnWebAction,
                theme: theme
            ) {
                viewModel.openWebPath(HomeCardAdmin.webAdminPersonsPath)
            }

            if card.maintenance.hasAnyMaintenanceActive {
                let statusParts: [String] = [
                    card.maintenance.biEnabled ? "Hệ thống BI đang bật bảo trì" : nil,
                    card.maintenance.portalEnabled ? "Cổng ngoài đang bật bảo trì" : nil
                ].compactMap { $0 }
                let detailMsg = !card.maintenance.biMessage.isEmpty
                    ? card.maintenance.biMessage
                    : card.maintenance.portalMessage
                VStack(alignment: .leading, spacing: 3) {
                    Text(statusParts.joined(separator: " · "))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.warningText)
                    if !detailMsg.isEmpty {
                        Text(detailMsg)
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
            }

            HStack(alignment: .top, spacing: 8) {
                homeNumericKpiColumn(
                    label: "Tài khoản mở",
                    value: "\(card.activeUsersCount)",
                    subtitle: "Tổng: \(card.totalUsersCount)"
                )
                homeNumericKpiColumn(
                    label: "Nhân sự",
                    value: "\(card.activePersonsCount)",
                    subtitle: card.unlinkedActiveUsersCount > 0 ? "Chưa gắn: \(card.unlinkedActiveUsersCount)" : nil
                )
                homeNumericKpiColumn(
                    label: "Cần rà soát",
                    value: "\(totalReviewAttention)",
                    subtitle: "CCCD: \(card.cccdNeedsReviewCount)",
                    valueColor: totalReviewAttention > 0 ? SemanticColors.warningText : SemanticColors.textPrimary
                )
            }

            VStack(spacing: 0) {
                homeHairlineActionRow(
                    title: "Nhân sự & Tài khoản",
                    subtitle: "Quản lý danh sách nhân sự nội bộ trên Web"
                ) {
                    viewModel.openWebPath(HomeCardAdmin.webAdminPersonsPath)
                }
                homeHairlineActionRow(
                    title: "Nhóm quyền truy cập",
                    subtitle: "Phân quyền vai trò và nhóm chức năng trên Web"
                ) {
                    viewModel.openWebPath(HomeCardAdmin.webAdminGroupsPath)
                }
                homeHairlineActionRow(
                    title: "Cấu hình bảo trì hệ thống",
                    subtitle: card.maintenance.hasAnyMaintenanceActive ? "Đang bật chế độ bảo trì" : "Hệ thống vận hành bình thường"
                ) {
                    viewModel.openWebPath(HomeCardAdmin.webAdminMaintenancePath)
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    // MARK: - Card 8: Executive Overview (`card_bod_0pii`) — Strictly Aggregate Metrics

    private func bodExecutiveCard(
        card: HomeCardBod0Pii,
        ranked: HomeRankedCard,
        capabilities: HomeCapabilitiesSummary,
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            homeCardHeader(
                title: HomeBusinessCardId.cardBod0Pii.titleVi,
                badgeText: nil,
                badgeIsDanger: false,
                isDegraded: ranked.status == .degraded,
                actionTitle: capabilities.hasRecruitmentReportingScope ? HomeLabels.overviewModeReportingLabel : nil,
                theme: theme
            ) {
                viewModel.setOverviewDisplayMode(.deepReporting)
            }

            if let wf = card.workforce3Channels {
                HStack(alignment: .top, spacing: 8) {
                    homeNumericKpiColumn(
                        label: "Đang làm",
                        value: "\(wf.workingOnCount)",
                        subtitle: "Chờ việc: \(wf.waitingPendingCount)",
                        valueColor: SemanticColors.successText
                    )
                    homeNumericKpiColumn(
                        label: "Tuyển 30 ngày",
                        value: "\(wf.hired30dTotal)",
                        subtitle: "Đã nghỉ: \(wf.offTotalCount)",
                        valueColor: theme.primary
                    )
                    homeNumericKpiColumn(
                        label: "Giữ chân 7 ngày",
                        value: wf.d7RetentionPct.map { String(format: "%.1f%%", $0) } ?? "—",
                        subtitle: "Toàn công ty"
                    )
                }

                if !wf.channels.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(wf.channels) { channel in
                            VStack(spacing: 0) {
                                homeHairlineDivider
                                HStack(alignment: .center, spacing: 8) {
                                    Text(channel.labelVi)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundColor(SemanticColors.textPrimary)
                                    Spacer()
                                    Text("Đang làm: \(channel.workingOn) · 30 ngày: \(channel.hired30d)")
                                        .font(.caption.weight(.medium))
                                        .monospacedDigit()
                                        .foregroundColor(SemanticColors.textSecondary)
                                }
                                .padding(.vertical, 9)
                            }
                        }
                    }
                }
            }

            if let crm = card.crm30dAndOmnichannel {
                VStack(alignment: .leading, spacing: 4) {
                    homeHairlineDivider
                    Text("Chăm sóc ứng viên 30 ngày")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                        .padding(.top, 8)
                    Text("Tổng hồ sơ: \(crm.totalCycles30d) · Chuyển đổi: \(crm.converted30d) (\(String(format: "%.1f%%", crm.conversionRatePct)))")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textPrimary)
                    Text("Hội thoại: \(crm.omnichannel.totalConversations30d) (Zalo \(crm.omnichannel.zaloConversations30d) · FB \(crm.omnichannel.facebookConversations30d)) · Quá SLA: \(crm.omnichannel.slaBreachedOpenCount)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textSecondary)
                }
            }

            if let sa = card.salaryAdvanceSupervisory {
                homeHairlineActionRow(
                    title: "Giám sát ứng lương tháng",
                    subtitle: "Đã duyệt: \(HomeLabels.formatVnd(sa.approvedMonthAmountVnd)) · Đang mở: \(sa.openCount) · Chờ đối chiếu: \(sa.pendingReviewCount)"
                ) {
                    if !viewModel.visibleWorkerTabs.isEmpty {
                        viewModel.navigateTo(.workers)
                    }
                    Task { await viewModel.openSalaryAdvanceSheet(preferredQueue: "SUPERVISORY") }
                }
            }

            if let vf = card.vendorFinanceOverdue {
                VStack(alignment: .leading, spacing: 4) {
                    homeHairlineDivider
                    Text("Công nợ đối tác quá hạn")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                        .padding(.top, 8)
                    Text("\(HomeLabels.formatVnd(vf.totalOverduePayableMinor)) · \(vf.partnersWithOverdueCount) đối tác · \(vf.overdueEntryCount) khoản")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(vf.totalOverduePayableMinor > 0 ? SemanticColors.dangerText : SemanticColors.textPrimary)
                }
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    // MARK: - Quiet Collapsed Section ("Không có việc tồn đọng")

    private func quietCollapsedCardsSection(
        cards: [HomeRankedCard],
        summary: HomeSummaryPayload,
        theme: MiniBiThemePalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                HapticsManager.selection()
                withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.28, dampingFraction: 0.84)) {
                    isQuietSectionExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Text("\(HomeLabels.quietSectionHeading) (\(cards.count))")
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer()
                    Image(systemName: isQuietSectionExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .homeCalmCardSurface()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home_quiet_section_toggle")

            if isQuietSectionExpanded {
                ForEach(cards) { rankedCard in
                    businessCardView(rankedCard: rankedCard, summary: summary, theme: theme)
                }
            }
        }
    }

    private func degradedPlaceholderCard(ranked: HomeRankedCard) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ranked.id.titleVi)
                .font(.subheadline.weight(.bold))
                .foregroundColor(SemanticColors.textPrimary)
            Text("Dữ liệu mục này tạm thời gián đoạn. Kéo xuống để tải lại.")
                .font(.footnote)
                .foregroundColor(SemanticColors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .homeCalmCardSurface()
    }

    // MARK: - Visual Calm Building Blocks

    private var homeHairlineDivider: some View {
        Rectangle()
            .fill(SemanticColors.cardHairline)
            .frame(height: 0.5)
    }

    private func homeCardHeader(
        title: String,
        badgeText: String?,
        badgeIsDanger: Bool,
        isDegraded: Bool,
        actionTitle: String?,
        theme: MiniBiThemePalette,
        action: (() -> Void)? = nil
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .lineLimit(2)

                    if let badgeText, !badgeText.isEmpty {
                        homeTonalStatusTag(
                            text: badgeText,
                            textColor: badgeIsDanger ? SemanticColors.dangerText : SemanticColors.warningText,
                            bgColor: badgeIsDanger ? SemanticColors.dangerBg : SemanticColors.warningBg
                        )
                    } else if isDegraded {
                        homeTonalStatusTag(
                            text: "Tạm gián đoạn",
                            textColor: SemanticColors.textSecondary,
                            bgColor: SemanticColors.chipIdleBg
                        )
                    }
                }
            }

            Spacer(minLength: 4)

            if let actionTitle, !actionTitle.isEmpty, let action {
                Button {
                    HapticsManager.selection()
                    action()
                } label: {
                    Text(actionTitle)
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(theme.primary)
                        .lineLimit(1)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func homeNumericKpiColumn(
        label: String,
        value: String,
        subtitle: String? = nil,
        isStatusText: Bool = false,
        valueColor: Color = SemanticColors.textPrimary
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundColor(SemanticColors.textMuted)
                .lineLimit(1)

            if isStatusText {
                Text(value)
                    .font(.system(size: 13.5, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(valueColor)
                    .lineLimit(2)
                    .minimumScaleFactor(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func homeTonalStatusTag(text: String, textColor: Color, bgColor: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .monospacedDigit()
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bgColor))
            .foregroundColor(textColor)
            .lineLimit(1)
    }

    private func homeHairlineActionRow(
        title: String,
        subtitle: String?,
        titleColor: Color = SemanticColors.textPrimary,
        pillText: String? = nil,
        pillColor: Color = SemanticColors.textSecondary,
        pillBg: Color = SemanticColors.chipIdleBg,
        trailingActionText: String? = nil,
        trailingActionColor: Color = SemanticColors.textMuted,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            homeHairlineDivider
            Button {
                HapticsManager.selection()
                action()
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(titleColor)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            if let pillText, !pillText.isEmpty {
                                homeTonalStatusTag(text: pillText, textColor: pillColor, bgColor: pillBg)
                            }
                        }

                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundColor(SemanticColors.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }

                    Spacer(minLength: 4)

                    if let trailingActionText, !trailingActionText.isEmpty {
                        Text(trailingActionText)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(trailingActionColor)
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Private Calm Card Modifier

private extension View {
    func homeCalmCardSurface() -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                    .fill(Color.white)
            )
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                    .stroke(SemanticColors.cardHairline, lineWidth: 0.5)
            )
    }
}

// MARK: - Smart Quick-Launch Pin Picker Sheet (Max 2 Pins)

private struct HomeQuickLaunchPinPickerSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = viewModel.selectedTheme
        let allowedItems: [HomeQuickLaunchCatalogItem] = {
            guard let caps = viewModel.homeSummary?.capabilities else { return [] }
            return HomeQuickLaunchStore.filterZeroLeakEntries(capabilities: caps)
        }()
        let pinnedIds = viewModel.homePinnedQuickLaunchIds

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Chọn tối đa \(HomeQuickLaunchStore.maxPinnedItems) lối tắt cố định (thanh hiển thị tối đa \(HomeQuickLaunchStore.maxDisplayedSlots) mục).")
                        .font(.footnote)
                        .foregroundColor(SemanticColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 0) {
                        ForEach(Array(allowedItems.enumerated()), id: \.element.id) { idx, item in
                            let isPinned = pinnedIds.contains(item.entryId)
                            let atLimit = pinnedIds.count >= HomeQuickLaunchStore.maxPinnedItems && !isPinned

                            if idx > 0 {
                                Rectangle()
                                    .fill(SemanticColors.cardHairline)
                                    .frame(height: 0.5)
                            }

                            Button {
                                HapticsManager.selection()
                                viewModel.toggleHomeQuickLaunchPin(item.entryId)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: item.sfSymbolName)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(isPinned ? theme.primary : SemanticColors.textSecondary)
                                        .frame(width: 24)

                                    Text(item.shortLabel)
                                        .font(.subheadline.weight(isPinned ? .semibold : .regular))
                                        .foregroundColor(atLimit ? SemanticColors.textMuted : SemanticColors.textPrimary)

                                    Spacer()

                                    Image(systemName: isPinned ? "pin.fill" : "pin")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(isPinned ? theme.primary : SemanticColors.textMuted.opacity(0.6))
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .homeCalmCardSurface()
                }
                .padding(16)
            }
            .background(SemanticColors.canvasCalm.ignoresSafeArea())
            .navigationTitle("Ghim truy cập nhanh (\(pinnedIds.count)/\(HomeQuickLaunchStore.maxPinnedItems))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.white, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Đóng")
                }
            }
        }
    }
}

// MARK: - Card 0 Read-Only Personal Profile Sheet (`HrpProfileReadOnlySheet`)

public struct HrpProfileReadOnlySheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var isEditing: Bool = false
    @State private var bioDraft: String = ""
    @State private var phoneDraft: String = ""
    @State private var emailDraft: String = ""
    @State private var addressDraft: String = ""
    @State private var localValidationError: String? = nil
    @State private var hasSyncedStartMode: Bool = false

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let theme = viewModel.selectedTheme
        let canSelfEdit = (viewModel.hrpProfile?.canEditFields == true)
            && (viewModel.hrpProfile?.readOnly == false)
            && (viewModel.hrpProfile?.person != nil)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !canSelfEdit {
                        // Mandatory Read-Only Notice
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "lock.shield")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.infoText)
                                .padding(.top, 1)
                            Text(viewModel.hrpProfile?.readOnlyNotice ?? HomeLabels.readOnlyProfileNotice)
                                .font(.footnote)
                                .foregroundColor(SemanticColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .homeCalmCardSurface()
                    }

                    if viewModel.hrpProfileLoading && viewModel.hrpProfile == nil {
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("Đang tải hồ sơ nhân sự...")
                                .font(.footnote)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .homeCalmCardSurface()
                    } else if let err = viewModel.hrpProfileError, !err.isEmpty, viewModel.hrpProfile == nil {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Không thể tải hồ sơ nhân sự")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.dangerText)
                            Text(err)
                                .font(.footnote)
                                .foregroundColor(SemanticColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                HapticsManager.lightImpact()
                                Task { await viewModel.openHrpProfileSheet(startInEditMode: viewModel.hrpProfileStartInEditMode) }
                            } label: {
                                Text("Thử lại")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(theme.primary)
                                    .frame(minHeight: 36)
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .homeCalmCardSurface()
                    } else if let profile = viewModel.hrpProfile {
                        profileSectionsView(profile: profile, canSelfEdit: canSelfEdit, theme: theme)
                    }
                }
                .padding(16)
            }
            .background(SemanticColors.canvasCalm.ignoresSafeArea())
            .navigationTitle("Hồ sơ nhân sự")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.white, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Đóng")
                    .accessibilityIdentifier("hrp_profile_close_button")
                }
            }
        }
        .onAppear {
            syncInitialEditModeIfNeeded()
        }
        .onChange(of: viewModel.hrpProfile) { _ in
            syncInitialEditModeIfNeeded()
        }
        .onChange(of: viewModel.hrpProfileStartInEditMode) { _ in
            syncInitialEditModeIfNeeded()
        }
        .onDisappear {
            viewModel.closeHrpProfileSheet()
        }
    }

    private func seedDrafts(from person: HrpProfilePerson) {
        bioDraft = person.jobTitle ?? ""
        phoneDraft = person.phone ?? ""
        emailDraft = person.contactEmail ?? ""
        addressDraft = person.address ?? ""
        localValidationError = nil
    }

    private func syncInitialEditModeIfNeeded() {
        guard !hasSyncedStartMode,
              viewModel.hrpProfileStartInEditMode,
              let profile = viewModel.hrpProfile,
              profile.canEditFields,
              !profile.readOnly,
              let person = profile.person else {
            return
        }
        hasSyncedStartMode = true
        seedDrafts(from: person)
        isEditing = true
    }

    @ViewBuilder
    private func profileSectionsView(profile: HrpProfilePayload, canSelfEdit: Bool, theme: MiniBiThemePalette) -> some View {
        // Missing Fields Vietnamese Labels
        if !profile.missingFieldLabelsVi.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Thông tin còn thiếu (\(profile.missingFieldLabelsVi.count) mục)")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.warningText)
                HrpFlowLayout(spacing: 6, rowSpacing: 6) {
                    ForEach(Array(profile.missingFieldLabelsVi.enumerated()), id: \.offset) { _, label in
                        Text(label)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(SemanticColors.warningBg))
                            .foregroundColor(SemanticColors.warningText)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .homeCalmCardSurface()
        }

        if let guidance = profile.guidance, !guidance.isEmpty {
            Text(guidance)
                .font(.footnote)
                .foregroundColor(SemanticColors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .homeCalmCardSurface()
        }

        if canSelfEdit && isEditing {
            selfEditFormCard(theme: theme)
        }

        // Section 1: Personal Info
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                profileSectionTitle("Thông tin cá nhân")
                Spacer()
                if canSelfEdit && !isEditing {
                    Button {
                        HapticsManager.selection()
                        if let person = profile.person {
                            seedDrafts(from: person)
                        }
                        viewModel.hrpProfileSaveError = nil
                        isEditing = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "pencil")
                            Text("Chỉnh sửa")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(theme.primaryLight)
                        .foregroundColor(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hrp_profile_edit_button")
                }
            }
            profileKeyValueRow("Họ và tên", value: profile.displayName.isEmpty ? "—" : profile.displayName)
            profileKeyValueRow("Mã nhân viên", value: profile.employeeCode ?? "—")
            profileKeyValueRow("Bio / Chức danh", value: profile.position ?? "—")
            profileKeyValueRow("Phòng ban", value: profile.department ?? "—")
            profileKeyValueRow("Trạng thái lao động", value: profile.employmentStatusLabelVi)
            profileKeyValueRow("Ngày vào làm", value: profile.joinedOnDisplay)
            profileKeyValueRow("Ngày chính thức", value: profile.officialEffectiveDateDisplay)
            profileKeyValueRow("Số điện thoại", value: profile.phone ?? "—")
            profileKeyValueRow("Email liên hệ", value: profile.contactEmail ?? "—")
            profileKeyValueRow("Địa chỉ", value: profile.address ?? "—")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .homeCalmCardSurface()

        // Section 2: Account & Organization
        let hasLoginId = !(profile.account?.loginId?.isEmpty ?? true)
        let hasOrgDetails = hasLoginId
            || !profile.organization.currentTeams.isEmpty
            || !profile.organization.managedProjects.isEmpty
            || !profile.organization.accountantProjects.isEmpty
            || !profile.organization.authzGroups.isEmpty
        if hasOrgDetails {
            VStack(alignment: .leading, spacing: 0) {
                profileSectionTitle("Tài khoản & Tổ chức")
                if let loginId = profile.account?.loginId, !loginId.isEmpty {
                    profileKeyValueRow("Tên đăng nhập", value: loginId)
                }
                if !profile.organization.currentTeams.isEmpty {
                    let teamNames = profile.organization.currentTeams.map(\.teamName).filter { !$0.isEmpty }.joined(separator: ", ")
                    profileKeyValueRow("Nhóm trực thuộc", value: teamNames.isEmpty ? "—" : teamNames)
                }
                if !profile.organization.managedProjects.isEmpty {
                    let projNames = profile.organization.managedProjects.map(\.projectName).filter { !$0.isEmpty }.joined(separator: ", ")
                    profileKeyValueRow("Dự án quản lý", value: projNames.isEmpty ? "—" : projNames)
                }
                if !profile.organization.accountantProjects.isEmpty {
                    let accNames = profile.organization.accountantProjects.map(\.projectName).filter { !$0.isEmpty }.joined(separator: ", ")
                    profileKeyValueRow("Dự án kế toán", value: accNames.isEmpty ? "—" : accNames)
                }
                if !profile.organization.authzGroups.isEmpty {
                    let groupNames = profile.organization.authzGroups.map(\.groupName).filter { !$0.isEmpty }.joined(separator: ", ")
                    profileKeyValueRow("Nhóm quyền", value: groupNames.isEmpty ? "—" : groupNames)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .homeCalmCardSurface()
        }

        // Section 3: Recruitment KPI (when recruiter profile exists)
        if let kpi = profile.recruitmentKpi, kpi.hasRecruiterProfile {
            VStack(alignment: .leading, spacing: 10) {
                Text("Chỉ số tuyển dụng")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                HStack(alignment: .top, spacing: 8) {
                    profileMiniKpi(label: "Đã xác nhận", value: "\(kpi.hiredConfirmedCount)", color: theme.primary)
                    profileMiniKpi(label: "Trực tiếp", value: "\(kpi.hiredDirectCount)", color: SemanticColors.textPrimary)
                    profileMiniKpi(label: "Cộng tác viên", value: "\(kpi.hiredCtvCount)", color: SemanticColors.textPrimary)
                }
                if kpi.pendingTransferCount > 0 {
                    Text("Điều chuyển chờ xử lý: \(kpi.pendingTransferCount)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(SemanticColors.textSecondary)
                }
            }
            .padding(16)
            .homeCalmCardSurface()
        }

        // Section 4: Attendance, Leave & Work Reports
        if let att = profile.attendanceLeaveWork {
            VStack(alignment: .leading, spacing: 0) {
                profileSectionTitle("Chấm công, Phép & Báo cáo")
                if !att.attendanceBranchName.isEmpty {
                    profileKeyValueRow("Chi nhánh chấm công", value: att.attendanceBranchName)
                }
                if !att.attendanceSlotPolicyName.isEmpty {
                    profileKeyValueRow("Ca làm việc", value: att.attendanceSlotPolicyName)
                }
                profileKeyValueRow("Phép năm khả dụng", value: att.leaveProfileConfigured ? "\(att.leaveAvailableDaysDisplay) ngày" : "Chưa cấu hình")
                profileKeyValueRow("Ngày chấm công trong kỳ", value: "\(att.periodCheckinDaysCount) ngày")
                profileKeyValueRow("Giải trình đang chờ", value: "\(att.pendingExplanationsCount)")
                profileKeyValueRow("Báo cáo cần nộp / quá hạn", value: "\(att.activeWorkReportObligationsCount) / \(att.overdueWorkReportObligationsCount)")
                if !att.approvalResponsibilities.isEmpty {
                    let respSummary = att.approvalResponsibilities.map(\.label).filter { !$0.isEmpty }.joined(separator: ", ")
                    profileKeyValueRow("Trách nhiệm phê duyệt", value: respSummary.isEmpty ? "—" : respSummary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .homeCalmCardSurface()
        }
    }

    @ViewBuilder
    private func selfEditFormCard(theme: MiniBiThemePalette) -> some View {
        let errorText = localValidationError ?? viewModel.hrpProfileSaveError

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Cập nhật thông tin cá nhân")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(theme.primary)
                Spacer()
                if let version = viewModel.hrpProfile?.person?.version {
                    Text("v\(version)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundColor(SemanticColors.textMuted)
                }
            }

            if let errorText, !errorText.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                        .padding(.top, 2)
                    Text(errorText)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.dangerText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Bio")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer()
                    Text("\(bioDraft.count)/120")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(bioDraft.count > 120 ? SemanticColors.dangerText : SemanticColors.textMuted)
                }
                TextField("VD: Chuyên viên tuyển dụng", text: $bioDraft)
                    .submitLabel(.next)
                    .font(.caption)
                    .foregroundColor(SemanticColors.textPrimary)
                    .padding(10)
                    .background(Color(hex: 0xF8FAFC))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                    )
                    .accessibilityIdentifier("hrp_profile_bio_field")
            }

            selfEditField(
                label: "Số điện thoại",
                placeholder: "VD: 0912 345 678",
                text: $phoneDraft,
                keyboard: .phonePad,
                accessibilityId: "hrp_profile_phone_field"
            )

            selfEditField(
                label: "Email liên hệ",
                placeholder: "ten@congty.vn",
                text: $emailDraft,
                keyboard: .emailAddress,
                autocapitalization: .never,
                accessibilityId: "hrp_profile_email_field"
            )

            selfEditField(
                label: "Địa chỉ",
                placeholder: "Số nhà, đường, phường/xã, tỉnh/TP",
                text: $addressDraft,
                keyboard: .default,
                accessibilityId: "hrp_profile_address_field"
            )

            HStack(spacing: 10) {
                Button {
                    HapticsManager.selection()
                    KeyboardDismissal.dismiss()
                    localValidationError = nil
                    viewModel.hrpProfileSaveError = nil
                    isEditing = false
                } label: {
                    Text("Hủy")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(SemanticColors.surfaceMuted)
                        .foregroundColor(SemanticColors.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(viewModel.hrpProfileSaving)
                .accessibilityIdentifier("hrp_profile_cancel_edit_button")

                Button {
                    HapticsManager.selection()
                    KeyboardDismissal.dismiss()
                    viewModel.hrpProfileSaveError = nil
                    if let err = HomeService.validateHrpProfileSelfEditInput(
                        phone: phoneDraft,
                        contactEmail: emailDraft,
                        address: addressDraft,
                        jobTitle: bioDraft
                    ) {
                        localValidationError = err
                        return
                    }
                    localValidationError = nil
                    Task {
                        let ok = await viewModel.saveHrpProfileSelfEdit(
                            phone: phoneDraft,
                            contactEmail: emailDraft,
                            address: addressDraft,
                            jobTitle: bioDraft
                        )
                        if ok {
                            isEditing = false
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.hrpProfileSaving {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.8)
                        }
                        Text("Lưu thay đổi")
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(viewModel.hrpProfileSaving ? theme.primary.opacity(0.6) : theme.primary)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(viewModel.hrpProfileSaving)
                .accessibilityIdentifier("hrp_profile_save_edit_button")
            }
        }
        .padding(16)
        .homeCalmCardSurface()
    }

    private func selfEditField(
        label: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default,
        autocapitalization: TextInputAutocapitalization = .sentences,
        accessibilityId: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(SemanticColors.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled(keyboard == .emailAddress || keyboard == .phonePad)
                .submitLabel(.done)
                .font(.caption)
                .foregroundColor(SemanticColors.textPrimary)
                .padding(10)
                .background(Color(hex: 0xF8FAFC))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                )
                .accessibilityIdentifier(accessibilityId)
        }
    }

    private func profileSectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundColor(SemanticColors.textPrimary)
            .padding(.bottom, 8)
    }

    private func profileKeyValueRow(_ label: String, value: String) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)
            HStack(alignment: .top, spacing: 12) {
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundColor(SemanticColors.textSecondary)
                Spacer(minLength: 8)
                Text(value)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundColor(SemanticColors.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 9)
        }
    }

    private func profileMiniKpi(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundColor(SemanticColors.textMuted)
            Text(value)
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .foregroundColor(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
