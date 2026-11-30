import SwiftUI

// MARK: - Partner Profile Screen
// GET /api/partner/profile  → display + allow editing displayName, address, phone
// PATCH /api/partner/profile → optimistic-lock (expected_version), 409 → VERSION_CONFLICT

struct PartnerProfileScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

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
                            isEditing = false
                            resetEditFields(from: profile)
                        }
                    }
                }
            } else if let err = errorMessage {
                Section {
                    Text(err).foregroundColor(SemanticColors.dangerText)
                    Button("Thử lại") { Task { await loadProfile() } }
                }
            }
        }
        .navigationTitle("Hồ sơ cá nhân")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isLoading && profile != nil && !isEditing {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Sửa") {
                        isEditing = true
                        errorMessage = nil
                        successMessage = nil
                    }
                }
            }
        }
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
