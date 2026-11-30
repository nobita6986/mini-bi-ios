import SwiftUI

// MARK: - Partner Portal Screen
// Root screen for Vendor / CTV accounts — replaces HRP tab bar entirely.
// Vendor: Tuyển dụng + Danh sách NLĐ + Hồ sơ + Đổi MK + Đăng xuất
// CTV   : Hồ sơ + Đổi MK + Đăng xuất

struct PartnerPortalScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel

    var body: some View {
        let theme = viewModel.selectedTheme
        let user = viewModel.currentUser
        let partnerAccount = user?.partnerAccount
        let isVendor = user?.isVendorPartner ?? false
        let partnerCode = partnerAccount?.partnerCode ?? ""
        let displayName = user?.fullName.isEmpty == false ? user!.fullName : partnerCode
        let kindLabel = isVendor ? "Vendor" : "Cộng tác viên"

        NavigationView {
            List {
                // ── Header ─────────────────────────────────────────
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(theme.primaryLight)
                                .frame(width: 52, height: 52)
                            Text(String(displayName.prefix(1)).uppercased())
                                .font(.title3.weight(.bold))
                                .foregroundColor(theme.primary)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(displayName)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                            HStack(spacing: 6) {
                                Text(kindLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(theme.primary.opacity(0.85))
                                    .clipShape(Capsule())
                                Text("Mã: \(partnerCode)")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }

                // ── Vendor-only sections ────────────────────────────
                if isVendor {
                    Section("Tuyển dụng") {
                        NavigationLink {
                            PartnerRecruitmentScreen(viewModel: viewModel)
                        } label: {
                            Label("Tuyển dụng theo dự án", systemImage: "chart.bar.fill")
                        }
                        NavigationLink {
                            PartnerWorkersScreen(viewModel: viewModel)
                        } label: {
                            Label("Danh sách NLĐ", systemImage: "person.3.fill")
                        }
                    }
                }

                // ── Account section ─────────────────────────────────
                Section("Tài khoản") {
                    NavigationLink {
                        PartnerProfileScreen(viewModel: viewModel)
                    } label: {
                        Label("Hồ sơ cá nhân", systemImage: "person.crop.circle")
                    }
                    NavigationLink {
                        PartnerChangePasswordScreen(viewModel: viewModel)
                    } label: {
                        Label("Đổi mật khẩu", systemImage: "lock.rotation")
                    }
                }

                // ── Logout ──────────────────────────────────────────
                Section {
                    Button(role: .destructive) {
                        HapticsManager.warning()
                        Task { await viewModel.performLogout() }
                    } label: {
                        Label("Đăng xuất", systemImage: "rectangle.portrait.and.arrow.right")
                            .foregroundColor(SemanticColors.dangerText)
                    }
                }
            }
            .navigationTitle("Cổng đối tác")
            .navigationBarTitleDisplayMode(.large)
        }
        .navigationViewStyle(.stack)
    }
}
