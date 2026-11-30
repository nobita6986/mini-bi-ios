import SwiftUI

// MARK: - Partner Change Password Screen
// POST /api/auth/change-password  → body: {currentPassword, newPassword, confirmPassword}
// On success: call fetchCurrentUser() to refresh session cookie

struct PartnerChangePasswordScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    var onBack: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var showSuccess = false

    private var validationError: String? {
        if currentPassword.isEmpty { return "Vui lòng nhập mật khẩu hiện tại" }
        if newPassword.count < 8 { return "Mật khẩu mới phải có ít nhất 8 ký tự" }
        if newPassword != confirmPassword { return "Xác nhận mật khẩu không khớp" }
        return nil
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        VStack(spacing: 0) {
            // Sub-navigation header bar below fixed HRPartner Top Bar
            HStack(spacing: 10) {
                if let onBack {
                    Button {
                        HapticsManager.selection()
                        KeyboardDismissal.dismiss()
                        onBack()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .bold))
                            Text("Quay lại")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(SemanticColors.surfaceMuted)
                        .foregroundColor(SemanticColors.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("partner_change_password_back_button")
                }

                Text("Đổi mật khẩu")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)

                Spacer()
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.white)

            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.65))
                .frame(height: 0.5)

            Form {
                Section("Đổi mật khẩu") {
                    SecureField("Mật khẩu hiện tại", text: $currentPassword)
                        .textContentType(.password)
                    SecureField("Mật khẩu mới (ít nhất 8 ký tự)", text: $newPassword)
                        .textContentType(.newPassword)
                    SecureField("Xác nhận mật khẩu mới", text: $confirmPassword)
                        .textContentType(.newPassword)
                }

                if let err = errorMessage {
                    Section {
                        Text(err)
                            .foregroundColor(SemanticColors.dangerText)
                            .font(.caption)
                    }
                }

                Section {
                    Button {
                        KeyboardDismissal.dismiss()
                        Task { await changePassword() }
                    } label: {
                        HStack {
                            Spacer()
                            if isLoading { ProgressView().padding(.trailing, 6) }
                            Text("Đổi mật khẩu").bold()
                            Spacer()
                        }
                    }
                    .foregroundColor(theme.primary)
                    .disabled(isLoading)
                }
            }
        }
        .navigationBarHidden(true)
        .alert("Đổi mật khẩu thành công", isPresented: $showSuccess) {
            Button("OK") {
                if let onBack {
                    onBack()
                } else {
                    dismiss()
                }
            }
        } message: {
            Text("Mật khẩu của bạn đã được cập nhật.")
        }
    }

    private func changePassword() async {
        errorMessage = nil
        if let validErr = validationError {
            errorMessage = validErr
            return
        }
        isLoading = true
        let body: [String: Any] = [
            "currentPassword": currentPassword,
            "newPassword": newPassword,
            "confirmPassword": confirmPassword
        ]
        let response = await viewModel.repository.httpClient.request(
            method: "POST",
            path: "/api/auth/change-password",
            jsonBody: body
        )
        isLoading = false
        guard response.isSuccess else {
            errorMessage = response.errorMessage ?? "Đổi mật khẩu thất bại"
            return
        }
        // Refresh session to pick up new cookie
        _ = await viewModel.repository.fetchCurrentUser()
        showSuccess = true
    }
}
