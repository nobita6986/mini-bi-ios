import SwiftUI

// MARK: - Main Container View (Top Bar + Notifications Sheet + Banner + Bottom Tab Bar)
// Mirrors Android's `MainActivity.kt` root scaffold 100%

public struct MainContainerView: View {
    @StateObject private var viewModel = MiniBiViewModel()
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some View {
        let authTransitionKey = "\(viewModel.isAuthenticated)-\(viewModel.isBootstrapping)"

        Group {
            if viewModel.isAuthenticated {
                authenticatedScaffold
                    .transition(.opacity)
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
            await viewModel.bootstrapSession()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                Task { await viewModel.handleAppForegrounded() }
            }
        }
    }

    private var authenticatedScaffold: some View {
        let theme = viewModel.selectedTheme
        let env = viewModel.environmentConfig

        return VStack(spacing: 0) {
            // Top App Bar (iOS translucent material + subtle brand tint + 0.5pt bottom hairline)
            VStack(spacing: 0) {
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
                        .accessibilityIdentifier("topbar_app_logo")

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("HRPartner")
                                    .font(.system(size: 17, weight: .heavy))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Text(env.appBrandBadgeText)
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(theme.primary)
                                    )
                                    .foregroundColor(.white)
                            }
                            let headerDisplayName = viewModel.headerUserDisplayName
                            if !headerDisplayName.isEmpty {
                                Text(headerDisplayName)
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(SemanticColors.textSecondary)
                                    .lineLimit(1)
                                    .accessibilityIdentifier("topbar_user_fullname")
                            }
                        }
                    }

                    Spacer(minLength: 6)

                    HStack(spacing: 4) {
                        if viewModel.shouldShowTopBarBulletinAndReminder {
                            // HRPartner Bulletin ("Bản tin HRPartner") Button
                            Button {
                                HapticsManager.lightImpact()
                                viewModel.isBulletinSheetPresented = true
                            } label: {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: "newspaper.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(theme.primary)
                                        .frame(width: 34, height: 34)
                                        .background(Color.white.opacity(0.92))
                                        .clipShape(Circle())
                                        .overlay(
                                            Circle()
                                                .stroke(theme.topBarBorder, lineWidth: 0.8)
                                        )
                                    if viewModel.unreadBulletinCount > 0 {
                                        Text("\(min(99, viewModel.unreadBulletinCount))")
                                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                                            .contentTransition(.numericText())
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.red)
                                            .foregroundColor(.white)
                                            .clipShape(Capsule())
                                            .offset(x: 4, y: -2)
                                    }
                                }
                                .frame(minWidth: 38, minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .accessibilityLabel(HrpBulletinContract.screenTitle)
                            .accessibilityIdentifier("topbar_bulletin_button")

                            // Transfer & System Notifications Bell (hidden on legacy Prod when 404 + no unread)
                            if viewModel.shouldShowTransferNotificationBell {
                                Button {
                                    HapticsManager.lightImpact()
                                    viewModel.isNotificationSheetPresented = true
                                    Task { await viewModel.refreshTransferNotifications() }
                                } label: {
                                    ZStack(alignment: .topTrailing) {
                                        Image(systemName: "bell.fill")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(theme.primary)
                                            .frame(width: 34, height: 34)
                                            .background(Color.white.opacity(0.92))
                                            .clipShape(Circle())
                                            .overlay(
                                                Circle()
                                                    .stroke(theme.topBarBorder, lineWidth: 0.8)
                                            )
                                        if viewModel.totalNotificationBellBadgeCount > 0 {
                                            Text("\(min(99, viewModel.totalNotificationBellBadgeCount))")
                                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                                .contentTransition(.numericText())
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(Color.red)
                                                .foregroundColor(.white)
                                                .clipShape(Capsule())
                                                .offset(x: 4, y: -2)
                                        }
                                    }
                                    .frame(minWidth: 38, minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(HrpPressableButtonStyle())
                                .accessibilityLabel("Thông báo điều chuyển")
                                .accessibilityIdentifier("topbar_transfer_notifications_button")
                            }

                            // Task Reminder Alarm with Enabled Count Badge
                            Button {
                                HapticsManager.lightImpact()
                                viewModel.refreshTaskReminders()
                                viewModel.isTaskReminderSheetPresented = true
                            } label: {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: "alarm.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(theme.primary)
                                        .frame(width: 34, height: 34)
                                        .background(Color.white.opacity(0.92))
                                        .clipShape(Circle())
                                        .overlay(
                                            Circle()
                                                .stroke(theme.topBarBorder, lineWidth: 0.8)
                                        )
                                    if viewModel.enabledRemindersCount > 0 {
                                        Text("\(min(99, viewModel.enabledRemindersCount))")
                                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                                            .contentTransition(.numericText())
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.red)
                                            .foregroundColor(.white)
                                            .clipShape(Capsule())
                                            .offset(x: 4, y: -2)
                                    }
                                }
                                .frame(minWidth: 38, minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .accessibilityLabel("Nhắc việc")
                            .accessibilityIdentifier("topbar_reminder_button")
                        }

                        // Theme Selector & Logout Menu (>= 44x44pt hit target)
                        Menu {
                            Section("Giao diện màu sắc") {
                                ForEach(MiniBiThemes.all) { palette in
                                    Button {
                                        HapticsManager.selection()
                                        viewModel.selectTheme(palette)
                                    } label: {
                                        HStack {
                                            Text(palette.name)
                                            if palette.id == theme.id {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            }
                            Divider()
                            if viewModel.currentUser?.isPartner != true {
                                Button {
                                    HapticsManager.selection()
                                    viewModel.isHrpChangePasswordSheetPresented = true
                                } label: {
                                    Label("Đổi mật khẩu", systemImage: "key.fill")
                                }
                                .accessibilityIdentifier("topbar_change_password_button")
                            }
                            Button(role: .destructive) {
                                HapticsManager.warning()
                                Task { await viewModel.performLogout() }
                            } label: {
                                Label("Đăng xuất", systemImage: "rectangle.portrait.and.arrow.right")
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "ellipsis.circle.fill")
                                    .font(.subheadline)
                                Text("Menu")
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.92))
                            .foregroundColor(theme.primary)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(theme.primary.opacity(0.26), lineWidth: 0.8)
                            )
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                    }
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

            // Active Screen Content + Floating Toast Layer (does not occupy layout space or shift UI)
            ZStack(alignment: .top) {
                Group {
                    if viewModel.currentUser?.isPartner == true || viewModel.currentDestination == .partnerPortal {
                        PartnerPortalScreen(viewModel: viewModel)
                    } else {
                        switch viewModel.currentDestination {
                        case .dashboard:
                            DashboardScreen(viewModel: viewModel)
                        case .newEntry:
                            if viewModel.canAccessNewWorkerEntry {
                                DirectEntryNewWorkersScreen(viewModel: viewModel)
                            } else {
                                DashboardScreen(viewModel: viewModel)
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
                            PartnerPortalScreen(viewModel: viewModel)
                        }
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
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 4)
                    .padding(.vertical, 4)
                    .background(
                        ZStack {
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .fill(.ultraThinMaterial)
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .fill((viewModel.bannerIsError ? SemanticColors.dangerBg : SemanticColors.successBg).opacity(0.88))
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .stroke(
                                viewModel.bannerIsError ? SemanticColors.dangerBorder : SemanticColors.successBorder,
                                lineWidth: 0.8
                            )
                    )
                    .shadow(color: Color.black.opacity(0.10), radius: 12, x: 0, y: 4)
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
                .fill(SemanticColors.borderSubtle.opacity(0.85))
                .frame(height: 0.5)

            // Bottom Navigation Bar (Native HIG translucent bar, filled vs outline SF Symbols, >= 49pt height)
            HStack(spacing: 0) {
                if viewModel.currentUser?.isPartner == true {
                    let visiblePartnerTabs = viewModel.visiblePartnerTabs
                    ForEach(visiblePartnerTabs) { tab in
                        let isSelected = viewModel.selectedPartnerTab == tab
                        bottomTabBarItem(
                            title: tab.titleVi,
                            iconName: tab.tabIconName(isSelected: isSelected),
                            isSelected: isSelected,
                            primaryColor: theme.primary,
                            accessibilityId: "partner_footer_tab_\(tab.rawValue)"
                        ) {
                            if viewModel.selectedPartnerTab != tab ||
                                (tab == .account && viewModel.selectedPartnerAccountSubSection != nil) {
                                HapticsManager.selection()
                            }
                            viewModel.selectPartnerTab(tab)
                        }
                    }
                } else {
                    let visibleDestinations = viewModel.visibleMainDestinations
                    ForEach(visibleDestinations) { dest in
                        let isSelected = viewModel.currentDestination == dest
                        bottomTabBarItem(
                            title: dest.titleVi,
                            iconName: dest.tabIconName(isSelected: isSelected),
                            isSelected: isSelected,
                            primaryColor: theme.primary,
                            accessibilityId: nil
                        ) {
                            if viewModel.currentDestination != dest {
                                HapticsManager.selection()
                            }
                            viewModel.navigateTo(dest)
                        }
                    }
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
                    .scaleEffect(isSelected ? 1.04 : 1.0)
                    .animation(.spring(response: 0.26, dampingFraction: 0.78), value: isSelected)
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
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

// MARK: - Notification Drawer Sheet (PM Transfer Notifications + General Notifications)

struct NotificationDrawerSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = viewModel.selectedTheme

        NavigationStack {
            List {
                if viewModel.isLoadingTransferNotifications
                    && viewModel.transferNotifications.isEmpty
                    && viewModel.notifications.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Đang tải thông báo...")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    .padding(.vertical, 8)
                } else if viewModel.transferNotifications.isEmpty && viewModel.notifications.isEmpty {
                    Text("Chưa có thông báo mới.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                } else {
                    if !viewModel.transferNotifications.isEmpty {
                        Section("Điều chuyển nhân sự (\(viewModel.unreadTransferNotificationCount) chưa đọc)") {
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
                                                Text(item.workerDisplayName.isEmpty ? "Người lao động điều chuyển" : item.workerDisplayName)
                                                    .font(.subheadline.weight(item.isRead ? .medium : .bold))
                                                    .foregroundColor(SemanticColors.textPrimary)
                                                    .lineLimit(1)
                                                if !item.sourceProjectName.isEmpty {
                                                    Text(item.sourceProjectName)
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(theme.primaryLight)
                                                        .foregroundColor(theme.primary)
                                                        .clipShape(Capsule())
                                                        .lineLimit(1)
                                                }
                                            }
                                            if !item.actionSummary.isEmpty {
                                                Text(item.actionSummary)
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
                                await viewModel.markAllNotificationsRead()
                            }
                        }
                        .accessibilityIdentifier("notifications_mark_all_read_button")
                    }
                }
            }
            .task {
                await viewModel.refreshTransferNotifications()
            }
        }
    }
}
