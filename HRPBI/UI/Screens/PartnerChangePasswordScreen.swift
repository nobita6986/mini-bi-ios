import SwiftUI

// MARK: - Shared Change Password Screen (HRP + Vendor/CTV)
// POST /api/auth/change-password -> body: {currentPassword, newPassword, confirmPassword}
// On success: refreshes session cookie via fetchCurrentUser() and clears sensitive state.

typealias ChangePasswordScreen = PartnerChangePasswordScreen

struct PartnerChangePasswordScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    var onBack: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var errorMessage: String? = nil
    @State private var showSuccess = false

    private func clearPasswordsInMemory() {
        currentPassword = ""
        newPassword = ""
        confirmPassword = ""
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
                            if viewModel.isChangingPassword { ProgressView().padding(.trailing, 6) }
                            Text("Đổi mật khẩu").bold()
                            Spacer()
                        }
                    }
                    .foregroundColor(theme.primary)
                    .disabled(viewModel.isChangingPassword)
                    .accessibilityIdentifier("change_password_submit_button")
                }
            }
        }
        .navigationBarHidden(true)
        .onDisappear {
            clearPasswordsInMemory()
        }
        .alert("Đổi mật khẩu thành công", isPresented: $showSuccess) {
            Button("OK") {
                clearPasswordsInMemory()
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
        let outcome = await viewModel.submitChangePassword(
            currentPassword: currentPassword,
            newPassword: newPassword,
            confirmPassword: confirmPassword
        )
        switch outcome {
        case .success:
            clearPasswordsInMemory()
            showSuccess = true
        case .validationError(let message),
             .invalidCurrentPassword(let message),
             .failure(let message, _):
            errorMessage = message
        case .sessionExpired:
            clearPasswordsInMemory()
            if let onBack {
                onBack()
            } else {
                dismiss()
            }
        }
    }
}
