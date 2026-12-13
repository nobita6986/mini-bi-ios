import SwiftUI

struct RecruitmentPostEditorSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel

    private var theme: MiniBiThemePalette { viewModel.selectedTheme }
    private var context: RecruitmentPostContext? { viewModel.recruitmentPostContext }

    private var activeProvinces: [RecruitmentPostProvinceOption] {
        (context?.provinces ?? []).filter(\.active)
    }

    private var filteredParksForSelectedProvince: [RecruitmentPostIndustrialParkOption] {
        let activeParks = (context?.industrialParks ?? []).filter(\.active)
        let provinceId = viewModel.recruitmentPostEditorProvinceId
        if provinceId.isEmpty { return activeParks }
        let matched = activeParks.filter { $0.provinceId == provinceId }
        return matched.isEmpty ? activeParks : matched
    }

    private var activeLaborTypes: [RecruitmentPostLaborTypeOption] {
        (context?.laborTypes ?? []).filter(\.active)
    }

    private var isLocationEditable: Bool {
        if case .edit = viewModel.recruitmentPostEditorMode {
            return false
        }
        return true
    }

    private var isEditMode: Bool {
        if case .edit = viewModel.recruitmentPostEditorMode {
            return true
        }
        return false
    }

    private var isMissingManagedActorPhone: Bool {
        guard !isEditMode, let context, context.hasActorPhoneField else { return false }
        let phone = context.actorPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return phone.isEmpty
    }

    private var submitButtonTitle: String {
        switch viewModel.recruitmentPostEditorMode {
        case .create: return "Đăng tin"
        case .edit: return "Lưu thay đổi"
        case .repost: return "Đăng lại"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let err = viewModel.recruitmentPostEditorError, !err.isEmpty {
                    Section {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(SemanticColors.dangerText)
                            Text(err)
                                .font(.caption.weight(.medium))
                                .foregroundColor(SemanticColors.dangerText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityIdentifier("recruitment_post_editor_error")
                }

                locationSection
                generalSection
                candidateSection
                compensationSection
                documentsSection
            }
            .navigationTitle(viewModel.recruitmentPostEditorMode.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") {
                        KeyboardDismissal.dismiss()
                        viewModel.closeRecruitmentPostEditor()
                    }
                    .disabled(viewModel.recruitmentPostEditorSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        KeyboardDismissal.dismiss()
                        Task { await viewModel.submitRecruitmentPostEditor() }
                    } label: {
                        if viewModel.recruitmentPostEditorSubmitting {
                            ProgressView()
                        } else {
                            Text(submitButtonTitle).bold()
                        }
                    }
                    .disabled(viewModel.recruitmentPostEditorSubmitting || isMissingManagedActorPhone)
                    .accessibilityIdentifier("recruitment_post_editor_submit_button")
                }
            }
        }
    }

    @ViewBuilder
    private var locationSection: some View {
        Section("Dự án & Địa điểm") {
            if isLocationEditable {
                if case .repost = viewModel.recruitmentPostEditorMode {
                    Text("Tạo tin mới từ nội dung tin đã rút (tin cũ vẫn giữ trạng thái Đã rút).")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                }
                Picker("Dự án *", selection: $viewModel.recruitmentPostEditorProjectId) {
                    ForEach(context?.managedProjects ?? [], id: \.projectId) { proj in
                        Text(proj.displayName).tag(proj.projectId)
                    }
                }
                Picker("Tỉnh / Thành phố *", selection: Binding(
                    get: { viewModel.recruitmentPostEditorProvinceId },
                    set: { newProvinceId in
                        viewModel.recruitmentPostEditorProvinceId = newProvinceId
                        let parksInProvince = (context?.industrialParks ?? []).filter {
                            $0.active && $0.provinceId == newProvinceId
                        }
                        if !parksInProvince.contains(where: { $0.industrialParkId == viewModel.recruitmentPostEditorIndustrialParkId }) {
                            viewModel.recruitmentPostEditorIndustrialParkId = parksInProvince.first?.industrialParkId ?? ""
                        }
                    }
                )) {
                    ForEach(activeProvinces) { prov in
                        Text(prov.displayName).tag(prov.provinceId)
                    }
                }
                Picker("Khu công nghiệp *", selection: $viewModel.recruitmentPostEditorIndustrialParkId) {
                    ForEach(filteredParksForSelectedProvince) { park in
                        Text(park.displayName).tag(park.industrialParkId)
                    }
                }
            } else if case .edit(_, let expectedVersion, let projectName, let parkName) = viewModel.recruitmentPostEditorMode {
                LabeledContent("Dự án", value: projectName)
                LabeledContent("Địa điểm", value: parkName)
                LabeledContent("Phiên bản", value: "v\(expectedVersion)")
            }
        }
    }

    @ViewBuilder
    private var generalSection: some View {
        Section("1. Thông tin chung") {
            TextField("Tên khách hàng / nhà máy *", text: $viewModel.recruitmentPostEditorDraft.customerName)
            TextField("Nguồn vốn (VD: Hàn Quốc, Nhật Bản...)", text: $viewModel.recruitmentPostEditorDraft.investmentOrigin)
            TextField("Ngành nghề sản xuất", text: $viewModel.recruitmentPostEditorDraft.manufacturingIndustry)
            VStack(alignment: .leading, spacing: 4) {
                Text("Mô tả công việc *")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
                TextField("Mô tả vị trí, công đoạn, yêu cầu công việc...", text: $viewModel.recruitmentPostEditorDraft.jobDescription, axis: .vertical)
                    .lineLimit(3...7)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Hình thức lao động *")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
                ForEach(activeLaborTypes) { lt in
                    multiSelectRow(
                        label: lt.displayName,
                        isSelected: viewModel.recruitmentPostEditorDraft.laborTypeKeys.contains(lt.laborTypeKey)
                    ) {
                        toggleArrayItem(&viewModel.recruitmentPostEditorDraft.laborTypeKeys, value: lt.laborTypeKey)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Môi trường làm việc")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
                ForEach(["CLEAN_ROOM", "SEMI_CLEAN_ROOM", "NORMAL_ROOM"], id: \.self) { envKey in
                    multiSelectRow(
                        label: RecruitmentPostContract.environmentTypeLabels[envKey] ?? envKey,
                        isSelected: viewModel.recruitmentPostEditorDraft.environmentTypes.contains(envKey)
                    ) {
                        toggleArrayItem(&viewModel.recruitmentPostEditorDraft.environmentTypes, value: envKey)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Tư thế làm việc")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
                ForEach(["STANDING", "SITTING"], id: \.self) { postureKey in
                    multiSelectRow(
                        label: RecruitmentPostContract.workPostureLabels[postureKey] ?? postureKey,
                        isSelected: viewModel.recruitmentPostEditorDraft.workPostures.contains(postureKey)
                    ) {
                        toggleArrayItem(&viewModel.recruitmentPostEditorDraft.workPostures, value: postureKey)
                    }
                }
            }

            Picker("Chế độ ca làm việc *", selection: $viewModel.recruitmentPostEditorDraft.shiftPattern) {
                ForEach(["DAY_ONLY", "TWO_SHIFTS", "THREE_SHIFTS", "OTHER"], id: \.self) { key in
                    Text(RecruitmentPostContract.shiftPatternLabels[key] ?? key).tag(key)
                }
            }
            TextField(
                viewModel.recruitmentPostEditorDraft.shiftPattern == "OTHER"
                    ? "Chi tiết ca làm việc *"
                    : "Chi tiết ca làm việc (tuỳ chọn)",
                text: $viewModel.recruitmentPostEditorDraft.shiftDetails
            )
            if isEditMode {
                HStack {
                    Text("Quản lý phụ trách")
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer()
                    Text(viewModel.recruitmentPostEditorDraft.managerName)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("SĐT người đăng")
                        .foregroundColor(SemanticColors.textSecondary)
                    Spacer()
                    Text(viewModel.recruitmentPostEditorDraft.managerPhone.isEmpty ? "—" : viewModel.recruitmentPostEditorDraft.managerPhone)
                        .multilineTextAlignment(.trailing)
                }
            } else {
                TextField("Quản lý phụ trách *", text: $viewModel.recruitmentPostEditorDraft.managerName)
                if let context, context.hasActorPhoneField {
                    if let actorPhone = context.actorPhone, !actorPhone.isEmpty {
                        HStack {
                            Text("SĐT người đăng")
                                .foregroundColor(SemanticColors.textSecondary)
                            Spacer()
                            Text(actorPhone)
                                .foregroundColor(SemanticColors.textPrimary)
                                .multilineTextAlignment(.trailing)
                        }
                        .accessibilityIdentifier("recruitment_post_editor_actor_phone_readonly")
                    } else {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(SemanticColors.dangerText)
                            Text("Bạn cần cập nhật Số điện thoại trong Hồ sơ cá nhân trước khi đăng tin tuyển dụng.")
                                .font(.caption.weight(.medium))
                                .foregroundColor(SemanticColors.dangerText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityIdentifier("recruitment_post_editor_actor_phone_missing_warning")
                    }
                } else {
                    TextField("SĐT quản lý *", text: $viewModel.recruitmentPostEditorDraft.managerPhone)
                        .keyboardType(.phonePad)
                }
            }
            TextField("Lịch cung ứng / phỏng vấn", text: $viewModel.recruitmentPostEditorDraft.supplyScheduleText)
            TextField("Số lượng dự kiến", text: $viewModel.recruitmentPostEditorDraft.expectedHeadcountText)
                .keyboardType(.numberPad)
        }
    }

    @ViewBuilder
    private var candidateSection: some View {
        Section("2. Yêu cầu ứng viên") {
            HStack {
                TextField("Tuổi từ (15-70)", text: $viewModel.recruitmentPostEditorDraft.ageMinText)
                    .keyboardType(.numberPad)
                Divider()
                TextField("Đến tuổi (15-70)", text: $viewModel.recruitmentPostEditorDraft.ageMaxText)
                    .keyboardType(.numberPad)
            }
            Picker("Giới tính", selection: $viewModel.recruitmentPostEditorDraft.genderRequirement) {
                ForEach(["ANY", "FEMALE", "MALE"], id: \.self) { key in
                    Text(RecruitmentPostContract.genderRequirementLabels[key] ?? key).tag(key)
                }
            }
            Picker("Học vấn", selection: $viewModel.recruitmentPostEditorDraft.educationRequirement) {
                ForEach(["NONE", "SECONDARY", "HIGH_SCHOOL"], id: \.self) { key in
                    Text(RecruitmentPostContract.educationRequirementLabels[key] ?? key).tag(key)
                }
            }
            Toggle("Yêu cầu kinh nghiệm", isOn: $viewModel.recruitmentPostEditorDraft.experienceRequired)
                .tint(theme.primary)
            if viewModel.recruitmentPostEditorDraft.experienceRequired {
                TextField("Chi tiết kinh nghiệm *", text: $viewModel.recruitmentPostEditorDraft.experienceDetails)
            }
            Toggle("Nhận lao động cũ từng làm cho KH", isOn: $viewModel.recruitmentPostEditorDraft.acceptFormerCustomerWorkers)
                .tint(theme.primary)
            TextField("Kiểm tra đầu vào", text: $viewModel.recruitmentPostEditorDraft.entryAssessmentText)
            TextField("Yêu cầu khác", text: $viewModel.recruitmentPostEditorDraft.otherRequirementsText, axis: .vertical)
                .lineLimit(2...4)
        }
    }

    @ViewBuilder
    private var compensationSection: some View {
        Section("3. Lương & Chế độ (VND)") {
            TextField("Lương cơ bản (VND)", text: $viewModel.recruitmentPostEditorDraft.baseSalaryVnd)
                .keyboardType(.numberPad)
            TextField("Điều kiện lương cơ bản", text: $viewModel.recruitmentPostEditorDraft.baseSalaryConditions)
            TextField("Thu nhập TB tối thiểu (VND)", text: $viewModel.recruitmentPostEditorDraft.averageIncomeMinVnd)
                .keyboardType(.numberPad)
            TextField("Thu nhập TB tối đa (VND)", text: $viewModel.recruitmentPostEditorDraft.averageIncomeMaxVnd)
                .keyboardType(.numberPad)
            TextField("Chuyên cần (VND)", text: $viewModel.recruitmentPostEditorDraft.attendanceBonusVnd)
                .keyboardType(.numberPad)
            TextField("Điều kiện chuyên cần", text: $viewModel.recruitmentPostEditorDraft.attendanceBonusConditions)
            TextField("Phụ cấp sinh hoạt (VND)", text: $viewModel.recruitmentPostEditorDraft.livingAllowanceVnd)
                .keyboardType(.numberPad)
            TextField("Phụ cấp thâm niên (VND)", text: $viewModel.recruitmentPostEditorDraft.seniorityAllowanceVnd)
                .keyboardType(.numberPad)
            TextField("Phụ cấp thị lực (VND)", text: $viewModel.recruitmentPostEditorDraft.eyesightAllowanceVnd)
                .keyboardType(.numberPad)
            TextField("Phụ cấp khác", text: $viewModel.recruitmentPostEditorDraft.otherAllowanceText)
            TextField("Lịch trả lương", text: $viewModel.recruitmentPostEditorDraft.salaryPaymentSchedule)

            Toggle("Có hỗ trợ ứng lương", isOn: $viewModel.recruitmentPostEditorDraft.salaryAdvanceAvailable)
                .tint(theme.primary)
            if viewModel.recruitmentPostEditorDraft.salaryAdvanceAvailable {
                TextField("Mức ứng lương (VND)", text: $viewModel.recruitmentPostEditorDraft.salaryAdvanceAmountVnd)
                    .keyboardType(.numberPad)
                TextField("Lịch ứng lương", text: $viewModel.recruitmentPostEditorDraft.salaryAdvanceSchedule)
            }

            Toggle("Có trả lương tuần", isOn: $viewModel.recruitmentPostEditorDraft.weeklySalaryAvailable)
                .tint(theme.primary)
            if viewModel.recruitmentPostEditorDraft.weeklySalaryAvailable {
                TextField("Lịch trả lương tuần", text: $viewModel.recruitmentPostEditorDraft.weeklySalaryPaymentSchedule)
            }

            Group {
                TextField("Ca ngày 8h (VND)", text: $viewModel.recruitmentPostEditorDraft.dayShift8hVnd)
                    .keyboardType(.numberPad)
                TextField("Ca ngày 11h (VND)", text: $viewModel.recruitmentPostEditorDraft.dayShift11hVnd)
                    .keyboardType(.numberPad)
                TextField("Ca đêm 8h (VND)", text: $viewModel.recruitmentPostEditorDraft.nightShift8hVnd)
                    .keyboardType(.numberPad)
                TextField("Ca đêm 11h (VND)", text: $viewModel.recruitmentPostEditorDraft.nightShift11hVnd)
                    .keyboardType(.numberPad)
                TextField("CN ngày 11h (VND)", text: $viewModel.recruitmentPostEditorDraft.sundayDay11hVnd)
                    .keyboardType(.numberPad)
                TextField("CN đêm 11h (VND)", text: $viewModel.recruitmentPostEditorDraft.sundayNight11hVnd)
                    .keyboardType(.numberPad)
                TextField("Lễ ngày 11h (VND)", text: $viewModel.recruitmentPostEditorDraft.holidayDay11hVnd)
                    .keyboardType(.numberPad)
                TextField("Lễ đêm 11h (VND)", text: $viewModel.recruitmentPostEditorDraft.holidayNight11hVnd)
                    .keyboardType(.numberPad)
            }

            Toggle("Trang bị bảo hộ (PPE)", isOn: $viewModel.recruitmentPostEditorDraft.ppeProvided)
                .tint(theme.primary)
            if viewModel.recruitmentPostEditorDraft.ppeProvided {
                TextField("Chi tiết đồ bảo hộ", text: $viewModel.recruitmentPostEditorDraft.ppeDetails)
            }
            TextField("Quyền lợi khác", text: $viewModel.recruitmentPostEditorDraft.otherBenefits, axis: .vertical)
                .lineLimit(2...4)
        }
    }

    @ViewBuilder
    private var documentsSection: some View {
        Section("4. Hồ sơ ứng tuyển") {
            Toggle("CCCD gốc & bản sao", isOn: $viewModel.recruitmentPostEditorDraft.requireOriginalCccdAndCopy)
                .tint(theme.primary)
            Toggle("Sơ yếu lý lịch công chứng", isOn: $viewModel.recruitmentPostEditorDraft.requireCertifiedResume)
                .tint(theme.primary)
            Toggle("Giấy khám sức khỏe (6 tháng)", isOn: $viewModel.recruitmentPostEditorDraft.requireHealthCertificateWithin6Months)
                .tint(theme.primary)
            Toggle("Ảnh 3x4", isOn: $viewModel.recruitmentPostEditorDraft.requirePhoto3x4)
                .tint(theme.primary)
            Toggle("Bằng cấp / chứng chỉ", isOn: $viewModel.recruitmentPostEditorDraft.requireDegreeOrCertificate)
                .tint(theme.primary)
            Toggle("Sổ BHXH", isOn: $viewModel.recruitmentPostEditorDraft.requireSocialInsuranceBook)
                .tint(theme.primary)
            Toggle("Giấy tờ khác", isOn: $viewModel.recruitmentPostEditorDraft.requireOtherDocuments)
                .tint(theme.primary)
            if viewModel.recruitmentPostEditorDraft.requireOtherDocuments {
                TextField("Chi tiết giấy tờ khác *", text: $viewModel.recruitmentPostEditorDraft.otherDocumentsText)
            }
        }
    }

    private func toggleArrayItem(_ array: inout [String], value: String) {
        if let idx = array.firstIndex(of: value) {
            array.remove(at: idx)
        } else {
            array.append(value)
        }
    }

    @ViewBuilder
    private func multiSelectRow(label: String, isSelected: Bool, onTap: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            onTap()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundColor(isSelected ? theme.primary : SemanticColors.textMuted)
                Text(label)
                    .font(.subheadline)
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
