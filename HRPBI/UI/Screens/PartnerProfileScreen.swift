import SwiftUI

// MARK: - Partner Profile Screen
// GET /api/partner/profile  → display + allow editing displayName, address, phone
// PATCH /api/partner/profile → optimistic-lock (expected_version), 409 → VERSION_CONFLICT

struct PartnerProfileScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    var onBack: (() -> Void)? = nil

    @State private var profile: PartnerProfile? = nil
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String? = nil
    @State private var successMessage: String? = nil

    // Editable fields
    @State private var editDisplayName = ""
    @State private var editAddress = ""
    @State private var editPhone = ""
    @State private var isEditing = false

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
                    .accessibilityIdentifier("partner_profile_back_button")
                }

                Text("Hồ sơ cá nhân")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                if !isLoading, let profile {
                    if !isEditing {
                        Button {
                            HapticsManager.selection()
                            isEditing = true
                            errorMessage = nil
                            successMessage = nil
                        } label: {
                            Text("Sửa")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(theme.primaryLight)
                                .foregroundColor(theme.primary)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("partner_profile_edit_button")
                    } else {
                        Button {
                            HapticsManager.selection()
                            KeyboardDismissal.dismiss()
                            isEditing = false
                            resetEditFields(from: profile)
                        } label: {
                            Text("Hủy")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(SemanticColors.surfaceMuted)
                                .foregroundColor(SemanticColors.textSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(isSaving)
                    }
                }
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.white)

            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.65))
                .frame(height: 0.5)

            Form {
                if isLoading {
                    Section {
                        HStack { Spacer(); ProgressView(); Spacer() }
                    }
                } else if let profile {
                    Section("Thông tin tài khoản") {
                        LabeledContent("Mã tài khoản", value: profile.partnerCode)
                        LabeledContent("Loại", value: profile.partnerKind == "VENDOR" ? "Vendor" : "Cộng tác viên")
                    }

                    Section("Thông tin liên hệ") {
                        if isEditing {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Tên hiển thị").font(.caption).foregroundColor(SemanticColors.textSecondary)
                                TextField("Tên hiển thị", text: $editDisplayName)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Địa chỉ").font(.caption).foregroundColor(SemanticColors.textSecondary)
                                TextField("Địa chỉ", text: $editAddress)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Số điện thoại").font(.caption).foregroundColor(SemanticColors.textSecondary)
                                TextField("Số điện thoại", text: $editPhone)
                                    .keyboardType(.phonePad)
                            }
                        } else {
                            LabeledContent("Tên hiển thị", value: profile.displayName.isEmpty ? "—" : profile.displayName)
                            LabeledContent("Địa chỉ", value: profile.address.isEmpty ? "—" : profile.address)
                            LabeledContent("Số điện thoại", value: profile.phone.isEmpty ? "—" : profile.phone)
                        }
                    }

                    if let err = errorMessage {
                        Section {
                            Text(err).foregroundColor(SemanticColors.dangerText).font(.caption)
                        }
                    }
                    if let ok = successMessage {
                        Section {
                            Text(ok).foregroundColor(.green).font(.caption)
                        }
                    }

                    if isEditing {
                        Section {
                            Button {
                                KeyboardDismissal.dismiss()
                                Task { await saveProfile(currentVersion: profile.version) }
                            } label: {
                                HStack {
                                    Spacer()
                                    if isSaving { ProgressView().padding(.trailing, 6) }
                                    Text("Lưu thay đổi").bold()
                                    Spacer()
                                }
                            }
                            .disabled(isSaving)
                            .foregroundColor(theme.primary)

                            Button("Hủy", role: .cancel) {
                                KeyboardDismissal.dismiss()
                                isEditing = false
                                resetEditFields(from: profile)
                            }
                            .disabled(isSaving)
                        }
                    }
                } else if let err = errorMessage {
                    Section {
                        Text(err).foregroundColor(SemanticColors.dangerText)
                        Button("Thử lại") { Task { await loadProfile() } }
                    }
                }
            }
        }
        .navigationBarHidden(true)
        .task { await loadProfile() }
    }

    // MARK: - Load
    private func loadProfile() async {
        isLoading = true
        errorMessage = nil
        let response = await viewModel.repository.httpClient.request(
            method: "GET", path: "/api/partner/profile"
        )
        isLoading = false
        guard response.isSuccess, let root = response.jsonObject,
              let profileDict = root["profile"] as? [String: Any] else {
            errorMessage = response.errorMessage ?? "Lỗi tải hồ sơ"
            return
        }
        let p = PartnerProfile(
            displayName: profileDict["display_name"] as? String ?? "",
            address:     profileDict["address"] as? String ?? "",
            phone:       profileDict["phone"] as? String ?? "",
            partnerCode: profileDict["partner_code"] as? String ?? "",
            partnerKind: profileDict["partner_kind"] as? String ?? "",
            version:     profileDict["version"] as? Int ?? 0
        )
        profile = p
        resetEditFields(from: p)
    }

    // MARK: - Save
    private func saveProfile(currentVersion: Int) async {
        isSaving = true
        errorMessage = nil
        successMessage = nil
        let idempotencyKey = UUID().uuidString
        let body: [String: Any] = [
            "display_name": editDisplayName,
            "address": editAddress,
            "phone": editPhone,
            "expected_version": currentVersion,
            "idempotency_key": idempotencyKey
        ]
        let response = await viewModel.repository.httpClient.request(
            method: "PATCH",
            path: "/api/partner/profile",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": idempotencyKey]
        )
        isSaving = false
        if response.statusCode == 409 {
            errorMessage = "Dữ liệu đã thay đổi từ thiết bị khác. Vui lòng tải lại và thử lại."
            await loadProfile()
            return
        }
        guard response.isSuccess else {
            errorMessage = response.errorMessage ?? "Lưu hồ sơ thất bại"
            return
        }
        successMessage = "Đã lưu hồ sơ thành công"
        isEditing = false
        await loadProfile()
    }

    private func resetEditFields(from p: PartnerProfile) {
        editDisplayName = p.displayName
        editAddress = p.address
        editPhone = p.phone
    }
}
