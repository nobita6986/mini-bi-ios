import SwiftUI

// MARK: - Partner Portal Screen
// Renders Vendor / CTV tab content directly inside MainContainerView's shared HRP shell
// (below the fixed HRPartner Top Bar and above the role-specific Footer Bottom Bar).

struct PartnerPortalScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel

    var body: some View {
        let isVendor = viewModel.currentUser?.isVendorPartner == true

        Group {
            switch viewModel.selectedPartnerTab {
            case .overview:
                if isVendor {
                    PartnerRecruitmentScreen(viewModel: viewModel)
                } else {
                    PartnerPublicJobsRouteView(viewModel: viewModel)
                }
            case .workers:
                if isVendor {
                    PartnerWorkersScreen(viewModel: viewModel)
                } else {
                    PartnerPublicJobsRouteView(viewModel: viewModel)
                }
            case .finance:
                if isVendor {
                    PartnerFinancePlaceholderView(viewModel: viewModel)
                } else {
                    PartnerPublicJobsRouteView(viewModel: viewModel)
                }
            case .recruitment:
                PartnerPublicJobsRouteView(viewModel: viewModel)
            case .account:
                PartnerAccountTabView(viewModel: viewModel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationBarHidden(true)
    }
}

// MARK: - Vendor Finance Placeholder (Zero API Calls)

struct PartnerFinancePlaceholderView: View {
    @ObservedObject var viewModel: MiniBiViewModel

    var body: some View {
        PartnerStatusPlaceholderCard(
            theme: viewModel.selectedTheme,
            iconName: "banknote.fill",
            title: "Tài chính & Công nợ",
            message: "Tính năng theo dõi công nợ dành cho Vendor đang được phát triển và sẽ mở khi backend sẵn sàng",
            accessibilityId: "partner_finance_placeholder"
        )
    }
}

// MARK: - Partner Public Jobs Route (PR #63 / feat/ios-public-jobs-portal Integration Point)
// Clean route placeholder ready to plug straight into PR #63's Public Jobs 2D flow
// (`feat/ios-public-jobs-portal`, keyed off `viewModel.selectedPartnerPublicJobId`).
// SECURITY: Must NEVER call internal `/api/recruitment-posts`.

struct PartnerPublicJobsRouteView: View {
    @ObservedObject var viewModel: MiniBiViewModel

    var body: some View {
        PartnerStatusPlaceholderCard(
            theme: viewModel.selectedTheme,
            iconName: "megaphone.fill",
            title: "Tin tuyển dụng",
            message: "Việc đang tuyển công khai (công trình/dự án đang mở tuyển) sẽ hiển thị tại đây khi kết nối cổng công khai.",
            accessibilityId: "partner_public_jobs_placeholder"
        )
    }
}

// MARK: - Partner Account Tab (Identity + Profile / Change Password / Logout)

struct PartnerAccountTabView: View {
    @ObservedObject var viewModel: MiniBiViewModel

    var body: some View {
        Group {
            switch viewModel.selectedPartnerAccountSubSection {
            case nil:
                accountMenuContent
            case .profile:
                PartnerProfileScreen(viewModel: viewModel, onBack: {
                    viewModel.closePartnerAccountSubSection()
                })
            case .changePassword:
                PartnerChangePasswordScreen(viewModel: viewModel, onBack: {
                    viewModel.closePartnerAccountSubSection()
                })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationBarHidden(true)
    }

    private var accountMenuContent: some View {
        let theme = viewModel.selectedTheme
        let user = viewModel.currentUser
        let isVendor = user?.isVendorPartner == true
        let partnerCode = user?.partnerAccount?.partnerCode
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let headerName = viewModel.headerUserDisplayName
        let displayName = headerName.isEmpty
            ? (partnerCode.isEmpty ? "Đối tác" : partnerCode)
            : headerName
        let avatarInitial = String(displayName.prefix(1)).uppercased()
        let kindLabel = isVendor ? "Vendor" : "Cộng tác viên"

        return ScrollView {
            VStack(spacing: 14) {
                // Identity Card
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(theme.primaryLight)
                            .frame(width: 52, height: 52)
                        Text(avatarInitial.isEmpty ? "P" : avatarInitial)
                            .font(.title3.weight(.bold))
                            .foregroundColor(theme.primary)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(displayName)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .lineLimit(2)

                        HStack(spacing: 6) {
                            Text(kindLabel)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(theme.primary.opacity(0.9))
                                .clipShape(Capsule())

                            if !partnerCode.isEmpty {
                                Text("Mã: \(partnerCode)")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(SemanticColors.textMuted)
                                    .monospacedDigit()
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
                .accessibilityIdentifier("partner_account_identity_card")

                // Account Management Actions
                VStack(spacing: 0) {
                    PartnerAccountRowButton(
                        title: "Hồ sơ cá nhân",
                        iconName: "person.crop.circle",
                        iconTint: theme.primary,
                        accessibilityId: "partner_account_profile_button"
                    ) {
                        HapticsManager.selection()
                        viewModel.openPartnerAccountSubSection(.profile)
                    }

                    Divider()
                        .padding(.leading, 48)

                    PartnerAccountRowButton(
                        title: "Đổi mật khẩu",
                        iconName: "lock.rotation",
                        iconTint: theme.primary,
                        accessibilityId: "partner_account_change_password_button"
                    ) {
                        HapticsManager.selection()
                        viewModel.openPartnerAccountSubSection(.changePassword)
                    }
                }
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)

                // Destructive Logout Card
                Button(role: .destructive) {
                    HapticsManager.warning()
                    Task { await viewModel.performLogout() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 24)
                        Text("Đăng xuất")
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 0)
                    }
                    .foregroundColor(SemanticColors.dangerText)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HrpPressableButtonStyle())
                .hrpCardSurface(
                    cornerRadius: HrpDesignTokens.radiusCard,
                    borderColor: SemanticColors.dangerBorder.opacity(0.75)
                )
                .accessibilityIdentifier("partner_account_logout_button")
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background)
    }
}

// MARK: - Shared Private Helpers

private struct PartnerStatusPlaceholderCard: View {
    let theme: MiniBiThemePalette
    let iconName: String
    let title: String
    let message: String
    let accessibilityId: String

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(theme.primaryLight)
                            .frame(width: 60, height: 60)
                        Image(systemName: iconName)
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundColor(theme.primary)
                    }

                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .multilineTextAlignment(.center)

                    Text(message)
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 26)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background)
        .accessibilityIdentifier(accessibilityId)
    }
}

private struct PartnerAccountRowButton: View {
    let title: String
    let iconName: String
    let iconTint: Color
    let accessibilityId: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: iconName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(iconTint)
                    .frame(width: 24)

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SemanticColors.textPrimary)

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.textMuted)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier(accessibilityId)
    }
}
