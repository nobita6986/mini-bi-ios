import SwiftUI

// MARK: - Main Container View (Visual Calm Top Bar + Unified Notifications + 3s Banner + 5-Slot Bottom Nav)

public struct MainContainerView: View {
    @StateObject private var viewModel = MiniBiViewModel()
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some View {
        let authTransitionKey = "\(viewModel.isAuthenticated)-\(viewModel.isBootstrapping)"

        Group {
            if viewModel.isAuthenticated {
                if viewModel.currentUser?.isPartner == true {
                    // Fail-closed Partner closure guard: NEVER render Partner UI
                    Color(hex: 0xF8FAFC)
                        .ignoresSafeArea()
                        .task {
                            _ = viewModel.handlePartnerClosureForbiddenIfNeeded(
                                httpStatus: 403,
                                errorCode: "AUTH_LOGIN_MODE_MISMATCH"
                            )
                        }
                } else {
                    authenticatedScaffold
                        .transition(.opacity)
                }
            } else if viewModel.isBootstrapping {
                BootstrapLaunchView(
                    theme: viewModel.selectedTheme,
                    env: viewModel.environmentConfig
                )
                .transition(.opacity)
            } else {
                LoginScreen(viewModel: viewModel)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: authTransitionKey)
        .preferredColorScheme(.light)
        .environment(\.colorScheme, .light)
        .dismissKeyboardOnTapOutside()
        .task {
            viewModel.handleScenePhaseChanged(scenePhase == .active)
            await viewModel.bootstrapSession()
        }
        .onChange(of: scenePhase) { newPhase in
            viewModel.handleScenePhaseChanged(newPhase == .active)
            if newPhase == .active {
                Task { await viewModel.handleAppForegrounded() }
            }
        }
    }

    private var safariBinding: Binding<Bool> {
        Binding(
            get: { viewModel.activeSafariWebUrl != nil },
            set: { presented in
                if !presented {
                    viewModel.activeSafariWebUrl = nil
                }
            }
        )
    }

    private var authenticatedScaffold: some View {
        let theme = viewModel.selectedTheme
        let env = viewModel.environmentConfig
        let navLayout = viewModel.bottomBarNavigationLayout

        return VStack(spacing: 0) {
            // Visual Calm Top Bar: borderless 44x44pt slate icon buttons, tonal env badge, orange only for unread badges
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Image("hrpartner_logo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .accessibilityIdentifier("topbar_app_logo")

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("HRPartner")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Text(env.appBrandBadgeText)
                                    .font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule()
                                            .fill(SemanticColors.chipSelectedBg)
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(SemanticColors.chipSelectedBorder, lineWidth: 0.75)
                                    )
                                    .foregroundColor(SemanticColors.chipSelectedText)
                                    .accessibilityIdentifier("topbar_env_badge")
                            }
                            let headerDisplayName = viewModel.headerUserDisplayName
                            if !headerDisplayName.isEmpty {
                                Text(headerDisplayName)
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(SemanticColors.textMuted)
                                    .lineLimit(1)
                                    .accessibilityIdentifier("topbar_user_fullname")
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 0) {
                        if viewModel.shouldShowTopBarBulletinAndReminder {
                            // HRPartner Bulletin ("Bản tin HRPartner")
                            topBarIconButton(
                                systemName: "newspaper",
                                badgeCount: viewModel.unreadBulletinCount,
                                primaryColor: theme.primary,
                                accessibilityLabel: HrpBulletinContract.screenTitle,
                                accessibilityId: "topbar_bulletin_button"
                            ) {
                                viewModel.isBulletinSheetPresented = true
                            }

                            // Unified Transfer / Loan / CRM / System Notifications Bell
                            if viewModel.shouldShowTransferNotificationBell {
                                topBarIconButton(
                                    systemName: "bell",
                                    badgeCount: viewModel.totalNotificationBellBadgeCount,
                                    primaryColor: theme.primary,
                                    accessibilityLabel: "Thông báo",
                                    accessibilityId: "topbar_transfer_notifications_button"
                                ) {
                                    viewModel.isNotificationSheetPresented = true
                                    Task {
                                        await viewModel.refreshTransferNotifications()
                                        await viewModel.refreshCrmNotifications()
                                        await viewModel.refreshAssetNotifications()
                                        await viewModel.refreshNotifications()
                                    }
                                }
                            }

                            // Task Reminder Alarm
                            topBarIconButton(
                                systemName: "alarm",
                                badgeCount: viewModel.enabledRemindersCount,
                                primaryColor: theme.primary,
                                accessibilityLabel: "Nhắc việc",
                                accessibilityId: "topbar_reminder_button"
                            ) {
                                viewModel.refreshTaskReminders()
                                viewModel.isTaskReminderSheetPresented = true
                            }
                        }

                        // Account & Preferences Sheet (pinned Change Password + Logout at bottom)
                        topBarIconButton(
                            systemName: "person.crop.circle",
                            badgeCount: 0,
                            primaryColor: theme.primary,
                            accessibilityLabel: "Tài khoản và cài đặt",
                            accessibilityId: "topbar_account_menu_button"
                        ) {
                            viewModel.isAccountMenuSheetPresented = true
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        Rectangle().fill(Color.white.opacity(0.84))
                    }
                    .ignoresSafeArea(edges: .top)
                )

                Rectangle()
                    .fill(SemanticColors.cardHairline)
                    .frame(height: 0.5)
            }

            // Active Screen Content + Floating 3s Auto-Dismiss Banner
            ZStack(alignment: .top) {
                Group {
                    switch viewModel.currentDestination {
                    case .dashboard:
                        HomeScreen(viewModel: viewModel)
                    case .crm:
                        CrmHubScreen(viewModel: viewModel)
                    case .newEntry:
                        if viewModel.canAccessNewWorkerEntry {
                            DirectEntryNewWorkersScreen(viewModel: viewModel)
                        } else {
                            HomeScreen(viewModel: viewModel)
                        }
                    case .workers:
                        WorkersScreen(viewModel: viewModel)
                    case .recruitment:
                        RecruitmentPostsScreen(viewModel: viewModel)
                    case .attendance:
                        AttendanceScreen(viewModel: viewModel)
                    case .workReports:
                        WorkReportsScreen(viewModel: viewModel)
                    case .partnerPortal:
                        HomeScreen(viewModel: viewModel)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let message = viewModel.bannerMessage, !message.isEmpty {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: viewModel.bannerIsError ? "exclamationmark.octagon.fill" : "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(viewModel.bannerIsError ? SemanticColors.dangerText : SemanticColors.successText)

                        Text(message)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(viewModel.bannerIsError ? SemanticColors.dangerText : SemanticColors.successText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        Button {
                            HapticsManager.selection()
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.dismissBanner()
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(SemanticColors.textMuted)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Đóng thông báo")
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 4)
                    .padding(.vertical, 4)
                    .background(
                        ZStack {
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .fill(.ultraThinMaterial)
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .fill((viewModel.bannerIsError ? SemanticColors.dangerBg : SemanticColors.successBg).opacity(0.92))
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .stroke(
                                viewModel.bannerIsError ? SemanticColors.dangerBorder : SemanticColors.successBorder,
                                lineWidth: 0.8
                            )
                    )
                    .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .gesture(
                        DragGesture(minimumDistance: 10)
                            .onEnded { value in
                                if value.translation.height < -12 {
                                    withAnimation(.easeOut(duration: 0.18)) {
                                        viewModel.dismissBanner()
                                    }
                                }
                            }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(999)
                }
            }
            .animation(.easeOut(duration: 0.22), value: viewModel.bannerMessage)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)

            // 5-Slot Bottom Navigation Bar (`Công & Phép` centered at index 2; `Thêm` overflow sheet at index 4)
            HStack(spacing: 0) {
                ForEach(navLayout.primarySlots) { slot in
                    switch slot {
                    case .destination(let dest):
                        let isSelected = viewModel.currentDestination == dest
                        bottomTabBarItem(
                            title: dest.titleVi,
                            iconName: dest.tabIconName(isSelected: isSelected),
                            isSelected: isSelected,
                            primaryColor: theme.primary,
                            accessibilityId: "bottom_nav_\(dest.rawValue)"
                        ) {
                            if viewModel.currentDestination != dest {
                                HapticsManager.selection()
                            }
                            viewModel.navigateTo(dest)
                        }
                    case .more:
                        let isOverflowActive = navLayout.overflowDestinations.contains(viewModel.currentDestination)
                        bottomTabBarItem(
                            title: "Thêm",
                            iconName: isOverflowActive ? "ellipsis.circle.fill" : "ellipsis.circle",
                            isSelected: isOverflowActive,
                            primaryColor: theme.primary,
                            accessibilityId: "bottom_nav_more_button"
                        ) {
                            HapticsManager.selection()
                            viewModel.isMoreMenuSheetPresented = true
                        }
                    }
                }
            }
            .padding(.horizontal, 6)
            .background(
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Rectangle().fill(Color.white.opacity(0.84))
                }
                .ignoresSafeArea(edges: .bottom)
            )
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isBulletinSheetPresented)) {
            HrpBulletinSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isTaskReminderSheetPresented)) {
            TaskReminderSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isNotificationSheetPresented)) {
            NotificationDrawerSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isHrpChangePasswordSheetPresented)) {
            ChangePasswordScreen(viewModel: viewModel, onBack: {
                viewModel.isHrpChangePasswordSheetPresented = false
            })
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isMoreMenuSheetPresented)) {
            MoreDestinationsSheet(
                viewModel: viewModel,
                overflowDestinations: navLayout.overflowDestinations
            )
            .hrpSheetPresentation(detents: [.medium])
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isAccountMenuSheetPresented)) {
            AccountMenuSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(item: $viewModel.activeTemporaryLoanDecisionContext) { _ in
            TemporaryLoanDecisionSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isCrmHandoffsSheetPresented)) {
            CrmHandoffsQuickSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: hrpOnlySheetBinding($viewModel.isMyAssetsSheetPresented)) {
            MyAssetsSheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: Binding(
            get: {
                viewModel.isAuthenticated
                    && viewModel.currentUser?.isPartner != true
                    && viewModel.currentDestination != .workers
                    && viewModel.salaryAdvanceSheetOpen
            },
            set: { presented in
                if !presented {
                    viewModel.closeSalaryAdvanceSheet()
                }
            }
        )) {
            SalaryAdvanceWorkspaceView(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: safariBinding) {
            if let url = viewModel.activeSafariWebUrl {
                HrpSafariSheet(url: url)
                    .ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private func topBarIconButton(
        systemName: String,
        badgeCount: Int,
        primaryColor: Color,
        accessibilityLabel: String,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.lightImpact()
            action()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemName)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(SemanticColors.textSecondary)
                    .frame(width: 44, height: 44)
                if badgeCount > 0 {
                    Text("\(min(99, badgeCount))")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .contentTransition(.numericText())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(primaryColor)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        .offset(x: -2, y: 4)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityId)
    }

    @ViewBuilder
    private func bottomTabBarItem(
        title: String,
        iconName: String,
        isSelected: Bool,
        primaryColor: Color,
        accessibilityId: String?,
        action: @escaping () -> Void
    ) -> some View {
        let button = Button {
            KeyboardDismissal.dismiss()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: iconName)
                    .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .transaction { $0.animation = nil }
            .frame(maxWidth: .infinity, minHeight: 49)
            .padding(.vertical, 4)
            .foregroundColor(isSelected ? primaryColor : SemanticColors.textMuted)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        if let accessibilityId {
            button.accessibilityIdentifier(accessibilityId)
        } else {
            button
        }
    }

    private func hrpOnlySheetBinding(_ source: Binding<Bool>) -> Binding<Bool> {
        Binding(
            get: { viewModel.shouldShowTopBarBulletinAndReminder && source.wrappedValue },
            set: { newValue in
                source.wrappedValue = viewModel.shouldShowTopBarBulletinAndReminder ? newValue : false
            }
        )
    }
}

// MARK: - Overflow Navigation Sheet ("Thêm")

private struct MoreDestinationsSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let overflowDestinations: [MiniBiNavDestination]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            List {
                ForEach(overflowDestinations) { dest in
                    let isSelected = viewModel.currentDestination == dest
                    Button {
                        HapticsManager.selection()
                        dismiss()
                        viewModel.navigateTo(dest)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: dest.tabIconName(isSelected: isSelected))
                                .font(.body.weight(.semibold))
                                .foregroundColor(isSelected ? theme.primary : SemanticColors.textSecondary)
                                .frame(width: 28, height: 28)
                            Text(dest.screenTitleVi)
                                .font(.body.weight(isSelected ? .semibold : .regular))
                                .foregroundColor(SemanticColors.textPrimary)
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.primary)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("more_destination_\(dest.rawValue)")
                }

                Section {
                    if viewModel.canShowSalaryAdvanceEntryButton {
                        Button {
                            HapticsManager.selection()
                            dismiss()
                            Task { await viewModel.openSalaryAdvanceSheet() }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "banknote.fill")
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(theme.primary)
                                    .frame(width: 28, height: 28)
                                Text("Ứng lương NLĐ")
                                    .font(.body.weight(.medium))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                                if viewModel.salaryAdvancePmBadgeCount > 0 {
                                    Text("\(viewModel.salaryAdvancePmBadgeCount)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color(hex: 0xEA580C))
                                        .foregroundColor(.white)
                                        .clipShape(Capsule())
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("more_destination_salary_advances")
                    }

                    let unackCount = viewModel.homeSummary?.myAssetsSummary?.unacknowledgedCount ?? 0
                    Button {
                        HapticsManager.selection()
                        dismiss()
                        Task { await viewModel.openMyAssetsSheet() }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "laptopcomputer.and.iphone")
                                .font(.body.weight(.semibold))
                                .foregroundColor(unackCount > 0 ? SemanticColors.warningText : theme.primary)
                                .frame(width: 28, height: 28)
                            Text("Tài sản của tôi")
                                .font(.body.weight(.medium))
                                .foregroundColor(SemanticColors.textPrimary)
                            Spacer()
                            if unackCount > 0 {
                                Text("\(unackCount) chờ ký nhận")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(SemanticColors.warningBg)
                                    .foregroundColor(SemanticColors.warningText)
                                    .clipShape(Capsule())
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("more_destination_my_assets")
                }
            }
            .navigationTitle("Tính năng khác")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Account & Preferences Sheet (Pinned Change Password + Logout Safe-Area Footer)

private struct AccountMenuSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = viewModel.selectedTheme
        let env = viewModel.environmentConfig

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // User Identity Summary Card
                    HStack(spacing: 12) {
                        Circle()
                            .fill(SemanticColors.chipSelectedBg)
                            .frame(width: 46, height: 46)
                            .overlay(
                                Text(String(viewModel.headerUserDisplayName.prefix(1)).uppercased())
                                    .font(.headline.weight(.bold))
                                    .foregroundColor(theme.primary)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(viewModel.headerUserDisplayName.isEmpty ? "Nhân sự HRP" : viewModel.headerUserDisplayName)
                                .font(.headline.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                                .lineLimit(1)
                            if let role = viewModel.currentUser?.roleLabel, !role.isEmpty {
                                Text(role)
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                        }
                        Spacer()
                        Text(env.appBrandBadgeText)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(SemanticColors.chipSelectedBg))
                            .foregroundColor(SemanticColors.chipSelectedText)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .fill(Color.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .stroke(SemanticColors.cardHairline, lineWidth: 1)
                    )

                    // Quick Action: Personal HRP Profile (Card 0)
                    Button {
                        HapticsManager.selection()
                        dismiss()
                        viewModel.setOverviewDisplayMode(.mySpace)
                        viewModel.navigateTo(.dashboard)
                        Task { await viewModel.openHrpProfileSheet() }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.text.rectangle")
                                .font(.body.weight(.semibold))
                                .foregroundColor(theme.primary)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hồ sơ nhân sự cá nhân")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Text("Xem thông tin nhân sự, phòng ban và chỉ số cá nhân")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .fill(Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .stroke(SemanticColors.cardHairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    // Quick Action: Salary Advances ("Ứng lương NLĐ" — reachable even in <=5-tab layouts without "Thêm")
                    if viewModel.canShowSalaryAdvanceEntryButton {
                        Button {
                            HapticsManager.selection()
                            dismiss()
                            Task { await viewModel.openSalaryAdvanceSheet() }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "banknote.fill")
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(theme.primary)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text("Ứng lương NLĐ")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        if viewModel.salaryAdvancePmBadgeCount > 0 {
                                            Text("\(viewModel.salaryAdvancePmBadgeCount)")
                                                .font(.caption2.weight(.bold).monospacedDigit())
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Color(hex: 0xEA580C))
                                                .foregroundColor(.white)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Text("Xem yêu cầu ứng lương, duyệt/chi tiền và đối chiếu chứng từ")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textMuted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                    .fill(Color.white)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                    .stroke(SemanticColors.cardHairline, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("account_menu_salary_advances")
                    }

                    // Quick Action: My Assets ("Tài sản của tôi")
                    let myAssetsUnack = viewModel.homeSummary?.myAssetsSummary?.unacknowledgedCount ?? 0
                    Button {
                        HapticsManager.selection()
                        dismiss()
                        Task { await viewModel.openMyAssetsSheet() }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "laptopcomputer.and.iphone")
                                .font(.body.weight(.semibold))
                                .foregroundColor(myAssetsUnack > 0 ? SemanticColors.warningText : theme.primary)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text("Tài sản của tôi")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(SemanticColors.textPrimary)
                                    if myAssetsUnack > 0 {
                                        Text("\(myAssetsUnack) chờ ký nhận")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(SemanticColors.warningBg)
                                            .foregroundColor(SemanticColors.warningText)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text("Xem thiết bị bàn giao, xác nhận ký nhận và thông báo")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .fill(Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .stroke(SemanticColors.cardHairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    // Theme Palette Section (scrolls independently above pinned bottom bar)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Giao diện màu sắc")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                            .padding(.horizontal, 2)

                        VStack(spacing: 0) {
                            ForEach(Array(MiniBiThemes.all.enumerated()), id: \.element.id) { index, palette in
                                let isSelected = palette.id == theme.id
                                Button {
                                    HapticsManager.selection()
                                    viewModel.selectTheme(palette)
                                } label: {
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(palette.primary)
                                            .frame(width: 18, height: 18)
                                        Text(palette.name)
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundColor(theme.primary)
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if index < MiniBiThemes.all.count - 1 {
                                    Divider().padding(.leading, 44)
                                }
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .fill(Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .stroke(SemanticColors.cardHairline, lineWidth: 1)
                        )
                    }

                    Text("Phiên bản \(env.marketingVersion) (Build \(env.buildNumber))")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(SemanticColors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .padding(16)
            }
            .background(SemanticColors.canvasCalm.ignoresSafeArea())
            // Pinned bottom bar respecting safe area so `Đổi mật khẩu` and `Đăng xuất` are NEVER clipped on 375pt/390pt screens
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Divider()
                    VStack(spacing: 8) {
                        Button {
                            HapticsManager.selection()
                            dismiss()
                            DispatchQueue.main.async {
                                viewModel.isHrpChangePasswordSheetPresented = true
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "key.fill")
                                Text("Đổi mật khẩu")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundColor(SemanticColors.textPrimary)
                            .background(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .fill(SemanticColors.chipIdleBg)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("topbar_change_password_button")

                        Button(role: .destructive) {
                            HapticsManager.warning()
                            dismiss()
                            Task { await viewModel.performLogout() }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                Text("Đăng xuất")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundColor(SemanticColors.dangerText)
                            .background(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .fill(SemanticColors.dangerBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("account_menu_logout_button")
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }
                .background(.ultraThinMaterial)
            }
            .navigationTitle("Tài khoản")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - QLDA CRM Handoffs & Disputes Quick Sheet (Accessible from Notification Deep-Links Without CRM Tab)

private struct CrmHandoffsQuickSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var rejectingHandoff: CrmPendingHandoffItem? = nil
    @State private var rejectReason: String = ""
    @State private var respondingDispute: CrmQldaPendingDisputeItem? = nil
    @State private var disputeDecision: CrmQldaDisputeDecision = .handled
    @State private var disputeNote: String = ""

    var body: some View {
        let theme = viewModel.selectedTheme
        let items = viewModel.crmHandoffs?.items ?? []
        let disputes = viewModel.crmHandoffs?.qldaDisputes ?? []

        NavigationStack {
            List {
                if viewModel.crmHandoffsLoading && items.isEmpty && disputes.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Đang tải danh sách bàn giao CRM...")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                } else if items.isEmpty && disputes.isEmpty {
                    Text("Hiện chưa có phiếu bàn giao hoặc khiếu nại QLDA cần xử lý.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                } else {
                    if !items.isEmpty {
                        Section("Chờ tiếp nhận từ CRM (\(items.count))") {
                            ForEach(items) { item in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(item.fullName.isEmpty ? "Ứng viên" : item.fullName)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        Spacer()
                                        if !item.targetProjectName.isEmpty {
                                            Text(item.targetProjectName)
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(SemanticColors.chipSelectedBg))
                                                .foregroundColor(SemanticColors.chipSelectedText)
                                        }
                                    }
                                    if !item.advisorDisplayName.isEmpty {
                                        Text("Tư vấn: \(item.advisorDisplayName)")
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.textSecondary)
                                    }
                                    if let note = item.handoffNote, !note.isEmpty {
                                        Text(note)
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.textMuted)
                                    }
                                    HStack(spacing: 8) {
                                        Button {
                                            HapticsManager.lightImpact()
                                            viewModel.acceptCrmHandoffToDirectEntry(item)
                                        } label: {
                                            Text("Tiếp nhận cấp mới")
                                                .font(.caption.weight(.semibold))
                                                .frame(maxWidth: .infinity, minHeight: 36)
                                                .background(
                                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                                        .fill(theme.primary)
                                                )
                                                .foregroundColor(.white)
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            rejectReason = ""
                                            rejectingHandoff = item
                                        } label: {
                                            Text("Từ chối")
                                                .font(.caption.weight(.semibold))
                                                .frame(minWidth: 76, minHeight: 36)
                                                .background(
                                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                                        .fill(SemanticColors.dangerBg)
                                                )
                                                .foregroundColor(SemanticColors.dangerText)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }

                    if !disputes.isEmpty {
                        Section("Khiếu nại ghi công chờ QLDA phản hồi (\(disputes.count))") {
                            ForEach(disputes) { dispute in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(dispute.fullName)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundColor(SemanticColors.textPrimary)
                                    Text("Dự án: \(dispute.projectName) · Khiếu nại bởi: \(dispute.claimantDisplayName)")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textSecondary)
                                    if !dispute.reason.isEmpty {
                                        Text(dispute.reason)
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.textMuted)
                                    }
                                    HStack(spacing: 8) {
                                        Button("Đã xử lý") {
                                            disputeDecision = .handled
                                            disputeNote = ""
                                            respondingDispute = dispute
                                        }
                                        .font(.caption.weight(.semibold))
                                        .buttonStyle(.borderedProminent)
                                        .tint(theme.primary)

                                        Button("Từ chối") {
                                            disputeDecision = .declined
                                            disputeNote = ""
                                            respondingDispute = dispute
                                        }
                                        .font(.caption.weight(.semibold))
                                        .buttonStyle(.bordered)
                                        .tint(SemanticColors.dangerText)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .refreshable {
                await viewModel.performRefreshable {
                    await viewModel.loadCrmHandoffs()
                }
            }
            .navigationTitle("Bàn giao từ CRM")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .task {
                if viewModel.crmHandoffs == nil {
                    await viewModel.loadCrmHandoffs()
                }
            }
            .alert("Từ chối phiếu bàn giao", isPresented: Binding(
                get: { rejectingHandoff != nil },
                set: { if !$0 { rejectingHandoff = nil } }
            )) {
                TextField("Nhập lý do từ chối (tối thiểu 3 ký tự)", text: $rejectReason)
                Button("Xác nhận từ chối", role: .destructive) {
                    if let target = rejectingHandoff {
                        let cleanReason = rejectReason
                        rejectingHandoff = nil
                        Task { _ = await viewModel.rejectCrmHandoff(conversionId: target.conversionId, reason: cleanReason) }
                    }
                }
                Button("Hủy", role: .cancel) { rejectingHandoff = nil }
            }
            .alert(
                disputeDecision == .handled ? "Xác nhận đã xử lý khiếu nại" : "Từ chối khiếu nại ghi công",
                isPresented: Binding(
                    get: { respondingDispute != nil },
                    set: { if !$0 { respondingDispute = nil } }
                )
            ) {
                TextField(
                    disputeDecision == .declined ? "Lý do từ chối (bắt buộc)" : "Ghi chú phản hồi (không bắt buộc)",
                    text: $disputeNote
                )
                Button("Gửi phản hồi") {
                    if let target = respondingDispute {
                        let noteText = disputeNote
                        let decision = disputeDecision
                        respondingDispute = nil
                        Task {
                            _ = await viewModel.qldaRespondCrmDispute(
                                disputeId: target.disputeId,
                                decision: decision,
                                note: noteText.isEmpty ? nil : noteText
                            )
                        }
                    }
                }
                Button("Hủy", role: .cancel) { respondingDispute = nil }
            }
        }
    }
}

// MARK: - Cold-Start Bootstrap Launch Gate (Prevents Login Screen Flash While Resolving Session)

private struct BootstrapLaunchView: View {
    let theme: MiniBiThemePalette
    let env: AppEnvironmentConfig

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: 0xFFFBF8),
                    theme.background,
                    Color(hex: 0xF5F4F2)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusHero, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 72, height: 72)
                        .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusHero, style: .continuous)
                                .stroke(SemanticColors.borderSubtle.opacity(0.85), lineWidth: 0.8)
                        )
                    Image("hrpartner_logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 58, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                Text(env.appBrandTitle)
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundColor(SemanticColors.textPrimary)

                ProgressView()
                    .tint(theme.primary)
                    .padding(.top, 4)
            }
        }
    }
}

// MARK: - Unified Notification Drawer Sheet (Transfer / Temporary Loan + CRM + General System Notifications)

struct NotificationDrawerSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            List {
                if viewModel.isLoadingTransferNotifications
                    && viewModel.transferNotifications.isEmpty
                    && viewModel.crmNotifications.isEmpty
                    && viewModel.myAssetsNotifications.isEmpty
                    && viewModel.notifications.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Đang tải thông báo...")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    .padding(.vertical, 8)
                } else if viewModel.transferNotifications.isEmpty
                            && viewModel.crmNotifications.isEmpty
                            && viewModel.myAssetsNotifications.isEmpty
                            && viewModel.notifications.isEmpty {
                    Text("Chưa có thông báo mới.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                } else {
                    if !viewModel.myAssetsNotifications.isEmpty {
                        Section("Bàn giao tài sản (\(viewModel.myAssetsNotificationsUnreadCount) chưa đọc)") {
                            ForEach(viewModel.myAssetsNotifications) { item in
                                Button {
                                    HapticsManager.selection()
                                    viewModel.isNotificationSheetPresented = false
                                    Task {
                                        if !item.isRead {
                                            await viewModel.markAssetNotificationRead(item.notificationId)
                                        }
                                        await viewModel.openMyAssetsSheet(
                                            highlightHoldingId: item.holdingId,
                                            highlightAssetId: item.assetId
                                        )
                                    }
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(item.isRead ? Color.clear : theme.primary)
                                            .frame(width: 8, height: 8)
                                            .padding(.top, 6)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(item.title)
                                                    .font(.subheadline.weight(item.isRead ? .medium : .bold))
                                                    .foregroundColor(SemanticColors.textPrimary)
                                                    .lineLimit(1)
                                                if let code = item.assetCode, !code.isEmpty {
                                                    Text(code)
                                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(SemanticColors.chipSelectedBg)
                                                        .foregroundColor(SemanticColors.chipSelectedText)
                                                        .clipShape(Capsule())
                                                        .lineLimit(1)
                                                }
                                            }
                                            if !item.body.isEmpty {
                                                Text(item.body)
                                                    .font(.caption)
                                                    .foregroundColor(SemanticColors.textSecondary)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                            Text(HrpDateFormatting.isoToDisplayDateTime(item.createdAt))
                                                .font(.caption2)
                                                .foregroundColor(SemanticColors.textMuted)
                                        }

                                        Spacer(minLength: 4)
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(SemanticColors.textMuted)
                                            .padding(.top, 6)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("asset_notification_row_\(item.notificationId)")
                            }
                        }
                    }
                    if !viewModel.transferNotifications.isEmpty {
                        Section("Điều chuyển & Mượn tạm (\(viewModel.unreadTransferNotificationCount) chưa đọc)") {
                            ForEach(viewModel.transferNotifications) { item in
                                Button {
                                    HapticsManager.selection()
                                    Task {
                                        await viewModel.handleTransferNotificationTap(item)
                                    }
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(item.isRead ? Color.clear : theme.primary)
                                            .frame(width: 8, height: 8)
                                            .padding(.top, 6)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(item.workerDisplayName.isEmpty ? "Người lao động" : item.workerDisplayName)
                                                    .font(.subheadline.weight(item.isRead ? .medium : .bold))
                                                    .foregroundColor(SemanticColors.textPrimary)
                                                    .lineLimit(1)
                                                if item.isTemporaryLoanNotification {
                                                    Text("Mượn tạm")
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(SemanticColors.warningBg)
                                                        .foregroundColor(SemanticColors.warningText)
                                                        .clipShape(Capsule())
                                                        .lineLimit(1)
                                                } else if !item.sourceProjectName.isEmpty {
                                                    Text(item.sourceProjectName)
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(SemanticColors.chipSelectedBg)
                                                        .foregroundColor(SemanticColors.chipSelectedText)
                                                        .clipShape(Capsule())
                                                        .lineLimit(1)
                                                }
                                            }
                                            if !item.actionSummary.isEmpty {
                                                Text(item.actionSummary)
                                                    .font(.caption)
                                                    .foregroundColor(SemanticColors.textSecondary)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            } else if item.isTemporaryLoanNotification {
                                                Text("Yêu cầu mượn tạm NLĐ sang dự án khác — chạm để đồng ý hoặc từ chối.")
                                                    .font(.caption)
                                                    .foregroundColor(SemanticColors.textSecondary)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            } else {
                                                Text("NLĐ vừa được gắn sang dự án mới — chạm để kiểm tra và cập nhật nghỉ (OFF) tại dự án nguồn.")
                                                    .font(.caption)
                                                    .foregroundColor(SemanticColors.textSecondary)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                            HStack(spacing: 6) {
                                                Text(HrpDateFormatting.isoToDisplayDateTime(item.createdAt))
                                                    .font(.caption2)
                                                    .foregroundColor(SemanticColors.textMuted)
                                                if item.isResolved {
                                                    Text("Đã xử lý")
                                                        .font(.caption2.weight(.semibold))
                                                        .foregroundColor(SemanticColors.successText)
                                                }
                                            }
                                        }

                                        Spacer(minLength: 4)
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(SemanticColors.textMuted)
                                            .padding(.top, 6)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("transfer_notification_row_\(item.notificationId)")
                            }
                        }
                    }

                    if !viewModel.crmNotifications.isEmpty {
                        Section("CRM & Bàn giao (\(viewModel.unreadCrmNotificationCount) chưa đọc)") {
                            ForEach(viewModel.crmNotifications) { item in
                                Button {
                                    HapticsManager.selection()
                                    Task {
                                        await viewModel.handleCrmNotificationTap(item)
                                    }
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(item.isRead ? Color.clear : theme.primary)
                                            .frame(width: 8, height: 8)
                                            .padding(.top, 6)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(item.title.isEmpty ? item.kindLabelVi : item.title)
                                                    .font(.subheadline.weight(item.isRead ? .medium : .bold))
                                                    .foregroundColor(SemanticColors.textPrimary)
                                                    .lineLimit(1)
                                                Text(item.kindLabelVi)
                                                    .font(.caption2.weight(.semibold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(SemanticColors.chipIdleBg)
                                                    .foregroundColor(SemanticColors.chipIdleText)
                                                    .clipShape(Capsule())
                                                    .lineLimit(1)
                                            }
                                            if !item.body.isEmpty {
                                                Text(item.body)
                                                    .font(.caption)
                                                    .foregroundColor(SemanticColors.textSecondary)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                            Text(HrpDateFormatting.isoToDisplayDateTime(item.createdAt))
                                                .font(.caption2)
                                                .foregroundColor(SemanticColors.textMuted)
                                        }

                                        Spacer(minLength: 4)
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(SemanticColors.textMuted)
                                            .padding(.top, 6)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("crm_notification_row_\(item.notificationId)")
                            }
                        }
                    }

                    if !viewModel.notifications.isEmpty {
                        Section("Thông báo hệ thống") {
                            ForEach(viewModel.notifications) { item in
                                Button {
                                    Task {
                                        await viewModel.handleNotificationTap(item)
                                    }
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(item.isRead ? Color.clear : theme.primary)
                                            .frame(width: 8, height: 8)
                                            .padding(.top, 6)

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(item.title)
                                                .font(.subheadline.weight(item.isRead ? .medium : .bold))
                                                .foregroundColor(SemanticColors.textPrimary)
                                            if !item.body.isEmpty {
                                                Text(item.body)
                                                    .font(.caption)
                                                    .foregroundColor(SemanticColors.textSecondary)
                                            }
                                            Text(HrpDateFormatting.isoToDisplayDateTime(item.createdAt))
                                                .font(.caption2)
                                                .foregroundColor(SemanticColors.textMuted)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .refreshable {
                await viewModel.performRefreshable {
                    await viewModel.refreshTransferNotifications()
                    await viewModel.refreshCrmNotifications()
                    await viewModel.refreshAssetNotifications()
                    await viewModel.refreshNotifications()
                }
            }
            .navigationTitle("Thông báo (\(viewModel.totalNotificationBellBadgeCount))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.totalNotificationBellBadgeCount > 0 {
                        Button("Đọc tất cả") {
                            Task {
                                await viewModel.markAllTransferNotificationsRead()
                                await viewModel.markAllCrmNotificationsRead()
                                await viewModel.markAllAssetNotificationsRead()
                                await viewModel.markAllNotificationsRead()
                            }
                        }
                        .accessibilityIdentifier("notifications_mark_all_read_button")
                    }
                }
            }
            .task {
                await viewModel.refreshTransferNotifications()
                await viewModel.refreshCrmNotifications()
                await viewModel.refreshAssetNotifications()
            }
        }
    }
}
