import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Direct Entry ("Cấp mới") & Workers Management Screens
// Mirrors Android's `ui/screens/WorkersAndBackendPromptScreens.kt` 100%

public struct DirectEntryNewWorkersScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel

    @State private var activeQrScannerRowId: String?
    @State private var showBatchHistorySheet: Bool = false

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let theme = viewModel.selectedTheme

        Group {
            if !viewModel.canAccessNewWorkerEntry {
                VStack(spacing: 10) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundColor(SemanticColors.textMuted)
                    Text("Bạn không có quyền truy cập chức năng Cấp mới hồ sơ NLĐ.")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .multilineTextAlignment(.center)
                    Text("Tài khoản hiện tại không được phân quyền tạo mới và gửi hồ sơ người lao động.")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else {
                VStack(spacing: 0) {
                    // Clean Top Header (Back + Title & Row Badge + History)
                    HStack(spacing: 10) {
                        if !viewModel.visibleWorkerTabs.isEmpty {
                            Button {
                                HapticsManager.selection()
                                KeyboardDismissal.dismiss()
                                viewModel.navigateTo(.workers)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 12, weight: .bold))
                                    Text("Nhân sự")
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
                            .accessibilityIdentifier("back_to_workers_from_new_entry")
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Cấp mới hồ sơ NLĐ")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Text("\(viewModel.newWorkerDraftRows.count) dòng")
                                    .font(.caption2.weight(.bold))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(theme.primaryLight)
                                    .foregroundColor(theme.primary)
                                    .clipShape(Capsule())
                            }
                            Text("Dữ liệu đang nhập được giữ nguyên khi chuyển menu")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.successText)
                                .lineLimit(1)
                        }

                        Spacer()

                        Button {
                            HapticsManager.selection()
                            KeyboardDismissal.dismiss()
                            Task {
                                await viewModel.loadDirectEntryBatchHistory()
                                showBatchHistorySheet = true
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "clock.arrow.circlepath")
                                Text("Lịch sử")
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(theme.primaryLight)
                            .foregroundColor(theme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white)

                    Rectangle()
                        .fill(SemanticColors.borderSubtle.opacity(0.65))
                        .frame(height: 0.5)

                    ScrollView {
                        LazyVStack(spacing: 14) {
                            ForEach(Array(viewModel.newWorkerDraftRows.enumerated()), id: \.element.rowId) { index, draft in
                                NewWorkerDraftRowCard(
                                    index: index,
                                    draft: draft,
                                    viewModel: viewModel,
                                    onScanQrTap: {
                                        HapticsManager.selection()
                                        KeyboardDismissal.dismiss()
                                        activeQrScannerRowId = draft.rowId
                                    }
                                )
                            }
                        }
                        .padding(14)
                    }
                    .refreshable {
                        await viewModel.performRefreshable {
                            await viewModel.loadDirectEntryAssigneeOptions(force: true)
                        }
                    }

                    // Sticky Bottom Action Bar (`.ultraThinMaterial`)
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(SemanticColors.borderSubtle.opacity(0.65))
                            .frame(height: 0.5)

                        HStack(spacing: 10) {
                            Button {
                                HapticsManager.lightImpact()
                                KeyboardDismissal.dismiss()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                    viewModel.addNewWorkerDraftRow()
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "plus.circle.fill")
                                    Text("Thêm dòng")
                                }
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(SemanticColors.surfaceMuted)
                                .foregroundColor(SemanticColors.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())

                            let isLegacyMode = viewModel.isWorkerIdentityLegacyFallback
                            let hasLoadingLookup = !isLegacyMode && viewModel.newWorkerDraftRows.contains { $0.lookupStatus == .loading }
                            let hasReadyRow = viewModel.newWorkerDraftRows.contains { $0.isReadyForIntake(isLegacyMode: isLegacyMode) }
                            let isSaveDisabled = viewModel.isSubmittingNewWorkers || hasLoadingLookup || !hasReadyRow

                            Button {
                                HapticsManager.success()
                                KeyboardDismissal.dismiss()
                                Task {
                                    await viewModel.submitNewWorkerDraftBatch(confirmedDuplicates: false)
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if viewModel.isSubmittingNewWorkers {
                                        ProgressView().tint(.white).scaleEffect(0.85)
                                    } else {
                                        Image(systemName: "checkmark.circle.fill")
                                    }
                                    Text("Lưu cấp mới")
                                }
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(isSaveDisabled ? theme.primary.opacity(0.45) : theme.primary)
                                .foregroundColor(.white)
                                .opacity(isSaveDisabled ? 0.8 : 1.0)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .disabled(isSaveDisabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .background(.ultraThinMaterial)
                }
            }
        }
        .background(theme.background)
        .dismissKeyboardOnTapOutside()
        .onAppear {
            guard viewModel.canAccessNewWorkerEntry,
                  viewModel.currentUser?.canLoadDirectEntryCatalog == true else { return }
            if viewModel.directEntryOptions.catalogProjects.isEmpty {
                Task { await viewModel.loadDirectEntryAssigneeOptions() }
            }
        }
        .sheet(isPresented: Binding(
            get: { activeQrScannerRowId != nil },
            set: { if !$0 { activeQrScannerRowId = nil } }
        )) {
            if let rowId = activeQrScannerRowId {
                CccdQrScannerSheet { rawQr, decoded in
                    let applied = viewModel.applyScannedCccdQr(rowId: rowId, rawQr: rawQr)
                    if !applied {
                        _ = viewModel.applyDecodedCccdData(rowId: rowId, data: decoded)
                    }
                    activeQrScannerRowId = nil
                }
            }
        }
        .sheet(isPresented: $showBatchHistorySheet) {
            DirectEntryBatchHistorySheet(viewModel: viewModel)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: Binding(
            get: { viewModel.intakeProfileEditRowId != nil },
            set: { if !$0 { viewModel.closeIntakeProfileEdit() } }
        )) {
            if let editRowId = viewModel.intakeProfileEditRowId,
               let editDraft = viewModel.newWorkerDraftRows.first(where: { $0.rowId == editRowId }) {
                IntakeWorkerProfileEditSheet(viewModel: viewModel, draft: editDraft)
                    .hrpSheetPresentation(detents: [.medium, .large])
            }
        }
        .alert("Phát hiện CCCD đã tồn tại trong hệ thống", isPresented: $viewModel.showDuplicateConfirmDialog) {
            Button("Huỷ kiểm tra", role: .cancel) {
                viewModel.showDuplicateConfirmDialog = false
            }
            Button("Xác nhận vẫn lưu") {
                Task {
                    await viewModel.submitNewWorkerDraftBatch(confirmedDuplicates: true)
                }
            }
        } message: {
            let summary = viewModel.pendingDuplicateConfirmCandidates
                .map { "\($0.hoTen) (\($0.cccd) - \($0.duAn))" }
                .joined(separator: "; ")
            Text("Các hồ sơ trùng CCCD: \(summary). Bạn có chắc chắn muốn tiếp tục cấp mới?")
        }
    }
}

// MARK: - Single Draft Row Card (Mirrors Android's `WorkerMultiEntryCard` 100%)

struct NewWorkerDraftRowCard: View {
    private enum DraftCameraTarget: String, Identifiable {
        case portrait
        case cccdFront
        case cccdBack
        var id: String { rawValue }
    }

    let index: Int
    let draft: NewWorkerEntryDraft
    @ObservedObject var viewModel: MiniBiViewModel
    let onScanQrTap: () -> Void

    @State private var isExpandedExtraDetails: Bool = false
    @State private var portraitPhotoPickerItem: PhotosPickerItem?
    @State private var frontPhotoPickerItem: PhotosPickerItem?
    @State private var backPhotoPickerItem: PhotosPickerItem?
    @State private var activeCameraTarget: DraftCameraTarget?
    @State private var showProjectSearchSheet: Bool = false
    @State private var showRecruiterSearchSheet: Bool = false
    @State private var showCollaboratorSearchSheet: Bool = false
    @State private var showBankSearchSheet: Bool = false

    var body: some View {
        let theme = viewModel.selectedTheme
        let options = viewModel.directEntryOptions
        let currentSourceMode = draft.effectiveSourceMode
        let filteredRecruiters = options.catalogRecruiters.filter {
            $0.providerType.lowercased() == currentSourceMode.apiProviderType
        }
        let showCtvSourceOption = options.supportsCollaborators
            || !options.catalogCollaborators.isEmpty
            || currentSourceMode == .ctv
        let isLegacyMode = viewModel.isWorkerIdentityLegacyFallback
        let ownCccdDigits = draft.soCccd.filter { $0.isASCII && $0.isNumber }
        let skipOwnCccdLookup = !isLegacyMode && draft.allowWithoutNationalId && ownCccdDigits.isEmpty
        let showStep1PersonalForm = isLegacyMode || skipOwnCccdLookup || draft.lookupStatus == .notFound
        let showStep2AttachForm = isLegacyMode || skipOwnCccdLookup || draft.lookupStatus == .existing || draft.lookupStatus == .notFound
        let rowErrorMessage = viewModel.directEntryRowErrors[draft.rowId]

        VStack(alignment: .leading, spacing: 12) {
            // Card Header
            HStack {
                HStack(spacing: 6) {
                    Text("Người lao động #\(index + 1)")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.primary)
                    if let workerCode = draft.workerCode, !workerCode.isEmpty {
                        Text(workerCode)
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(SemanticColors.infoBg)
                            .foregroundColor(SemanticColors.infoText)
                            .clipShape(Capsule())
                    }
                    if draft.isReadyForIntake(isLegacyMode: isLegacyMode) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundColor(SemanticColors.successText)
                            .font(.caption)
                    }
                }

                Spacer()

                if viewModel.newWorkerDraftRows.count > 1 {
                    Button {
                        viewModel.removeNewWorkerDraftRow(rowId: draft.rowId)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "trash")
                            Text("Xóa")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.dangerText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(SemanticColors.dangerBg)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            // STEP 0 (TOP OF CARD): CCCD-First 12-Digit Input + QR Scanner + Lookup Status
            let isCccdLocked = !isLegacyMode && draft.lookupStatus == .existing
            HStack {
                Text("Bước 1 · Tra cứu CCCD (12 chữ số)")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                if isCccdLocked {
                    Button {
                        HapticsManager.selection()
                        KeyboardDismissal.dismiss()
                        viewModel.unlockNewWorkerDraftCccd(rowId: draft.rowId)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.open")
                            Text("Đổi CCCD")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(SemanticColors.chipSelectedBg)
                        .foregroundColor(SemanticColors.chipSelectedText)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.chipSelectedBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("unlock_cccd_button_\(draft.rowId)")
                } else {
                    Button(action: onScanQrTap) {
                        HStack(spacing: 4) {
                            Image(systemName: "qrcode.viewfinder")
                            Text("Quét QR CCCD")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(theme.primary)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            if isCccdLocked {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Số CCCD (12 chữ số, giữ số 0 đầu) *")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textMuted)
                        Text(draft.soCccd)
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundColor(SemanticColors.textSecondary)
                        Spacer()
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.surfaceMuted)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                    )
                }
            } else {
                if !isLegacyMode {
                    Toggle(
                        isOn: Binding(
                            get: { draft.allowWithoutNationalId },
                            set: { next in
                                viewModel.updateNewWorkerDraftAllowWithoutNationalId(rowId: draft.rowId, enabled: next)
                            }
                        )
                    ) {
                        Text("NLĐ chưa có CCCD riêng (Mượn CCCD)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                    }
                    .tint(theme.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(draft.allowWithoutNationalId ? SemanticColors.warningBg : Color(hex: 0xF8FAFC))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(draft.allowWithoutNationalId ? SemanticColors.warningBorder : SemanticColors.borderSubtle, lineWidth: 1)
                    )
                    .accessibilityIdentifier("direct_entry_allow_without_cccd_\(draft.rowId)")
                }

                draftTextField(
                    label: (draft.allowWithoutNationalId || (isLegacyMode && draft.isBorrowedId))
                        ? "Số CCCD riêng (không bắt buộc khi mượn CCCD)"
                        : "Số CCCD (12 chữ số, giữ số 0 đầu) *",
                    placeholder: (draft.allowWithoutNationalId || (isLegacyMode && draft.isBorrowedId))
                        ? "Để trống nếu NLĐ chưa có CCCD riêng"
                        : "Nhập hoặc dán đủ 12 chữ số CCCD",
                    value: draft.soCccd,
                    keyboard: .numberPad
                ) { val in
                    viewModel.updateNewWorkerDraftCccd(rowId: draft.rowId, rawCccd: val)
                }
            }

            // Lookup State Feedback Banner / Read-Only Profile Summary
            lookupStatusBanner(theme: theme, isLegacyMode: isLegacyMode)

            // STEP 1 (Creation Only when `.notFound` or Prod 404 Legacy Fallback)
            if showStep1PersonalForm {
                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text(isLegacyMode ? "Thông tin cá nhân" : "Tạo hồ sơ gốc mới (Thông tin cá nhân)")
                        .font(.caption.weight(.bold))
                        .foregroundColor(theme.primary)

                    draftTextField(
                        label: isLegacyMode ? "Họ và tên" : "Họ và tên *",
                        placeholder: "Nguyễn Văn A",
                        value: draft.hoTen
                    ) { val in
                        viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.hoTen = val }
                    }

                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Giới tính")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Menu {
                                Button("— Để trống —") {
                                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.gioiTinh = "" }
                                }
                                Button("Nam") {
                                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.gioiTinh = "Nam" }
                                }
                                Button("Nữ") {
                                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.gioiTinh = "Nữ" }
                                }
                                Button("Khác") {
                                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.gioiTinh = "Khác" }
                                }
                            } label: {
                                HStack {
                                    Text(draft.gioiTinh.isEmpty ? "— Để trống —" : draft.gioiTinh)
                                        .font(.caption)
                                        .foregroundColor(draft.gioiTinh.isEmpty ? SemanticColors.textMuted : SemanticColors.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textMuted)
                                }
                                .padding(10)
                                .background(Color(hex: 0xF8FAFC))
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                                )
                            }
                        }

                        draftTextField(
                            label: "Số điện thoại",
                            placeholder: "09...",
                            value: draft.sdt,
                            keyboard: .phonePad
                        ) { val in
                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.sdt = val }
                        }
                    }

                    HStack(spacing: 10) {
                        draftTextField(label: "Ngày sinh", placeholder: "dd/MM/yyyy", value: draft.ngaySinh) { val in
                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.ngaySinh = val }
                        }
                        draftTextField(label: "Ngày cấp CCCD", placeholder: "dd/MM/yyyy", value: draft.ngayCap) { val in
                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.ngayCap = val }
                        }
                    }

                    draftTextField(
                        label: "Nơi cấp CCCD",
                        placeholder: "Cục Cảnh sát QLHC về TTXH",
                        value: draft.noiCapCccd
                    ) { val in
                        viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.noiCapCccd = val }
                    }

                    draftTextField(
                        label: "Địa chỉ thường trú / quê quán",
                        placeholder: "Nhập địa chỉ...",
                        value: draft.queQuan
                    ) { val in
                        viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.queQuan = val }
                    }
                }
            }

            // STEP 2: Project Attach + Documents + Payment/Note
            if showStep2AttachForm {
                Divider()

                Text("Bước 2 · Gắn dự án & Thông tin làm việc")
                    .font(.caption.weight(.bold))
                    .foregroundColor(theme.primary)

                // PR #132 Borrowed CCCD section (Step 2 & Legacy full-profile)
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(
                        isOn: Binding(
                            get: { draft.isBorrowedId },
                            set: { next in
                                viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                    row.isBorrowedId = next
                                    if !next {
                                        row.borrowedHolderFullName = ""
                                        row.borrowedHolderCccd = ""
                                    }
                                }
                            }
                        )
                    ) {
                        Text("Mượn CCCD cho đợt làm việc này")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                    }
                    .tint(theme.primary)
                    .accessibilityIdentifier("direct_entry_is_borrowed_id_\(draft.rowId)")

                    if draft.isBorrowedId {
                        draftTextField(
                            label: "Họ tên người cho mượn CCCD *",
                            placeholder: "VD: Nguyễn Văn A",
                            value: draft.borrowedHolderFullName
                        ) { val in
                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.borrowedHolderFullName = val }
                        }

                        draftTextField(
                            label: "Số CCCD 12 số người cho mượn *",
                            placeholder: "Nhập đủ 12 chữ số (giữ số 0 đầu)",
                            value: draft.borrowedHolderCccd,
                            keyboard: .numberPad
                        ) { val in
                            let digits = String(val.filter { $0.isASCII && $0.isNumber }.prefix(12))
                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.borrowedHolderCccd = digits }
                        }

                        if let borrowedErr = draft.validateBorrowedIdFields() {
                            Text(borrowedErr)
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.warningText)
                        }
                    }
                }
                .padding(10)
                .background(draft.isBorrowedId ? SemanticColors.warningBg : Color(hex: 0xF8FAFC))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(draft.isBorrowedId ? SemanticColors.warningBorder : SemanticColors.borderSubtle, lineWidth: 1)
                )

                // PR #101 Temporary Loan ("Tăng cường tạm thời") choice when worker has eligible home candidates
                if DirectEntryService.temporaryLoanIntakeEnabled,
                   !isLegacyMode,
                   draft.lookupStatus == .existing,
                   let loanCandidates = draft.lookupProfile?.loanHomeCandidates,
                   !loanCandidates.isEmpty {
                    let isLoanSelected = draft.isTemporaryLoan
                    let selectedCandidate = loanCandidates.first(where: { $0.entryId == draft.loanHomeEntryId })
                        ?? (loanCandidates.count == 1 ? loanCandidates.first : nil)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Hình thức phân công")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)

                        HStack(spacing: 4) {
                            Button {
                                HapticsManager.selection()
                                viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                    row.assignmentKind = "STANDARD"
                                    row.loanHomeEntryId = nil
                                }
                            } label: {
                                Text("Chuyển dự án chính thức")
                                    .font(.caption.weight(!isLoanSelected ? .bold : .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 6)
                                    .background(!isLoanSelected ? Color.white : Color.clear)
                                    .foregroundColor(!isLoanSelected ? Color(hex: 0xEA580C) : SemanticColors.textSecondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .shadow(color: !isLoanSelected ? Color.black.opacity(0.05) : Color.clear, radius: 2, x: 0, y: 1)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("direct_entry_assignment_standard_\(draft.rowId)")

                            Button {
                                HapticsManager.selection()
                                viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                    row.applyTemporaryLoan(loanCandidates: loanCandidates)
                                }
                            } label: {
                                Text("Tăng cường tạm thời")
                                    .font(.caption.weight(isLoanSelected ? .bold : .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 6)
                                    .background(isLoanSelected ? Color.white : Color.clear)
                                    .foregroundColor(isLoanSelected ? Color(hex: 0xEA580C) : SemanticColors.textSecondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .shadow(color: isLoanSelected ? Color.black.opacity(0.05) : Color.clear, radius: 2, x: 0, y: 1)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("direct_entry_assignment_loan_\(draft.rowId)")
                        }
                        .padding(3)
                        .background(SemanticColors.switcherTrackBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                        if isLoanSelected {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Dự án gốc đang làm việc *")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)

                                Menu {
                                    ForEach(loanCandidates) { candidate in
                                        let startDisp = HrpDateFormatting.isoToDisplay(candidate.firstWorkDate)
                                        let labelParts = [
                                            candidate.projectName.isEmpty ? "Dự án gốc" : candidate.projectName,
                                            candidate.employeeCode.isEmpty ? nil : candidate.employeeCode,
                                            startDisp.isEmpty ? nil : "Vào: \(startDisp)"
                                        ].compactMap { $0 }
                                        Button {
                                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                                row.loanHomeEntryId = candidate.entryId
                                            }
                                        } label: {
                                            HStack {
                                                Text(labelParts.joined(separator: " · "))
                                                if candidate.entryId == selectedCandidate?.entryId {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        if let cand = selectedCandidate {
                                            let startDisp = HrpDateFormatting.isoToDisplay(cand.firstWorkDate)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(cand.projectName.isEmpty ? "Dự án gốc" : cand.projectName)
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundColor(SemanticColors.textPrimary)
                                                    .lineLimit(1)
                                                let meta = [
                                                    cand.employeeCode.isEmpty ? nil : cand.employeeCode,
                                                    startDisp.isEmpty ? nil : "Vào: \(startDisp)"
                                                ].compactMap { $0 }.joined(separator: " · ")
                                                if !meta.isEmpty {
                                                    Text(meta)
                                                        .font(.caption2.monospacedDigit())
                                                        .foregroundColor(SemanticColors.textSecondary)
                                                        .lineLimit(1)
                                                }
                                            }
                                        } else {
                                            Text("— Chọn dự án gốc đang làm việc —")
                                                .font(.caption)
                                                .foregroundColor(SemanticColors.textMuted)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.down")
                                            .font(.caption2)
                                            .foregroundColor(SemanticColors.textMuted)
                                    }
                                    .padding(10)
                                    .background(SemanticColors.chipIdleBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .accessibilityIdentifier("direct_entry_loan_home_picker_\(draft.rowId)")
                            }
                            .task(id: "\(draft.rowId)|\(loanCandidates.map(\.entryId).joined(separator: ","))") {
                                if loanCandidates.count == 1,
                                   let only = loanCandidates.first,
                                   draft.loanHomeEntryId != only.entryId {
                                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                        row.loanHomeEntryId = only.entryId
                                    }
                                }
                            }

                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "info.circle.fill")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.chipSelectedText)
                                Text("Chỉ áp dụng nhân sự nội bộ HRP đang làm việc · Không tính trùng KPI 30 ngày")
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(SemanticColors.chipSelectedText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.chipSelectedBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .padding(.vertical, 2)
                }

                // 1. Dự án *
                VStack(alignment: .leading, spacing: 4) {
                    Text("Dự án *")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    Button {
                        KeyboardDismissal.dismiss()
                        showProjectSearchSheet = true
                    } label: {
                        HStack {
                            Text(draft.duAn.isEmpty ? "— Chọn Dự án —" : draft.duAn)
                                .font(.caption)
                                .foregroundColor(draft.duAn.isEmpty ? SemanticColors.textMuted : SemanticColors.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        .padding(10)
                        .background(Color(hex: 0xF8FAFC))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                // 2. Nguồn tuyển * & Người tuyển / Vendor *
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nguồn tuyển *")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        Menu {
                            Button(WorkerSourceMode.hrpDirect.displayTitle) {
                                viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                    row.switchSourceMode(to: .hrpDirect)
                                }
                            }
                            Button(WorkerSourceMode.vendor.displayTitle) {
                                viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                    row.switchSourceMode(to: .vendor)
                                }
                            }
                            if showCtvSourceOption {
                                Button(WorkerSourceMode.ctv.displayTitle) {
                                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                        row.switchSourceMode(to: .ctv)
                                    }
                                }
                            }
                        } label: {
                            HStack {
                                Text(currentSourceMode.displayTitle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(10)
                            .background(Color(hex: 0xF8FAFC))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                    }
                    .frame(width: 126)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(currentSourceMode == .vendor ? "Nhà cung cấp (Vendor) *" : (currentSourceMode == .ctv ? "Người tuyển (HRP) *" : "Người tuyển *"))
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        Button {
                            KeyboardDismissal.dismiss()
                            showRecruiterSearchSheet = true
                        } label: {
                            HStack {
                                Text(draft.nguoiTuyen.isEmpty ? (currentSourceMode == .vendor ? "— Chọn Vendor —" : "— Chọn Người tuyển —") : draft.nguoiTuyen)
                                    .font(.caption)
                                    .foregroundColor(draft.nguoiTuyen.isEmpty ? SemanticColors.textMuted : SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(10)
                            .background(Color(hex: 0xF8FAFC))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if currentSourceMode == .ctv {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Cộng tác viên (CTV) *")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        Button {
                            KeyboardDismissal.dismiss()
                            showCollaboratorSearchSheet = true
                        } label: {
                            HStack {
                                let collabText = draft.collaboratorDisplayName.isEmpty
                                    ? (draft.collaboratorId.isEmpty ? "— Chọn Cộng tác viên (CTV) —" : draft.collaboratorId)
                                    : draft.collaboratorDisplayName
                                Text(collabText)
                                    .font(.caption)
                                    .foregroundColor(draft.collaboratorId.isEmpty ? SemanticColors.textMuted : SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(10)
                            .background(Color(hex: 0xF8FAFC))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        if options.activeCollaborators.isEmpty {
                            Text("Chưa có Cộng tác viên đang hoạt động trong danh mục.")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.warningText)
                        }
                    }
                }

                // 3. Loại hình LĐ * & Ngày bắt đầu làm việc *
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Loại hình LĐ *")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        Menu {
                            ForEach(options.catalogLaborTypes) { lt in
                                Button(lt.displayName) {
                                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                                        row.laborTypeKey = lt.laborTypeKey
                                        row.nganhNghe = lt.displayName
                                    }
                                }
                            }
                        } label: {
                            HStack {
                                Text(draft.nganhNghe.isEmpty ? "Thời vụ" : draft.nganhNghe)
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(10)
                            .background(Color(hex: 0xF8FAFC))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                    }

                    draftTextField(
                        label: "Ngày bắt đầu làm việc *",
                        placeholder: "dd/MM/yyyy",
                        value: draft.ngayVaoLam
                    ) { val in
                        viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.ngayVaoLam = val }
                    }
                }

                // 4. Trạng thái làm việc ("Đang làm" | "Đang chờ việc")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Trạng thái làm việc")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.textSecondary)
                    Menu {
                        ForEach(["Đang làm", "Đang chờ việc"], id: \.self) { st in
                            Button(st) {
                                viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.trangThai = st }
                            }
                        }
                    } label: {
                        HStack {
                            Text(draft.trangThai.isEmpty ? "Đang làm" : draft.trangThai)
                                .font(.caption)
                                .foregroundColor(SemanticColors.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        .padding(10)
                        .background(Color(hex: 0xF8FAFC))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )
                    }
                }

                Divider()

                // 5. Ảnh & giấy tờ đính kèm (Portrait + CCCD Front + CCCD Back + Contract)
                Text("Ảnh & giấy tờ đính kèm")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                // 1. Ảnh chân dung (Chụp Camera + Chọn Thư viện + Nút bỏ chọn)
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: draft.portraitFile != nil ? "checkmark.circle.fill" : "person.crop.rectangle")
                        Text(draft.portraitFile != nil ? "Đã có chân dung" : "Ảnh chân dung")
                            .lineLimit(1)
                        if draft.portraitFile != nil {
                            Spacer(minLength: 2)
                            Button {
                                portraitPhotoPickerItem = nil
                                viewModel.removeSingleAttachmentFromDraftRow(
                                    rowId: draft.rowId,
                                    docType: DirectEntryContract.docTypeWorkerPortrait
                                )
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(SemanticColors.dangerText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(draft.portraitFile != nil ? SemanticColors.successText : SemanticColors.textPrimary)

                    HStack(spacing: 4) {
                        Button {
                            activeCameraTarget = .portrait
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "camera.fill")
                                Text("Chụp")
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color.white)
                            .foregroundColor(SemanticColors.textPrimary)
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        PhotosPicker(selection: $portraitPhotoPickerItem, matching: .images) {
                            HStack(spacing: 2) {
                                Image(systemName: "photo")
                                Text("Thư viện")
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0xEBF3FB))
                            .foregroundColor(Color(hex: 0x1E6BB8))
                            .cornerRadius(6)
                        }
                    }
                }
                .padding(7)
                .background(draft.portraitFile != nil ? SemanticColors.successBg : Color(hex: 0xF1F5F9))
                .cornerRadius(8)
                .onChange(of: portraitPhotoPickerItem) { item in
                    guard let item else { return }
                    Task {
                        if let data = try? await item.loadTransferable(type: Data.self) {
                            let att = LocalAttachmentItem(
                                fileName: "chan-dung-\(Int(Date().timeIntervalSince1970)).jpg",
                                mimeType: "image/jpeg",
                                data: data
                            )
                            viewModel.addAttachmentToDraftRow(
                                rowId: draft.rowId,
                                docType: DirectEntryContract.docTypeWorkerPortrait,
                                attachment: att
                            )
                        }
                        portraitPhotoPickerItem = nil
                    }
                }

                // 2. CCCD mặt trước (Chụp Camera + Chọn Thư viện + Nút bỏ chọn)
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: draft.cccdFrontFile != nil ? "checkmark.circle.fill" : "creditcard")
                        Text(draft.cccdFrontFile != nil ? "Đã có CCCD trước" : "CCCD mặt trước")
                            .lineLimit(1)
                        if draft.cccdFrontFile != nil {
                            Spacer(minLength: 2)
                            Button {
                                frontPhotoPickerItem = nil
                                viewModel.removeSingleAttachmentFromDraftRow(
                                    rowId: draft.rowId,
                                    docType: DirectEntryContract.docTypeCccdFront
                                )
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(SemanticColors.dangerText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(draft.cccdFrontFile != nil ? SemanticColors.successText : SemanticColors.textPrimary)

                    HStack(spacing: 4) {
                        Button {
                            activeCameraTarget = .cccdFront
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "camera.fill")
                                Text("Chụp")
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color.white)
                            .foregroundColor(SemanticColors.textPrimary)
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        PhotosPicker(selection: $frontPhotoPickerItem, matching: .images) {
                            HStack(spacing: 2) {
                                Image(systemName: "photo")
                                Text("Thư viện")
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0xEBF3FB))
                            .foregroundColor(Color(hex: 0x1E6BB8))
                            .cornerRadius(6)
                        }
                    }
                }
                .padding(7)
                .background(draft.cccdFrontFile != nil ? SemanticColors.successBg : Color(hex: 0xF1F5F9))
                .cornerRadius(8)
                .onChange(of: frontPhotoPickerItem) { item in
                    guard let item else { return }
                    Task {
                        if let data = try? await item.loadTransferable(type: Data.self) {
                            let att = LocalAttachmentItem(
                                fileName: "cccd-truoc-\(Int(Date().timeIntervalSince1970)).jpg",
                                mimeType: "image/jpeg",
                                data: data
                            )
                            viewModel.addAttachmentToDraftRow(
                                rowId: draft.rowId,
                                docType: DirectEntryContract.docTypeCccdFront,
                                attachment: att
                            )
                            autoFillCccdFromAttachedImage(rowId: draft.rowId, imageData: data)
                        }
                        frontPhotoPickerItem = nil
                    }
                }

                // 3. CCCD mặt sau (Chụp Camera + Chọn Thư viện + Nút bỏ chọn)
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: draft.cccdBackFile != nil ? "checkmark.circle.fill" : "creditcard.fill")
                        Text(draft.cccdBackFile != nil ? "Đã có CCCD sau" : "CCCD mặt sau")
                            .lineLimit(1)
                        if draft.cccdBackFile != nil {
                            Spacer(minLength: 2)
                            Button {
                                backPhotoPickerItem = nil
                                viewModel.removeSingleAttachmentFromDraftRow(
                                    rowId: draft.rowId,
                                    docType: DirectEntryContract.docTypeCccdBack
                                )
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(SemanticColors.dangerText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(draft.cccdBackFile != nil ? SemanticColors.successText : SemanticColors.textPrimary)

                    HStack(spacing: 4) {
                        Button {
                            activeCameraTarget = .cccdBack
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "camera.fill")
                                Text("Chụp")
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color.white)
                            .foregroundColor(SemanticColors.textPrimary)
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        PhotosPicker(selection: $backPhotoPickerItem, matching: .images) {
                            HStack(spacing: 2) {
                                Image(systemName: "photo")
                                Text("Thư viện")
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0xEBF3FB))
                            .foregroundColor(Color(hex: 0x1E6BB8))
                            .cornerRadius(6)
                        }
                    }
                }
                .padding(7)
                .background(draft.cccdBackFile != nil ? SemanticColors.successBg : Color(hex: 0xF1F5F9))
                .cornerRadius(8)
                .onChange(of: backPhotoPickerItem) { item in
                    guard let item else { return }
                    Task {
                        if let data = try? await item.loadTransferable(type: Data.self) {
                            let att = LocalAttachmentItem(
                                fileName: "cccd-sau-\(Int(Date().timeIntervalSince1970)).jpg",
                                mimeType: "image/jpeg",
                                data: data
                            )
                            viewModel.addAttachmentToDraftRow(
                                rowId: draft.rowId,
                                docType: DirectEntryContract.docTypeCccdBack,
                                attachment: att
                            )
                            autoFillCccdFromAttachedImage(rowId: draft.rowId, imageData: data)
                        }
                        backPhotoPickerItem = nil
                    }
                }
            }

            // Danh sách ảnh Chân dung / CCCD đã chọn (kèm nút bỏ chọn giống phần Hồ sơ)
            if draft.portraitFile != nil || draft.cccdFrontFile != nil || draft.cccdBackFile != nil {
                VStack(spacing: 6) {
                    if let portrait = draft.portraitFile {
                        singleAttachmentSelectedRow(
                            label: "Ảnh chân dung",
                            attachment: portrait,
                            onRemove: {
                                portraitPhotoPickerItem = nil
                                viewModel.removeSingleAttachmentFromDraftRow(
                                    rowId: draft.rowId,
                                    docType: DirectEntryContract.docTypeWorkerPortrait
                                )
                            }
                        )
                    }
                    if let front = draft.cccdFrontFile {
                        singleAttachmentSelectedRow(
                            label: "CCCD mặt trước",
                            attachment: front,
                            onRemove: {
                                frontPhotoPickerItem = nil
                                viewModel.removeSingleAttachmentFromDraftRow(
                                    rowId: draft.rowId,
                                    docType: DirectEntryContract.docTypeCccdFront
                                )
                            }
                        )
                    }
                    if let back = draft.cccdBackFile {
                        singleAttachmentSelectedRow(
                            label: "CCCD mặt sau",
                            attachment: back,
                            onRemove: {
                                backPhotoPickerItem = nil
                                viewModel.removeSingleAttachmentFromDraftRow(
                                    rowId: draft.rowId,
                                    docType: DirectEntryContract.docTypeCccdBack
                                )
                            }
                        )
                    }
                }
            }

            ContractMultiAttachmentPickerView(
                title: "Hợp đồng lao động / Hồ sơ",
                attachments: draft.contractFiles,
                onAddAttachments: { newItems in
                    for att in newItems {
                        viewModel.addAttachmentToDraftRow(
                            rowId: draft.rowId,
                            docType: DirectEntryContract.docTypeEmploymentContract,
                            attachment: att
                        )
                    }
                },
                onRemoveAttachment: { attId in
                    viewModel.removeContractAttachmentFromDraftRow(rowId: draft.rowId, attachmentId: attId)
                }
            )

                Divider()

                // 6. Collapsible Payment & Note Details
                DisclosureGroup(isExpanded: $isExpandedExtraDetails) {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Số tài khoản (chữ không dấu / số)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                                TextField(
                                    "Nhập STK (chữ không dấu / số)",
                                    text: Binding(
                                        get: { draft.soTaiKhoan },
                                        set: { val in
                                            let sanitized = DirectEntryContract.sanitizePaymentAccountInput(val)
                                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.soTaiKhoan = sanitized }
                                        }
                                    )
                                )
                                .keyboardType(.asciiCapable)
                                .autocorrectionDisabled(true)
                                .textInputAutocapitalization(.characters)
                                .submitLabel(.done)
                                .font(.caption.monospaced())
                                .foregroundColor(SemanticColors.textPrimary)
                                .padding(9)
                                .background(Color(hex: 0xF8FAFC))
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                                )
                            }
                            draftTextField(label: "Tên chủ tài khoản", placeholder: "NGUYEN VAN A", value: draft.bankAccountHolder) { val in
                                viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.bankAccountHolder = val }
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Ngân hàng")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Button {
                                KeyboardDismissal.dismiss()
                                showBankSearchSheet = true
                            } label: {
                                HStack {
                                    Text(draft.nganHang.isEmpty ? "— Chọn Ngân hàng —" : draft.nganHang)
                                        .font(.caption)
                                        .foregroundColor(draft.nganHang.isEmpty ? SemanticColors.textMuted : SemanticColors.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textMuted)
                                }
                                .padding(10)
                                .background(Color(hex: 0xF8FAFC))
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        draftTextField(label: "Ghi chú", placeholder: "Ghi chú thêm...", value: draft.ghiChu) { val in
                            viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { $0.ghiChu = val }
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Text("Thông tin thanh toán (tài khoản ngân hàng) & ghi chú")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.primary)
                }
            }

            if let rowErrorMessage, !rowErrorMessage.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(SemanticColors.dangerText)
                    Text(rowErrorMessage)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.dangerText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg)
                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            }
        }
        .padding(14)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
        .sheet(isPresented: $showProjectSearchSheet) {
            DirectEntrySearchablePickerSheet(
                title: "Chọn Dự án",
                placeholder: "Tìm tên dự án...",
                items: options.catalogProjects.isEmpty
                    ? options.projects.map { (id: $0, label: $0) }
                    : options.catalogProjects.map { (id: $0.projectId, label: $0.displayName) },
                allowCustomInput: options.catalogProjects.isEmpty,
                onSelect: { id, label in
                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                        row.projectId = id
                        row.duAn = label
                    }
                }
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: $showRecruiterSearchSheet) {
            DirectEntrySearchablePickerSheet(
                title: currentSourceMode == .vendor ? "Chọn Nhà cung cấp (Vendor)" : "Chọn Người tuyển (HRP)",
                placeholder: "Tìm tên hoặc mã nhân sự...",
                items: filteredRecruiters.map { (id: $0.recruiterId, label: $0.label) },
                allowCustomInput: options.catalogRecruiters.isEmpty,
                onSelect: { id, label in
                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                        row.recruiterId = id
                        row.nguoiTuyen = label
                    }
                }
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: $showCollaboratorSearchSheet) {
            DirectEntrySearchablePickerSheet(
                title: "Chọn Cộng tác viên (CTV)",
                placeholder: "Tìm tên hoặc mã CTV...",
                items: options.activeCollaborators.map { (id: $0.collaboratorId, label: $0.displayName) },
                allowCustomInput: false,
                onSelect: { id, label in
                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                        row.sourceMode = .ctv
                        row.providerType = "hrp"
                        row.collaboratorId = id
                        row.collaboratorDisplayName = label
                    }
                }
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: $showBankSearchSheet) {
            DirectEntrySearchablePickerSheet(
                title: "Chọn Ngân hàng",
                placeholder: "Tìm tên ngân hàng (VCB, MB, Techcombank...)",
                items: options.catalogBanks.isEmpty
                    ? options.banks.map { (id: $0, label: $0) }
                    : options.catalogBanks.map { (id: $0.bankId, label: $0.displayName) },
                allowCustomInput: true,
                onSelect: { _, label in
                    viewModel.updateNewWorkerDraftRow(rowId: draft.rowId) { row in
                        row.nganHang = label
                    }
                }
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(item: $activeCameraTarget) { target in
            CameraPhotoCaptureSheet { capturedData in
                let ts = Int(Date().timeIntervalSince1970)
                switch target {
                case .portrait:
                    let att = LocalAttachmentItem(
                        fileName: "chup-chan-dung-\(ts).jpg",
                        mimeType: "image/jpeg",
                        data: capturedData
                    )
                    viewModel.addAttachmentToDraftRow(
                        rowId: draft.rowId,
                        docType: DirectEntryContract.docTypeWorkerPortrait,
                        attachment: att
                    )
                case .cccdFront:
                    let att = LocalAttachmentItem(
                        fileName: "chup-cccd-truoc-\(ts).jpg",
                        mimeType: "image/jpeg",
                        data: capturedData
                    )
                    viewModel.addAttachmentToDraftRow(
                        rowId: draft.rowId,
                        docType: DirectEntryContract.docTypeCccdFront,
                        attachment: att
                    )
                    autoFillCccdFromAttachedImage(rowId: draft.rowId, imageData: capturedData)
                case .cccdBack:
                    let att = LocalAttachmentItem(
                        fileName: "chup-cccd-sau-\(ts).jpg",
                        mimeType: "image/jpeg",
                        data: capturedData
                    )
                    viewModel.addAttachmentToDraftRow(
                        rowId: draft.rowId,
                        docType: DirectEntryContract.docTypeCccdBack,
                        attachment: att
                    )
                    autoFillCccdFromAttachedImage(rowId: draft.rowId, imageData: capturedData)
                }
            }
        }
    }

    private func autoFillCccdFromAttachedImage(rowId: String, imageData: Data) {
        guard let current = viewModel.newWorkerDraftRows.first(where: { $0.rowId == rowId }) else { return }
        if !viewModel.isWorkerIdentityLegacyFallback && current.lookupStatus == .existing {
            return
        }
        let needsScan = current.soCccd.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || current.hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !current.hoTen.unicodeScalars.contains(where: { $0.value > 127 })
            || current.ngaySinh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || current.gioiTinh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || current.queQuan.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || current.ngayCap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard needsScan else { return }
        Task {
            let decoded = await Task.detached(priority: .userInitiated) {
                CccdQrScannerSheet.detectCccdFromImageData(imageData)
            }.value
            guard let decoded else { return }
            _ = viewModel.applyDecodedCccdData(rowId: rowId, data: decoded, onlyEmptyFields: true)
        }
    }

    private func singleAttachmentSelectedRow(
        label: String,
        attachment: LocalAttachmentItem,
        onRemove: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "photo.fill")
                .foregroundColor(Color(hex: 0x1E6BB8))
                .font(.caption)
            Text("\(label): \(attachment.fileName)")
                .font(.caption2.weight(.medium))
                .foregroundColor(SemanticColors.textPrimary)
                .lineLimit(1)
            Spacer()
            Text(String(format: "%.0f KB", Double(attachment.fileSizeBytes) / 1024.0))
                .font(.caption2)
                .foregroundColor(SemanticColors.textMuted)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(SemanticColors.dangerText)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(hex: 0xF8FAFC))
        .cornerRadius(6)
    }

    @ViewBuilder
    private func lookupStatusBanner(theme: MiniBiThemePalette, isLegacyMode: Bool) -> some View {
        switch draft.lookupStatus {
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                    .scaleEffect(0.8)
                Text("Đang tra cứu hồ sơ gốc theo số CCCD...")
                    .font(.caption.weight(.medium))
                    .foregroundColor(SemanticColors.textSecondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.surfaceMuted)
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

        case .existing:
            let profile = draft.lookupProfile
            let isPiiRedacted = profile?.piiRedacted == true
            let displayCode = profile?.workerCode ?? draft.workerCode ?? ""
            let displayName = profile?.displayName ?? draft.hoTen
            let displayCccd = profile?.nationalId ?? profile?.nationalIdMasked ?? draft.soCccd
            let displayDob = HrpDateFormatting.isoToDisplay(isPiiRedacted ? profile?.dateOfBirth : (profile?.dateOfBirth ?? draft.ngaySinh))
            let displayGender = MiniBiViewModel.workerIdentityGenderToUi(isPiiRedacted ? profile?.gender : (profile?.gender ?? draft.gioiTinh))
            let rawPhone = profile?.phone ?? (draft.phoneMasked ? draft.maskedPhoneDisplay : (isPiiRedacted ? nil : draft.sdt))
            let isPhoneMasked = HrpMaskedPhone.isMasked(
                rawPhone,
                phoneMaskedFlag: (profile?.phoneMasked == true) || draft.phoneMasked
            )
            let trimmedRawPhone = (rawPhone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let displayPhone = trimmedRawPhone.isEmpty
                ? ""
                : HrpMaskedPhone.readOnlyDisplay(trimmedRawPhone, phoneMaskedFlag: isPhoneMasked)
            let displayAddress = isPiiRedacted ? (profile?.address ?? "") : (profile?.address ?? draft.queQuan)
            let displayIssued = HrpDateFormatting.isoToDisplay(isPiiRedacted ? profile?.nationalIdIssuedAt : (profile?.nationalIdIssuedAt ?? draft.ngayCap))
            let displayPlace = isPiiRedacted ? (profile?.nationalIdIssuedPlace ?? "") : (profile?.nationalIdIssuedPlace ?? draft.noiCapCccd)
            let activeEpisodes = profile?.activeEpisodes ?? []

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(SemanticColors.successText)
                    Text("Đã tìm thấy hồ sơ gốc")
                        .font(.caption.weight(.bold))
                        .foregroundColor(SemanticColors.successText)
                    if !displayCode.isEmpty {
                        Text(displayCode)
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white)
                            .foregroundColor(SemanticColors.successText)
                            .clipShape(Capsule())
                    }
                    Spacer()
                    if let ver = draft.profileVersion ?? profile?.version {
                        Text("v\(ver)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundColor(SemanticColors.textMuted)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayName.isEmpty ? "—" : displayName)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Text("CCCD: \(displayCccd) (chỉ đọc)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(SemanticColors.textSecondary)
                    let metaParts = [
                        displayDob.isEmpty ? nil : "NS: \(displayDob)",
                        displayGender.isEmpty ? nil : displayGender,
                        displayPhone.isEmpty ? nil : "SĐT: \(displayPhone)"
                    ].compactMap { $0 }
                    if !metaParts.isEmpty {
                        Text(metaParts.joined(separator: " · "))
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    if !displayAddress.isEmpty {
                        Text("Địa chỉ: \(displayAddress)")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                    if !displayIssued.isEmpty || !displayPlace.isEmpty {
                        Text("Cấp CCCD: \([displayIssued, displayPlace].filter { !$0.isEmpty }.joined(separator: " · "))")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                }

                if !activeEpisodes.isEmpty {
                    let projNames = activeEpisodes.map { $0.projectName.isEmpty ? $0.employeeCode : $0.projectName }.joined(separator: ", ")
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.infoText)
                        Text("Đang có \(activeEpisodes.count) đợt làm việc: \(projNames)")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(SemanticColors.infoText)
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.infoBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }

                if isPiiRedacted || profile?.allowedActions.canIntakeEdit == false {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lock.shield.fill")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.warningText)
                        Text("Hồ sơ đã có tại dự án khác — thông tin cá nhân đang ẩn để bảo mật và được giữ nguyên từ hồ sơ gốc. Hãy tiếp tục gắn vào dự án trước, sau đó có thể xem đầy đủ và cập nhật trong chi tiết NLĐ.")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(SemanticColors.warningText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.warningBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .accessibilityIdentifier("intake_cross_project_redacted_notice_\(draft.rowId)")
                }

                if profile?.allowedActions.canIntakeEdit != false && !isPiiRedacted {
                    Button {
                        HapticsManager.selection()
                        KeyboardDismissal.dismiss()
                        viewModel.openIntakeProfileEdit(rowId: draft.rowId)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "pencil")
                            Text("Sửa thông tin cá nhân")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .foregroundColor(theme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(theme.primary.opacity(0.35), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("intake_edit_profile_button_\(draft.rowId)")
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.successBg.opacity(0.75))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                    .stroke(SemanticColors.successBorder, lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

        case .notFound:
            HStack(spacing: 8) {
                Image(systemName: "person.badge.plus")
                    .foregroundColor(SemanticColors.infoText)
                Text("Chưa có hồ sơ gốc — Vui lòng nhập thông tin cá nhân bên dưới để tạo mới.")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.infoText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.infoBg)
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

        case .needsReconciliation:
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundColor(SemanticColors.warningText)
                Text(draft.reconciliationMessage ?? viewModel.workerReviewHoldGuidanceMessage())
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.warningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.warningBg)
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                    .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

        case .networkError:
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                        .foregroundColor(SemanticColors.dangerText)
                    Text(draft.lookupErrorMessage ?? "Không thể kết nối máy chủ tra cứu CCCD.")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.dangerText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    HapticsManager.selection()
                    Task { await viewModel.lookupDirectEntryDraftCccd(rowId: draft.rowId, force: true) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                        Text("Thử lại tra cứu")
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white)
                    .foregroundColor(SemanticColors.dangerText)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(SemanticColors.dangerBorder, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.dangerBg)
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

        case .idle:
            if isLegacyMode {
                Text("Đang chạy ở chế độ tương thích máy chủ hiện tại.")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
            } else if let err = draft.lookupErrorMessage, !err.isEmpty {
                Text(err)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.dangerText)
            } else {
                Text("Quét mã QR hoặc nhập đủ 12 chữ số CCCD để hệ thống rà soát hồ sơ trước khi tạo mới hoặc gắn dự án.")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textSecondary)
            }
        }
    }

    private func draftTextField(
        label: String,
        placeholder: String,
        value: String,
        keyboard: UIKeyboardType = .default,
        onChange: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(SemanticColors.textSecondary)
            TextField(
                placeholder,
                text: Binding(get: { value }, set: { onChange($0) })
            )
            .keyboardType(keyboard)
            .submitLabel(.done)
            .font(.caption)
            .foregroundColor(SemanticColors.textPrimary)
            .padding(9)
            .background(Color(hex: 0xF8FAFC))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
            )
        }
    }
}

// MARK: - Step 1b: Intentional Personal Info Edit Sheet (CCCD Strictly Read-Only)

struct IntakeWorkerProfileEditSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let draft: NewWorkerEntryDraft
    @Environment(\.dismiss) private var dismiss

    @State private var input: WorkerProfilePersonalEditInput = WorkerProfilePersonalEditInput()
    @State private var hasInitializedForm: Bool = false

    var body: some View {
        let theme = viewModel.selectedTheme
        let liveDraft = viewModel.newWorkerDraftRows.first(where: { $0.rowId == draft.rowId }) ?? draft
        let profile = liveDraft.lookupProfile
        let displayCccd = profile?.nationalId ?? profile?.nationalIdMasked ?? liveDraft.soCccd
        let displayCode = profile?.workerCode ?? liveDraft.workerCode ?? ""
        let displayVersion = liveDraft.profileVersion ?? profile?.version ?? 1
        let originalPhone = profile?.phone ?? (liveDraft.phoneMasked ? liveDraft.maskedPhoneDisplay : liveDraft.sdt)
        let isOriginalPhoneMasked = HrpMaskedPhone.isMasked(
            originalPhone,
            phoneMaskedFlag: (profile?.phoneMasked == true) || liveDraft.phoneMasked
        )

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let conflict = viewModel.intakeProfileEditConflictBanner, !conflict.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(SemanticColors.warningText)
                            Text(conflict)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.warningText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.warningBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                    }

                    if let err = viewModel.intakeProfileEditError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                    }

                    // Strictly Read-Only CCCD Banner
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Số CCCD (Chỉ đọc tại luồng cấp mới)")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            Spacer()
                            if !displayCode.isEmpty {
                                Text("\(displayCode) · v\(displayVersion)")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundColor(theme.primary)
                            }
                        }
                        HStack {
                            Image(systemName: "lock.fill")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textMuted)
                            Text(displayCccd)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    intakeField("Họ và tên *", text: $input.displayName)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Giới tính")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HStack(spacing: 8) {
                            ForEach(["Nam", "Nữ", "Khác"], id: \.self) { g in
                                let selected = input.gender.caseInsensitiveCompare(g) == .orderedSame
                                Button {
                                    input.gender = selected ? "" : g
                                } label: {
                                    Text(g)
                                        .font(.caption.weight(selected ? .bold : .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(selected ? theme.primary : SemanticColors.surfaceMuted)
                                        .foregroundColor(selected ? .white : SemanticColors.textPrimary)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    intakeField("Ngày sinh (dd/MM/yyyy)", text: $input.dateOfBirth, placeholder: "VD: 15/08/1995")
                    VStack(alignment: .leading, spacing: 4) {
                        intakeField(
                            "Số điện thoại",
                            text: $input.phone,
                            placeholder: isOriginalPhoneMasked
                                ? HrpMaskedPhone.placeholder(maskedPhone: originalPhone)
                                : "09...",
                            keyboard: .phonePad
                        )
                        if isOriginalPhoneMasked {
                            Text(HrpMaskedPhone.keepUnchangedHint)
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                    }
                    intakeField("Địa chỉ / Quê quán", text: $input.address)
                    intakeField("Ngày cấp CCCD (dd/MM/yyyy)", text: $input.nationalIdIssuedAt, placeholder: "VD: 20/10/2021")
                    intakeField("Nơi cấp CCCD", text: $input.nationalIdIssuedPlace)
                }
                .padding(14)
            }
            .background(theme.background)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Sửa thông tin cá nhân")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") {
                        viewModel.closeIntakeProfileEdit()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        KeyboardDismissal.dismiss()
                        Task {
                            let ok = await viewModel.patchIntakeWorkerProfile(rowId: draft.rowId, input: input)
                            if ok {
                                viewModel.closeIntakeProfileEdit()
                                dismiss()
                            }
                        }
                    } label: {
                        if viewModel.intakeProfileEditSaving {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Text("Lưu")
                                .fontWeight(.bold)
                        }
                    }
                    .disabled(viewModel.intakeProfileEditSaving)
                }
            }
            .onAppear {
                guard !hasInitializedForm else { return }
                hasInitializedForm = true
                let rawBaselinePhone = profile?.phone ?? (liveDraft.phoneMasked ? liveDraft.maskedPhoneDisplay : liveDraft.sdt)
                let maskedBaseline = HrpMaskedPhone.isMasked(
                    rawBaselinePhone,
                    phoneMaskedFlag: (profile?.phoneMasked == true) || liveDraft.phoneMasked
                )
                input = WorkerProfilePersonalEditInput(
                    displayName: profile?.displayName ?? liveDraft.hoTen,
                    dateOfBirth: HrpDateFormatting.isoToDisplay(profile?.dateOfBirth ?? liveDraft.ngaySinh),
                    gender: MiniBiViewModel.workerIdentityGenderToUi(profile?.gender ?? liveDraft.gioiTinh),
                    phone: maskedBaseline ? "" : (rawBaselinePhone ?? ""),
                    address: profile?.address ?? liveDraft.queQuan,
                    nationalIdIssuedAt: HrpDateFormatting.isoToDisplay(profile?.nationalIdIssuedAt ?? liveDraft.ngayCap),
                    nationalIdIssuedPlace: profile?.nationalIdIssuedPlace ?? liveDraft.noiCapCccd
                )
            }
        }
    }

    private func intakeField(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(SemanticColors.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .submitLabel(.done)
                .font(.subheadline)
                .foregroundColor(SemanticColors.textPrimary)
                .padding(10)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                )
        }
    }
}

struct DirectEntrySearchablePickerSheet: View {
    let title: String
    let placeholder: String
    let items: [(id: String, label: String)]
    let allowCustomInput: Bool
    let onSelect: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""

    var body: some View {
        let filtered = searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? items
            : items.filter {
                SalaryAdvanceContract.matchesVietnameseSearch($0.label, query: searchText) ||
                SalaryAdvanceContract.matchesVietnameseSearch($0.id, query: searchText)
            }

        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(SemanticColors.textMuted)
                    TextField(placeholder, text: $searchText)
                        .submitLabel(.search)
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textPrimary)
                }
                .padding(10)
                .background(Color(hex: 0xF8FAFC))
                .cornerRadius(10)
                .padding(12)

                List {
                    if allowCustomInput && !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && filtered.isEmpty {
                        Button {
                            KeyboardDismissal.dismiss()
                            let val = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                            onSelect(val, val)
                            dismiss()
                        } label: {
                            Text("Sử dụng giá trị: \"\(searchText.trimmingCharacters(in: .whitespacesAndNewlines))\"")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                        }
                    }

                    ForEach(Array(filtered.enumerated()), id: \.offset) { _, item in
                        Button {
                            KeyboardDismissal.dismiss()
                            onSelect(item.id, item.label)
                            dismiss()
                        } label: {
                            HStack {
                                Text(item.label)
                                    .font(.subheadline)
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
            .dismissKeyboardOnTapOutside()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        KeyboardDismissal.dismiss()
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Reusable Multi-Image + PDF Contract Picker (Camera + Photo Library + Files -> 1 PDF)

public struct ContractMultiAttachmentPickerView: View {
    public let title: String
    public let attachments: [LocalAttachmentItem]
    public let onAddAttachments: ([LocalAttachmentItem]) -> Void
    public let onRemoveAttachment: (String) -> Void

    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var isShowingCamera: Bool = false
    @State private var isShowingFileImporter: Bool = false

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                if attachments.count >= 2 {
                    Text("Ghép \(attachments.count) ảnh → 1 PDF (≤10MB)")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(SemanticColors.infoBg)
                        .foregroundColor(SemanticColors.infoText)
                        .clipShape(Capsule())
                } else if attachments.count == 1 {
                    Text("1 tệp đính kèm")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.successText)
                }
            }

            HStack(spacing: 8) {
                PhotosPicker(
                    selection: $selectedPhotoItems,
                    maxSelectionCount: 20,
                    matching: .images
                ) {
                    HStack(spacing: 4) {
                        Image(systemName: "photo.stack")
                        Text("Chọn nhiều ảnh")
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: 0xEBF3FB))
                    .foregroundColor(Color(hex: 0x1E6BB8))
                    .cornerRadius(8)
                }
                .onChange(of: selectedPhotoItems) { newItems in
                    guard !newItems.isEmpty else { return }
                    Task {
                        var loaded: [LocalAttachmentItem] = []
                        for (idx, item) in newItems.enumerated() {
                            if let data = try? await item.loadTransferable(type: Data.self) {
                                loaded.append(
                                    LocalAttachmentItem(
                                        fileName: "anh-hop-dong-\(Int(Date().timeIntervalSince1970))-\(idx + 1).jpg",
                                        mimeType: "image/jpeg",
                                        data: data
                                    )
                                )
                            }
                        }
                        if !loaded.isEmpty {
                            onAddAttachments(loaded)
                        }
                        selectedPhotoItems = []
                    }
                }

                Button {
                    isShowingCamera = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "camera.fill")
                        Text("Chụp thêm")
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: 0xF1F5F9))
                    .foregroundColor(SemanticColors.textPrimary)
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)

                Button {
                    isShowingFileImporter = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.badge.plus")
                        Text("Tệp PDF/Ảnh")
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: 0xF1F5F9))
                    .foregroundColor(SemanticColors.textPrimary)
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }

            // Selected Attachments List with Remove button
            if !attachments.isEmpty {
                VStack(spacing: 6) {
                    ForEach(Array(attachments.enumerated()), id: \.element.id) { idx, att in
                        HStack(spacing: 8) {
                            Image(systemName: att.isPdf ? "doc.richtext.fill" : "photo.fill")
                                .foregroundColor(att.isPdf ? SemanticColors.dangerText : Color(hex: 0x1E6BB8))
                                .font(.caption)
                            Text("Trang \(idx + 1): \(att.fileName)")
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text(String(format: "%.0f KB", Double(att.fileSizeBytes) / 1024.0))
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                            Button {
                                onRemoveAttachment(att.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(SemanticColors.dangerText)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0xF8FAFC))
                        .cornerRadius(6)
                    }
                }
            }
        }
        .sheet(isPresented: $isShowingCamera) {
            CameraPhotoCaptureSheet { capturedData in
                let att = LocalAttachmentItem(
                    fileName: "chup-hop-dong-\(Int(Date().timeIntervalSince1970)).jpg",
                    mimeType: "image/jpeg",
                    data: capturedData
                )
                onAddAttachments([att])
            }
        }
        .fileImporter(
            isPresented: $isShowingFileImporter,
            allowedContentTypes: [.pdf, .image],
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result else { return }
            var loaded: [LocalAttachmentItem] = []
            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    let ext = url.pathExtension.lowercased()
                    let mime = ext == "pdf" ? "application/pdf" : (ext == "png" ? "image/png" : "image/jpeg")
                    loaded.append(
                        LocalAttachmentItem(
                            fileName: url.lastPathComponent,
                            mimeType: mime,
                            data: data
                        )
                    )
                }
            }
            if !loaded.isEmpty {
                onAddAttachments(loaded)
            }
        }
    }
}

// MARK: - Camera Photo Capture Sheet

public struct CameraPhotoCaptureSheet: UIViewControllerRepresentable {
    public let preferredCameraDevice: UIImagePickerController.CameraDevice
    public let onPhotoCaptured: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    public init(
        preferredCameraDevice: UIImagePickerController.CameraDevice = .rear,
        onPhotoCaptured: @escaping (Data) -> Void
    ) {
        self.preferredCameraDevice = preferredCameraDevice
        self.onPhotoCaptured = onPhotoCaptured
    }

    public func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
            if UIImagePickerController.isCameraDeviceAvailable(preferredCameraDevice) {
                picker.cameraDevice = preferredCameraDevice
            }
        } else {
            picker.sourceType = .photoLibrary
        }
        picker.delegate = context.coordinator
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPhotoCaptureSheet
        init(parent: CameraPhotoCaptureSheet) { self.parent = parent }

        public func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage,
               let data = image.jpegData(compressionQuality: 0.85) {
                parent.onPhotoCaptured(data)
            }
            parent.dismiss()
        }

        public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Direct Entry Batch History Sheet

struct DirectEntryBatchHistorySheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if viewModel.directEntryHistoryBatches.isEmpty {
                    Text("Chưa có lịch sử lô cấp mới.")
                        .foregroundColor(SemanticColors.textSecondary)
                } else {
                    ForEach(viewModel.directEntryHistoryBatches) { batch in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Lô #\(batch.batchId)")
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                Text(batch.status)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.successText)
                            }
                            Text("Tổng dòng: \(batch.totalRows) · Đã duyệt: \(batch.approvedRows) · Chờ: \(batch.pendingRows)")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                            Text("Thời gian: \(WorkReportsContract.formatIsoDateTimeVi(batch.createdAt))")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Lịch sử lô cấp mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Operational Image Lightbox (`1x–4x` Zoom, Pan & `90°` Rotation — PR #145)

public struct HrpImageLightboxTransform: Equatable, Sendable {
    public static let minZoom: CGFloat = 1.0
    public static let maxZoom: CGFloat = 4.0
    public static let stepZoom: CGFloat = 0.5

    public private(set) var zoomScale: CGFloat
    public private(set) var rotationDegrees: Int
    public private(set) var panOffset: CGSize

    public init(
        zoomScale: CGFloat = 1.0,
        rotationDegrees: Int = 0,
        panOffset: CGSize = .zero
    ) {
        let clamped = Self.clampZoom(zoomScale)
        self.zoomScale = clamped
        let normalizedRot = ((rotationDegrees % 360) + 360) % 360
        self.rotationDegrees = normalizedRot
        self.panOffset = clamped > 1.001 ? panOffset : .zero
    }

    public var isDefault: Bool {
        abs(zoomScale - 1.0) < 0.001 && rotationDegrees == 0 && panOffset == .zero
    }

    public static func clampZoom(_ raw: CGFloat) -> CGFloat {
        guard raw.isFinite else { return minZoom }
        return min(maxZoom, max(minZoom, raw))
    }

    public mutating func setZoom(_ raw: CGFloat) {
        zoomScale = Self.clampZoom(raw)
        if zoomScale <= 1.001 {
            panOffset = .zero
        }
    }

    public mutating func zoomIn() {
        setZoom(zoomScale + Self.stepZoom)
    }

    public mutating func zoomOut() {
        setZoom(zoomScale - Self.stepZoom)
    }

    public mutating func toggleDoubleTapZoom() {
        if zoomScale > 1.05 {
            setZoom(1.0)
        } else {
            setZoom(2.0)
        }
    }

    public mutating func rotate90() {
        rotationDegrees = ((rotationDegrees + 90) % 360 + 360) % 360
    }

    public mutating func setPanOffset(_ offset: CGSize) {
        panOffset = zoomScale > 1.001 ? offset : .zero
    }

    public mutating func reset() {
        zoomScale = 1.0
        rotationDegrees = 0
        panOffset = .zero
    }
}

public struct HrpOperationalImageLightboxView: View {
    public let image: UIImage
    public let title: String
    public let onClose: () -> Void

    @State private var transform = HrpImageLightboxTransform()
    @State private var activePinchMultiplier: CGFloat = 1.0
    @State private var activeDragDelta: CGSize = .zero

    public init(
        image: UIImage,
        title: String = "Xem ảnh đính kèm",
        onClose: @escaping () -> Void
    ) {
        self.image = image
        self.title = title
        self.onClose = onClose
    }

    private var effectiveZoom: CGFloat {
        HrpImageLightboxTransform.clampZoom(transform.zoomScale * activePinchMultiplier)
    }

    private var effectiveOffset: CGSize {
        guard effectiveZoom > 1.001 else { return .zero }
        return CGSize(
            width: transform.panOffset.width + activeDragDelta.width,
            height: transform.panOffset.height + activeDragDelta.height
        )
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GeometryReader { geo in
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .rotationEffect(.degrees(Double(transform.rotationDegrees)))
                    .scaleEffect(effectiveZoom)
                    .offset(effectiveOffset)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        HapticsManager.selection()
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                            transform.toggleDoubleTapZoom()
                        }
                    }
                    .gesture(
                        SimultaneousGesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    activePinchMultiplier = value
                                }
                                .onEnded { value in
                                    transform.setZoom(transform.zoomScale * value)
                                    activePinchMultiplier = 1.0
                                },
                            DragGesture()
                                .onChanged { value in
                                    if transform.zoomScale > 1.001 {
                                        activeDragDelta = value.translation
                                    }
                                }
                                .onEnded { value in
                                    if transform.zoomScale > 1.001 {
                                        transform.setPanOffset(
                                            CGSize(
                                                width: transform.panOffset.width + value.translation.width,
                                                height: transform.panOffset.height + value.translation.height
                                            )
                                        )
                                    }
                                    activeDragDelta = .zero
                                }
                        )
                    )
            }

            VStack {
                HStack(spacing: 12) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        HapticsManager.selection()
                        onClose()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                            Text("Đóng")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.18))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("operational_lightbox_close_button")
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Color.black.opacity(0.65))

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        HapticsManager.selection()
                        withAnimation(.easeInOut(duration: 0.15)) {
                            transform.zoomOut()
                        }
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(transform.zoomScale > 1.001 ? 0.2 : 0.08))
                            .foregroundColor(.white.opacity(transform.zoomScale > 1.001 ? 1 : 0.4))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(transform.zoomScale <= 1.001)
                    .accessibilityIdentifier("operational_lightbox_zoom_out_button")

                    Text("\(Int((effectiveZoom * 100).rounded()))%")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(minWidth: 44)

                    Button {
                        HapticsManager.selection()
                        withAnimation(.easeInOut(duration: 0.15)) {
                            transform.zoomIn()
                        }
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(transform.zoomScale < 3.999 ? 0.2 : 0.08))
                            .foregroundColor(.white.opacity(transform.zoomScale < 3.999 ? 1 : 0.4))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(transform.zoomScale >= 3.999)
                    .accessibilityIdentifier("operational_lightbox_zoom_in_button")

                    Rectangle()
                        .fill(Color.white.opacity(0.25))
                        .frame(width: 1, height: 22)

                    Button {
                        HapticsManager.selection()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            transform.rotate90()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "rotate.right")
                            Text("Xoay 90°")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 11)
                        .frame(height: 36)
                        .background(Color.white.opacity(0.2))
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("operational_lightbox_rotate_button")

                    Button {
                        HapticsManager.selection()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            transform.reset()
                        }
                    } label: {
                        Text("Đặt lại")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 11)
                            .frame(height: 36)
                            .background(Color.white.opacity(transform.isDefault ? 0.08 : 0.2))
                            .foregroundColor(.white.opacity(transform.isDefault ? 0.4 : 1))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(transform.isDefault)
                    .accessibilityIdentifier("operational_lightbox_reset_button")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.75))
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                )
                .padding(.bottom, 16)
            }
        }
    }
}

// MARK: - Authenticated Remote Image View (Loads Backend Image Bytes with Session Cookie)

public struct AuthenticatedRemoteImageView: View {
    public let path: String
    public let maxHeight: CGFloat
    public let contentMode: ContentMode
    public let previewTitle: String

    @State private var loadedImage: UIImage?
    @State private var isLoading: Bool = false
    @State private var loadFailed: Bool = false
    @State private var showFullPreview: Bool = false

    public init(
        path: String,
        maxHeight: CGFloat = 180,
        contentMode: ContentMode = .fit,
        previewTitle: String = "Xem ảnh đính kèm"
    ) {
        self.path = path
        self.maxHeight = maxHeight
        self.contentMode = contentMode
        self.previewTitle = previewTitle
    }

    public var body: some View {
        Group {
            if let img = loadedImage {
                Button {
                    HapticsManager.selection()
                    showFullPreview = true
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                            .frame(maxWidth: .infinity, maxHeight: maxHeight)
                            .clipped()
                            .background(Color(hex: 0xF8FAFC))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )

                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                            Text("Phóng to · Xoay")
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Capsule())
                        .padding(6)
                    }
                }
                .buttonStyle(.plain)
                .fullScreenCover(isPresented: $showFullPreview) {
                    HrpOperationalImageLightboxView(
                        image: img,
                        title: previewTitle,
                        onClose: { showFullPreview = false }
                    )
                }
            } else if isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.85)
                    Text("Đang tải ảnh từ hệ thống...")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: min(maxHeight, 100))
                .background(Color(hex: 0xF8FAFC))
                .cornerRadius(8)
            } else if loadFailed {
                HStack(spacing: 6) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .foregroundColor(SemanticColors.textMuted)
                    Text("Không tải được ảnh xem trước")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                    Spacer()
                    Button("Thử lại") {
                        Task { await loadRemoteImage(forceReload: true) }
                    }
                    .font(.caption2.weight(.bold))
                }
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(Color(hex: 0xF8FAFC))
                .cornerRadius(8)
            } else {
                Color.clear.frame(height: 1)
            }
        }
        .task(id: path) {
            await loadRemoteImage(forceReload: false)
        }
    }

    private func loadRemoteImage(forceReload: Bool) async {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            loadedImage = nil
            isLoading = false
            loadFailed = false
            return
        }
        isLoading = true
        loadFailed = false
        let res = await BackendHttpClient.shared.fetchBinaryData(path: trimmed, useCache: !forceReload)
        isLoading = false
        if res.isSuccess && !res.rawData.isEmpty, let uiImg = UIImage(data: res.rawData) {
            loadedImage = uiImg
            loadFailed = false
        } else {
            loadedImage = nil
            loadFailed = true
        }
    }
}

// MARK: - Workers Management Screen ("Nhân sự")

private struct WorkerScopeTabItem: Identifiable, Hashable {
    let key: String
    let label: String
    var id: String { key }
}

public struct WorkersScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @State private var exportedShareUrl: URL?
    @State private var showFilterSheet: Bool = false
    @State private var workerRecruiterFilterId: String = ""
    @State private var workerRecruiterFilterLabel: String = ""

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    public static func compactWorkerStatusLabel(_ rawStatus: String) -> String {
        let trimmed = rawStatus.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "đang làm việc":
            return "Đang làm"
        case "đã nghỉ việc":
            return "Đã nghỉ"
        default:
            return trimmed
        }
    }

    private var activeFilterCount: Int {
        var count = 0
        if viewModel.workerSourceFilter != .all { count += 1 }
        if !viewModel.workerStatusFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { count += 1 }
        if !viewModel.workerProjectFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { count += 1 }
        if !workerRecruiterFilterId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { count += 1 }
        if viewModel.workerBorrowedIdOnly { count += 1 }
        return count
    }

    private var filteredWorkers: [WorkerItem] {
        let recFilter = workerRecruiterFilterId.trimmingCharacters(in: .whitespacesAndNewlines)
        let recLabelFilter = workerRecruiterFilterLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !recFilter.isEmpty || !recLabelFilter.isEmpty else {
            return viewModel.workers
        }
        return viewModel.workers.filter { worker in
            if !recFilter.isEmpty && worker.recruiterId.caseInsensitiveCompare(recFilter) == .orderedSame {
                return true
            }
            if !recLabelFilter.isEmpty
                && SalaryAdvanceContract.matchesVietnameseSearch(worker.nguoiTuyen, query: recLabelFilter) {
                return true
            }
            return false
        }
    }

    public var body: some View {
        let theme = viewModel.selectedTheme
        let visibleTabs = viewModel.visibleWorkerTabs
        let scopeItems = visibleTabs.map { WorkerScopeTabItem(key: $0.key, label: $0.label) }
        let displayedWorkers = filteredWorkers
        let handoffsActionableCount = viewModel.crmHandoffs?.actionableTotalCount ?? 0

        Group {
            if viewModel.salaryAdvanceSheetOpen {
                SalaryAdvanceWorkspaceView(viewModel: viewModel)
            } else if visibleTabs.isEmpty {
                if viewModel.canAccessNewWorkerEntry {
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(theme.primaryLight)
                                .frame(width: 56, height: 56)
                            Image(systemName: "person.badge.plus")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundColor(theme.primary)
                        }

                        Text("Cấp mới hồ sơ nhân sự")
                            .font(.headline)
                            .foregroundColor(SemanticColors.textPrimary)
                            .multilineTextAlignment(.center)

                        Text("Tài khoản của bạn được phân quyền tạo mới hồ sơ người lao động. Bấm nút bên dưới để mở biểu mẫu nhập liệu.")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textSecondary)
                            .multilineTextAlignment(.center)

                        Button {
                            HapticsManager.selection()
                            KeyboardDismissal.dismiss()
                            viewModel.navigateTo(.newEntry)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .bold))
                                Text("Cấp mới")
                                    .font(.subheadline.weight(.bold))
                            }
                            .padding(.horizontal, 22)
                            .frame(minHeight: 38, maxHeight: 38)
                            .background(theme.primary)
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("go_to_new_entry_from_workers")
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "lock.shield")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundColor(SemanticColors.textMuted)
                        Text("Bạn không có quyền truy cập danh mục người lao động.")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .multilineTextAlignment(.center)
                        Text("Tài khoản hiện tại không được phân quyền xem các phạm vi người lao động.")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(24)
                }
            } else {
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        // Row 1: Visual Calm Underline Scope Tabs
                        if let firstScope = scopeItems.first {
                            let scopeBinding = Binding<WorkerScopeTabItem>(
                                get: {
                                    scopeItems.first(where: { $0.key == viewModel.selectedWorkerScope }) ?? firstScope
                                },
                                set: { next in
                                    KeyboardDismissal.dismiss()
                                    viewModel.selectWorkerScope(next.key)
                                }
                            )
                            HrpUnderlineTabs(
                                items: scopeItems,
                                selection: scopeBinding,
                                title: { $0.label },
                                accentColor: Color(hex: 0xEA580C),
                                scrollable: scopeItems.count > 3,
                                accessibilityIdPrefix: "worker_scope_tab"
                            )
                        }

                        // Row 2: Single Tonal Search Bar (#F1F3F7) with Integrated Filter Button + Compact Secondary "Ứng lương"
                        HStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(SemanticColors.textMuted)

                                TextField("Tìm tên, mã NLĐ, CCCD, SĐT...", text: $viewModel.workerSearchQuery)
                                    .submitLabel(.search)
                                    .font(.subheadline)
                                    .foregroundColor(SemanticColors.textPrimary)
                                    .onSubmit {
                                        KeyboardDismissal.dismiss()
                                        Task { await viewModel.loadWorkers(resetPage: true) }
                                    }

                                if !viewModel.workerSearchQuery.isEmpty {
                                    Button {
                                        viewModel.workerSearchQuery = ""
                                        Task { await viewModel.loadWorkers(resetPage: true) }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 14))
                                            .foregroundColor(SemanticColors.textMuted)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Xóa từ khóa tìm kiếm")
                                }

                                Rectangle()
                                    .fill(SemanticColors.cardHairline)
                                    .frame(width: 1, height: 18)

                                Button {
                                    HapticsManager.selection()
                                    KeyboardDismissal.dismiss()
                                    showFilterSheet = true
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "slider.horizontal.3")
                                            .font(.system(size: 12, weight: .semibold))
                                        Text("Bộ lọc")
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                        if activeFilterCount > 0 {
                                            Text("\(activeFilterCount)")
                                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Color(hex: 0xEA580C))
                                                .foregroundColor(.white)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    .foregroundColor(activeFilterCount > 0 ? Color(hex: 0xEA580C) : SemanticColors.textPrimary)
                                    .padding(.leading, 2)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("workers_filter_sheet_button")
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 40)
                            .background(Color(hex: 0xF1F3F7))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                            if viewModel.canShowSalaryAdvanceEntryButton {
                                Button {
                                    HapticsManager.selection()
                                    KeyboardDismissal.dismiss()
                                    Task { await viewModel.openSalaryAdvanceSheet() }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "banknote")
                                            .font(.system(size: 13, weight: .semibold))
                                        Text("Ứng lương")
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                        if viewModel.salaryAdvancePmBadgeCount > 0 {
                                            Text("\(viewModel.salaryAdvancePmBadgeCount)")
                                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Color(hex: 0xEA580C))
                                                .foregroundColor(.white)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .frame(height: 40)
                                    .background(SemanticColors.chipSelectedBg)
                                    .foregroundColor(SemanticColors.chipSelectedText)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(SemanticColors.chipSelectedBorder, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(HrpPressableButtonStyle())
                                .accessibilityIdentifier("salary_advance_open_button")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white)

                        // Quick Filter Chip Bar (PR #132 Borrowed CCCD filter)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                HrpTonalChip(
                                    title: "Đang mượn CCCD",
                                    isSelected: viewModel.workerBorrowedIdOnly
                                ) {
                                    HapticsManager.selection()
                                    KeyboardDismissal.dismiss()
                                    viewModel.selectWorkerBorrowedIdOnly(!viewModel.workerBorrowedIdOnly)
                                }
                                .accessibilityIdentifier("workers_filter_borrowed_id_chip")
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 8)
                        }
                        .background(Color.white)

                        Rectangle()
                            .fill(SemanticColors.cardHairline)
                            .frame(height: 0.5)

                        // Workers List
                        ScrollView {
                            VStack(spacing: 10) {
                                // Contextual Quick Pills (QLDA CRM Handoffs + Transfer Notifications / Deep-Link)
                                if handoffsActionableCount > 0 {
                                    Button {
                                        HapticsManager.selection()
                                        KeyboardDismissal.dismiss()
                                        viewModel.isCrmHandoffsSheetPresented = true
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: "person.2.wave.2.fill")
                                                .font(.caption.weight(.bold))
                                            Text("Có \(handoffsActionableCount) bàn giao CRM / tranh chấp cần QLDA xử lý")
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption2.weight(.bold))
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                        .background(SemanticColors.chipSelectedBg)
                                        .foregroundColor(SemanticColors.chipSelectedText)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(SemanticColors.chipSelectedBorder, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("workers_crm_handoffs_quick_pill")
                                }

                                if viewModel.unreadTransferNotificationCount > 0 {
                                    Button {
                                        HapticsManager.selection()
                                        viewModel.isNotificationSheetPresented = true
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: "bell.badge.fill")
                                                .font(.caption.weight(.bold))
                                            Text("Có \(viewModel.unreadTransferNotificationCount) thông báo điều chuyển / tăng cường chưa đọc")
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption2.weight(.bold))
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                        .background(SemanticColors.warningBg)
                                        .foregroundColor(SemanticColors.warningText)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("workers_transfer_notification_pill")
                                }

                                if viewModel.activeTransferDeepLinkEntryId != nil {
                                    HStack(spacing: 8) {
                                        Image(systemName: "arrow.triangle.swap")
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(SemanticColors.infoText)
                                        Text("Đang lọc đợt làm việc từ thông báo điều chuyển")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(SemanticColors.infoText)
                                        Spacer()
                                        Button("Xem tất cả") {
                                            HapticsManager.selection()
                                            Task { await viewModel.clearTransferDeepLinkFilter() }
                                        }
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(theme.primary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(SemanticColors.infoBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }

                                if let errMsg = viewModel.transferDeepLinkErrorBanner, !errMsg.isEmpty {
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "lock.shield.fill")
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.dangerText)
                                        Text(errMsg)
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(SemanticColors.dangerText)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer()
                                        Button {
                                            viewModel.transferDeepLinkErrorBanner = nil
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.caption2.weight(.bold))
                                                .foregroundColor(SemanticColors.dangerText)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(SemanticColors.dangerBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }

                                if viewModel.isLoadingWorkers && displayedWorkers.isEmpty {
                                    VStack(spacing: 10) {
                                        ForEach(0..<3, id: \.self) { _ in
                                            HStack(spacing: 10) {
                                                Circle()
                                                    .fill(SemanticColors.chipIdleBg)
                                                    .frame(width: 36, height: 36)
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text("Nguyễn Văn A")
                                                        .font(.subheadline.weight(.semibold))
                                                    Text("NLD-00001 · HRP · Thời vụ")
                                                        .font(.caption)
                                                }
                                                Spacer()
                                                Text("Đang làm")
                                                    .font(.caption2.weight(.bold))
                                            }
                                            .padding(14)
                                            .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
                                        }
                                    }
                                    .redacted(reason: .placeholder)
                                } else if displayedWorkers.isEmpty {
                                    VStack(spacing: 8) {
                                        Image(systemName: "person.3")
                                            .font(.system(size: 28))
                                            .foregroundColor(SemanticColors.textMuted)
                                        Text("Không tìm thấy hồ sơ người lao động phù hợp.")
                                            .font(.subheadline)
                                            .foregroundColor(SemanticColors.textSecondary)
                                            .multilineTextAlignment(.center)
                                        if activeFilterCount > 0 {
                                            Button("Xóa bộ lọc") {
                                                viewModel.workerSourceFilter = .all
                                                viewModel.workerStatusFilter = ""
                                                viewModel.workerProjectFilter = ""
                                                viewModel.workerBorrowedIdOnly = false
                                                workerRecruiterFilterId = ""
                                                workerRecruiterFilterLabel = ""
                                                Task { await viewModel.loadWorkers(resetPage: true) }
                                            }
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(Color(hex: 0xEA580C))
                                        }
                                    }
                                    .padding(.vertical, 36)
                                } else {
                                    LazyVStack(spacing: 10) {
                                        ForEach(displayedWorkers) { worker in
                                            workerRowCard(worker: worker, theme: theme)
                                        }
                                    }

                                    if viewModel.workersHasMore {
                                        HrpLoadMoreButton(
                                            title: "Tải thêm nhân sự",
                                            loadedCount: viewModel.workers.count,
                                            totalCount: viewModel.workersTotalCount > 0 ? viewModel.workersTotalCount : nil,
                                            isLoading: viewModel.isLoadingMoreWorkers,
                                            theme: theme
                                        ) {
                                            Task { await viewModel.loadMoreWorkers() }
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.top, 10)
                            .padding(.bottom, viewModel.canAccessNewWorkerEntry ? 84 : 24)
                        }
                        .refreshable {
                            await viewModel.performRefreshable {
                                await viewModel.loadWorkers(resetPage: true, force: true)
                                if viewModel.visibleWorkerTabs.contains(where: { $0.key == "managed" }) {
                                    await viewModel.loadCrmHandoffs()
                                }
                            }
                        }
                    }

                    // Bottom-right Compact FAB ("+ Cấp mới")
                    if viewModel.canAccessNewWorkerEntry {
                        HrpCompactFab(
                            title: "Cấp mới",
                            systemImage: "plus",
                            accessibilityId: "go_to_new_entry_from_workers"
                        ) {
                            KeyboardDismissal.dismiss()
                            viewModel.navigateTo(.newEntry)
                        }
                        .padding(.trailing, 16)
                        .padding(.bottom, 16)
                    }
                }
            }
        }
        .background(SemanticColors.canvasCalm)
        .dismissKeyboardOnTapOutside()
        .onAppear {
            if (viewModel.currentUser?.canAttemptPmSalaryAdvanceContext == true || viewModel.canShowSalaryAdvanceEntryButton)
                && viewModel.salaryAdvanceContext == nil {
                Task { await viewModel.loadSalaryAdvanceContext() }
            }
            guard !viewModel.visibleWorkerTabs.isEmpty else { return }
            if viewModel.workers.isEmpty {
                Task { await viewModel.loadWorkers(resetPage: true) }
            }
            if viewModel.crmHandoffs == nil
                && !viewModel.crmHandoffsLoading
                && viewModel.visibleWorkerTabs.contains(where: { $0.key == "managed" }) {
                Task { await viewModel.loadCrmHandoffs() }
            }
        }
        .sheet(isPresented: $showFilterSheet) {
            WorkerDirectoryFilterSheet(
                viewModel: viewModel,
                selectedRecruiterId: $workerRecruiterFilterId,
                selectedRecruiterLabel: $workerRecruiterFilterLabel,
                onExportExcel: {
                    Task {
                        let safeExportSearch = (!viewModel.isWorkerIdentityLegacyFallback
                            && MiniBiViewModel.extractNationalIdSearchDigits(viewModel.workerSearchQuery) != nil)
                            ? ""
                            : viewModel.workerSearchQuery
                        let res = await viewModel.repository.exportWorkersExcel(
                            scope: viewModel.selectedWorkerScope,
                            search: safeExportSearch,
                            project: viewModel.workerProjectFilter
                        )
                        if case .success(let url, _) = res {
                            exportedShareUrl = url
                        } else if case .failure(let msg, _, _, _) = res {
                            viewModel.showBanner(msg, isError: true)
                        }
                    }
                }
            )
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(item: $viewModel.selectedWorkerDetail) { worker in
            WorkerDetailSheet(viewModel: viewModel, worker: worker)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(item: $viewModel.directEditWorkerTarget) { worker in
            WorkerDirectEditSheet(viewModel: viewModel, worker: worker)
                .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(item: $viewModel.proposeChangeWorkerTarget, onDismiss: {
            viewModel.closeProposeChange()
        }) { worker in
            Group {
                if let detail = viewModel.proposeChangeEntryDetail {
                    WorkerProposeChangeSheet(viewModel: viewModel, detail: detail)
                } else {
                    NavigationStack {
                        VStack(spacing: 12) {
                            if viewModel.proposeChangeLoadingDetail {
                                ProgressView()
                                Text("Đang tải chi tiết hồ sơ...")
                                    .font(.footnote)
                                    .foregroundColor(SemanticColors.textSecondary)
                            } else {
                                Image(systemName: "exclamationmark.triangle")
                                    .font(.title3)
                                    .foregroundColor(SemanticColors.warningText)
                                Text(viewModel.proposeChangeErrorMessage ?? "Không thể tải thông tin để đề xuất thay đổi.")
                                    .font(.footnote)
                                    .foregroundColor(SemanticColors.textSecondary)
                                    .multilineTextAlignment(.center)
                                Button {
                                    HapticsManager.selection()
                                    Task { await viewModel.openProposeChange(worker) }
                                } label: {
                                    Text("Thử lại")
                                        .font(.footnote.weight(.bold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(viewModel.selectedTheme.primary)
                                        .foregroundColor(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(24)
                        .navigationTitle("Đề xuất chỉnh sửa")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Đóng") {
                                    viewModel.closeProposeChange()
                                }
                            }
                        }
                    }
                }
            }
            .hrpSheetPresentation(detents: [.medium, .large])
        }
        .sheet(isPresented: Binding(
            get: { exportedShareUrl != nil },
            set: { if !$0 { exportedShareUrl = nil } }
        )) {
            if let url = exportedShareUrl {
                ActivityShareSheet(activityItems: [url])
            }
        }
    }

    @ViewBuilder
    private func workerRowCard(worker: WorkerItem, theme: MiniBiThemePalette) -> some View {
        let workerCodeDisplay = (worker.workerCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let episodeCodeDisplay = worker.displayEmployeeCode
        let trimmedProject = worker.duAn.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasEpisode = !worker.entryId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !episodeCodeDisplay.isEmpty
            || !trimmedProject.isEmpty
        let hasWorkerProfile = !(worker.workerId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let isCardTappable = worker.canView || hasWorkerProfile

        let empBadge = HrpWorkerStatusStyle.employment(
            worker.employmentStatusCode.isEmpty ? worker.trangThai : worker.employmentStatusCode
        )
        let primaryCode = !workerCodeDisplay.isEmpty ? workerCodeDisplay : episodeCodeDisplay
        let laborDisplay = worker.nganhNghe.trimmingCharacters(in: .whitespacesAndNewlines)
        let startDisplay = HrpDateFormatting.isoToDisplay(worker.ngayVaoLam)
        let metadataLine = [
            primaryCode.isEmpty ? nil : primaryCode,
            worker.sourceDisplayLabel.isEmpty ? nil : worker.sourceDisplayLabel,
            laborDisplay.isEmpty ? nil : laborDisplay,
            startDisplay.isEmpty ? nil : "Vào: \(startDisplay)"
        ].compactMap { $0 }.joined(separator: " · ")

        let activeLoanOut = (worker.activeLoanOutProjectName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let loanHomeProject = (worker.loanHomeProjectName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let pendingLoanTargetId = (worker.pendingLoanTargetEntryId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let pendingLoanTargetProject = (worker.pendingLoanTargetProjectName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                HrpInitialsAvatar(
                    fullName: worker.hoTen,
                    tint: theme.primary,
                    size: 36
                )

                VStack(alignment: .leading, spacing: 4) {
                    // Top Line: Full Unclipped Name + 1 Status Pill
                    HStack(alignment: .top, spacing: 8) {
                        Text(worker.hoTen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Chưa có họ tên" : worker.hoTen)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 6)

                        Text(hasEpisode ? empBadge.label : "Hồ sơ NLĐ")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(hasEpisode ? empBadge.backgroundColor : SemanticColors.chipIdleBg)
                            .foregroundColor(hasEpisode ? empBadge.textColor : SemanticColors.chipIdleText)
                            .clipShape(Capsule())
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    // 1 Clean Metadata Line: NLD-... · HRP · Thời vụ · Vào: dd/MM/yyyy
                    if !metadataLine.isEmpty {
                        Text(metadataLine)
                            .font(.caption.monospacedDigit())
                            .foregroundColor(SemanticColors.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    // Project Line + Trailing Direct Edit Action
                    HStack(spacing: 8) {
                        Text(trimmedProject.isEmpty ? "Chưa gắn dự án" : trimmedProject)
                            .font(.caption2.weight(.medium))
                            .foregroundColor(SemanticColors.textMuted)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if worker.canDirectEdit {
                            Button {
                                HapticsManager.selection()
                                KeyboardDismissal.dismiss()
                                Task { await viewModel.openDirectEdit(worker) }
                            } label: {
                                Image(systemName: "square.and.pencil")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.primary)
                                    .frame(width: 28, height: 28)
                                    .background(SemanticColors.chipIdleBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .accessibilityLabel("Sửa trực tiếp")
                        } else if worker.canProposeChange && hasEpisode {
                            Button {
                                HapticsManager.selection()
                                KeyboardDismissal.dismiss()
                                Task { await viewModel.openProposeChange(worker) }
                            } label: {
                                Image(systemName: "square.and.pencil")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.primary)
                                    .frame(width: 28, height: 28)
                                    .background(SemanticColors.chipIdleBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .accessibilityLabel("Đề xuất thay đổi")
                            .accessibilityIdentifier("worker_row_propose_change_\(worker.id)")
                        }

                        if isCardTappable {
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.textMuted)
                        }
                    }
                }
            }

            // PR #132 Borrowed CCCD Badge (keeps worker B's real display_name as primary)
            if let borrowedBadge = worker.borrowedIdBadgeText {
                HStack(spacing: 5) {
                    Image(systemName: "person.text.rectangle.fill")
                        .font(.caption2)
                    Text(borrowedBadge)
                        .font(.caption2.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(SemanticColors.warningBg)
                .foregroundColor(SemanticColors.warningText)
                .clipShape(Capsule())
                .padding(.leading, 46)
            }

            // PR #101 Temporary Loan Badges (only when present)
            if !activeLoanOut.isEmpty || worker.isTemporaryLoan || !pendingLoanTargetId.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if !activeLoanOut.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.right.circle.fill")
                                .font(.caption2)
                            Text("Đang tăng cường tại \(activeLoanOut)")
                                .font(.caption2.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(SemanticColors.infoBg)
                        .foregroundColor(SemanticColors.infoText)
                        .clipShape(Capsule())
                    }

                    if worker.isTemporaryLoan {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down.left.circle.fill")
                                    .font(.caption2)
                                Text(loanHomeProject.isEmpty ? "Tăng cường tạm thời" : "Tăng cường từ \(loanHomeProject)")
                                    .font(.caption2.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(SemanticColors.chipSelectedBg)
                            .foregroundColor(SemanticColors.chipSelectedText)
                            .clipShape(Capsule())

                            if worker.countsForRecruitmentKpi != true {
                                Text("Không tính trùng KPI 30 ngày")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                                    .padding(.leading, 4)
                            }
                        }
                    }

                    if !pendingLoanTargetId.isEmpty {
                        Button {
                            HapticsManager.selection()
                            KeyboardDismissal.dismiss()
                            viewModel.temporaryLoanDecisionError = nil
                            viewModel.activeTemporaryLoanDecisionContext = TemporaryLoanDecisionContext(
                                targetEntryId: pendingLoanTargetId,
                                workerName: worker.hoTen,
                                homeProjectName: trimmedProject.isEmpty ? (loanHomeProject.isEmpty ? nil : loanHomeProject) : trimmedProject,
                                targetProjectName: pendingLoanTargetProject.isEmpty ? nil : pendingLoanTargetProject,
                                notificationId: nil
                            )
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "clock.badge.exclamationmark.fill")
                                    .font(.caption2.weight(.bold))
                                Text(
                                    pendingLoanTargetProject.isEmpty
                                        ? "Chờ duyệt tăng cường"
                                        : "Chờ duyệt tăng cường tại \(pendingLoanTargetProject)"
                                )
                                .font(.caption2.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 4)
                                Text("Xử lý")
                                    .font(.caption2.weight(.bold))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(SemanticColors.chipSelectedBg)
                            .foregroundColor(SemanticColors.chipSelectedText)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(SemanticColors.chipSelectedBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("worker_pending_loan_action_\(pendingLoanTargetId)")
                    }
                }
                .padding(.leading, 46)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                .stroke(SemanticColors.cardHairline, lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            guard isCardTappable else { return }
            HapticsManager.selection()
            KeyboardDismissal.dismiss()
            viewModel.selectedWorkerDetail = worker
        }
    }
}

// MARK: - Worker Directory Unified Filter Sheet ("Bộ lọc NLĐ")

struct WorkerDirectoryFilterSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Binding var selectedRecruiterId: String
    @Binding var selectedRecruiterLabel: String
    let onExportExcel: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var draftSource: WorkerDirectorySourceFilter = .all
    @State private var draftStatus: String = ""
    @State private var draftProjectId: String = ""
    @State private var draftBorrowedIdOnly: Bool = false
    @State private var draftRecruiterId: String = ""
    @State private var draftRecruiterLabel: String = ""
    @State private var showProjectPicker: Bool = false
    @State private var showRecruiterPicker: Bool = false
    @State private var hasInitialized: Bool = false

    private static let statusFilterOptions: [(code: String, label: String)] = [
        ("", "Tất cả"),
        ("ON", "Đang làm"),
        ("UNCONFIRMED", "Đang chờ việc"),
        ("OFF", "Đã nghỉ")
    ]

    private var availableProjects: [(id: String, label: String)] {
        if !viewModel.directEntryOptions.catalogProjects.isEmpty {
            return viewModel.directEntryOptions.catalogProjects.map { ($0.projectId, $0.displayName) }
        }
        var seen: Set<String> = []
        var list: [(id: String, label: String)] = []
        for worker in viewModel.workers {
            let pid = worker.projectId.trimmingCharacters(in: .whitespacesAndNewlines)
            let pname = worker.duAn.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = pid.isEmpty ? pname : pid
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            list.append((key, pname.isEmpty ? key : pname))
        }
        return list.sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    private var availableRecruiters: [(id: String, label: String)] {
        if !viewModel.directEntryOptions.catalogRecruiters.isEmpty {
            return viewModel.directEntryOptions.catalogRecruiters.map { ($0.recruiterId, $0.label) }
        }
        var seen: Set<String> = []
        var list: [(id: String, label: String)] = []
        for worker in viewModel.workers {
            let rid = worker.recruiterId.trimmingCharacters(in: .whitespacesAndNewlines)
            let rname = worker.nguoiTuyen.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = rid.isEmpty ? rname : rid
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            list.append((key, rname.isEmpty ? key : rname))
        }
        return list.sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    var body: some View {
        let projectDisplayName: String = {
            let clean = draftProjectId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return "Tất cả dự án" }
            return availableProjects.first(where: { $0.id == clean })?.label ?? clean
        }()

        let recruiterDisplayName: String = {
            let cleanId = draftRecruiterId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanId.isEmpty else { return "Tất cả người tuyển" }
            if !draftRecruiterLabel.isEmpty { return draftRecruiterLabel }
            return availableRecruiters.first(where: { $0.id == cleanId })?.label ?? cleanId
        }()

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 1. Nguồn tuyển
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Nguồn tuyển")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                        HrpFlowLayout(spacing: 8) {
                            ForEach(WorkerDirectorySourceFilter.allCases) { filter in
                                HrpTonalChip(
                                    title: filter.displayTitle,
                                    isSelected: draftSource == filter
                                ) {
                                    draftSource = filter
                                }
                            }
                        }
                    }

                    Divider()

                    // 2. Trạng thái
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Trạng thái")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                        HrpFlowLayout(spacing: 8) {
                            ForEach(Self.statusFilterOptions, id: \.code) { opt in
                                HrpTonalChip(
                                    title: opt.label,
                                    isSelected: draftStatus.caseInsensitiveCompare(opt.code) == .orderedSame
                                ) {
                                    draftStatus = opt.code
                                }
                            }
                        }
                    }

                    Divider()

                    // 2b. Hình thức CCCD (PR #132)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Hình thức CCCD")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SemanticColors.textPrimary)
                        HrpFlowLayout(spacing: 8) {
                            HrpTonalChip(
                                title: "Đang mượn CCCD",
                                isSelected: draftBorrowedIdOnly
                            ) {
                                draftBorrowedIdOnly.toggle()
                            }
                        }
                    }

                    Divider()

                    // 3. Dự án
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Dự án")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Spacer()
                            if !draftProjectId.isEmpty {
                                Button("Xóa chọn") {
                                    draftProjectId = ""
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Color(hex: 0xEA580C))
                            }
                        }
                        Button {
                            showProjectPicker = true
                        } label: {
                            HStack {
                                Text(projectDisplayName)
                                    .font(.subheadline)
                                    .foregroundColor(draftProjectId.isEmpty ? SemanticColors.textSecondary : SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    Divider()

                    // 4. Người tuyển
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Người tuyển")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Spacer()
                            if !draftRecruiterId.isEmpty {
                                Button("Xóa chọn") {
                                    draftRecruiterId = ""
                                    draftRecruiterLabel = ""
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Color(hex: 0xEA580C))
                            }
                        }
                        Button {
                            showRecruiterPicker = true
                        } label: {
                            HStack {
                                Text(recruiterDisplayName)
                                    .font(.subheadline)
                                    .foregroundColor(draftRecruiterId.isEmpty ? SemanticColors.textSecondary : SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    if MiniBiUser.canonicalWorkerDirectoryScopes.contains(viewModel.selectedWorkerScope) {
                        Divider()
                        Button {
                            HapticsManager.lightImpact()
                            dismiss()
                            onExportExcel()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                Text("Xuất danh sách nhân sự (Excel)")
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                            }
                            .foregroundColor(SemanticColors.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(Color.white)
            .navigationTitle("Bộ lọc NLĐ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(SemanticColors.cardHairline)
                        .frame(height: 0.5)
                    HStack(spacing: 10) {
                        Button {
                            HapticsManager.selection()
                            draftSource = .all
                            draftStatus = ""
                            draftProjectId = ""
                            draftBorrowedIdOnly = false
                            draftRecruiterId = ""
                            draftRecruiterLabel = ""
                        } label: {
                            Text("Đặt lại")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(SemanticColors.chipIdleBg)
                                .foregroundColor(SemanticColors.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            HapticsManager.selection()
                            viewModel.workerSourceFilter = draftSource
                            viewModel.workerStatusFilter = draftStatus
                            viewModel.workerProjectFilter = draftProjectId
                            viewModel.workerBorrowedIdOnly = draftBorrowedIdOnly
                            selectedRecruiterId = draftRecruiterId
                            selectedRecruiterLabel = draftRecruiterLabel
                            dismiss()
                            Task { await viewModel.loadWorkers(resetPage: true) }
                        } label: {
                            Text("Áp dụng")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(Color(hex: 0xEA580C))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white)
                }
            }
            .onAppear {
                if !hasInitialized {
                    hasInitialized = true
                    draftSource = viewModel.workerSourceFilter
                    draftStatus = viewModel.workerStatusFilter
                    draftProjectId = viewModel.workerProjectFilter
                    draftBorrowedIdOnly = viewModel.workerBorrowedIdOnly
                    draftRecruiterId = selectedRecruiterId
                    draftRecruiterLabel = selectedRecruiterLabel
                }
                if viewModel.directEntryOptions.catalogProjects.isEmpty,
                   viewModel.currentUser?.canLoadDirectEntryCatalog == true {
                    Task { await viewModel.loadDirectEntryAssigneeOptions(allowForDirectEdit: true) }
                }
            }
            .sheet(isPresented: $showProjectPicker) {
                DirectEntrySearchablePickerSheet(
                    title: "Chọn Dự án",
                    placeholder: "Tìm tên dự án...",
                    items: [("", "Tất cả dự án")] + availableProjects,
                    allowCustomInput: false
                ) { id, _ in
                    draftProjectId = id
                }
                .hrpSheetPresentation(detents: [.medium, .large])
            }
            .sheet(isPresented: $showRecruiterPicker) {
                DirectEntrySearchablePickerSheet(
                    title: "Chọn Người tuyển",
                    placeholder: "Tìm tên người tuyển...",
                    items: [("", "Tất cả người tuyển")] + availableRecruiters,
                    allowCustomInput: false
                ) { id, label in
                    draftRecruiterId = id
                    draftRecruiterLabel = id.isEmpty ? "" : (label.components(separatedBy: " · ").first ?? label)
                }
                .hrpSheetPresentation(detents: [.medium, .large])
            }
        }
    }
}

// MARK: - Worker Detail Sheet (Strictly Read-Only — "Xem chi tiết")

struct WorkerDetailSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let worker: WorkerItem
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var entryDetail: WorkerEntryDetail?
    @State private var isLoadingEntryDetail: Bool = false
    @State private var downloadingDocType: String?
    @State private var downloadedShareUrl: URL?
    @State private var showPrivilegedProfileEditSheet: Bool = false
    @State private var showProposeChangeSheet: Bool = false
    @State private var showAdminDeleteEpisodeSheet: Bool = false
    @State private var adminDeleteReason: String = ""
    @State private var adminDeleteError: String? = nil
    @State private var isDeletingEpisode: Bool = false
    @State private var bankQrPickerItem: PhotosPickerItem? = nil
    @State private var showBankQrCamera: Bool = false
    @State private var isUploadingBankQr: Bool = false

    private func pickNonEmpty(_ candidates: String?...) -> String {
        for candidate in candidates {
            if let val = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !val.isEmpty {
                return val
            }
        }
        return ""
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        let profileDetail = viewModel.selectedWorkerProfileDetail
        let resolvedWorkerCode = pickNonEmpty(profileDetail?.workerCode, entryDetail?.workerCode, worker.workerCode)
        let resolvedEpisodeCode = pickNonEmpty(entryDetail?.employeeCode, entryDetail?.maNld, worker.displayEmployeeCode, worker.maNld)
        let resolvedName = pickNonEmpty(profileDetail?.displayName, entryDetail?.hoTen, worker.hoTen)
        let resolvedCccd = pickNonEmpty(profileDetail?.nationalId, profileDetail?.nationalIdMasked, entryDetail?.soCccd, worker.soCccd)
        let resolvedDob = HrpDateFormatting.isoToDisplay(pickNonEmpty(profileDetail?.dateOfBirth, entryDetail?.ngaySinh, worker.ngaySinh))
        let resolvedGender = MiniBiViewModel.workerIdentityGenderToUi(pickNonEmpty(profileDetail?.gender, entryDetail?.gioiTinh, worker.gioiTinh))
        let resolvedIssueDate = HrpDateFormatting.isoToDisplay(pickNonEmpty(profileDetail?.nationalIdIssuedAt, entryDetail?.ngayCapCccd, worker.ngayCapCccd))
        let resolvedIssuePlace = pickNonEmpty(profileDetail?.nationalIdIssuedPlace, entryDetail?.noiCapCccd, worker.noiCapCccd)
        let resolvedHometown = pickNonEmpty(profileDetail?.address, entryDetail?.queQuan, worker.queQuan)
        let resolvedPhone = pickNonEmpty(profileDetail?.phone, entryDetail?.sdt, worker.sdt)
        let isPhoneMasked = HrpMaskedPhone.isMasked(
            resolvedPhone,
            phoneMaskedFlag: (profileDetail?.phoneMasked == true)
                || (entryDetail?.phoneMasked == true)
                || worker.phoneMasked
        )
        let displayPhone = HrpMaskedPhone.readOnlyDisplay(resolvedPhone, phoneMaskedFlag: isPhoneMasked)
        let dialablePhoneDigits = resolvedPhone.filter { $0.isNumber || $0 == "+" }
        let zaloPhoneDigits = resolvedPhone.filter(\.isNumber)
        let resolvedProject = pickNonEmpty(entryDetail?.duAn, worker.duAn)
        let resolvedLaborType = pickNonEmpty(entryDetail?.nganhNghe, worker.nganhNghe)
        let resolvedManager = pickNonEmpty(worker.quanLy)
        let resolvedProviderType = pickNonEmpty(entryDetail?.providerType, worker.providerType)
        let resolvedCollaboratorId = pickNonEmpty(entryDetail?.collaboratorId, worker.collaboratorId)
        let resolvedCollaboratorName = pickNonEmpty(entryDetail?.resolvedCollaboratorDisplay, worker.resolvedCollaboratorDisplay, resolvedCollaboratorId)
        let resolvedSourceMode = WorkerSourceMode.resolve(providerType: resolvedProviderType, collaboratorId: resolvedCollaboratorId)
        let resolvedRecruiter = pickNonEmpty(entryDetail?.nguoiTuyen, worker.nguoiTuyen)
        let resolvedStartDate = HrpDateFormatting.isoToDisplay(pickNonEmpty(entryDetail?.ngayVaoLam, worker.ngayVaoLam))
        let rawEmpStatus = pickNonEmpty(entryDetail?.employmentStatus, worker.employmentStatusCode, entryDetail?.trangThaiLabel, worker.trangThai)
        let empBadge = HrpWorkerStatusStyle.employment(rawEmpStatus)
        let rawConfStatus = pickNonEmpty(entryDetail?.intakeConfirmationStatus, worker.intakeConfirmationStatus)
        let confBadge = HrpWorkerStatusStyle.confirmation(rawConfStatus)
        let resolvedIntakeConfirmedAt = HrpDateFormatting.isoToDisplayDateTime(pickNonEmpty(entryDetail?.intakeConfirmedAt, worker.intakeConfirmedAt))
        let resolvedEffectiveDate = HrpDateFormatting.isoToDisplay(pickNonEmpty(entryDetail?.employmentEffectiveDate, worker.employmentEffectiveDate))
        let resolvedHolder = pickNonEmpty(entryDetail?.chuTaiKhoan, worker.chuTaiKhoan)
        let resolvedAccount = pickNonEmpty(entryDetail?.soTaiKhoan, worker.soTaiKhoan)
        let resolvedBank = pickNonEmpty(entryDetail?.nganHang, worker.nganHang)
        let canPrivilegedEditProfile = (profileDetail?.allowedActions.canPrivilegedEdit == true)
            || (profileDetail?.allowedActions.canPrivilegedEditCccd == true)

        // PR #101 Temporary Loan resolved fields (7 canonical fields)
        let isTemporaryLoan = (entryDetail?.isTemporaryLoan == true) || worker.isTemporaryLoan
        let loanHomeEntryId = pickNonEmpty(entryDetail?.loanHomeEntryId, worker.loanHomeEntryId)
        let loanHomeProjectName = pickNonEmpty(entryDetail?.loanHomeProjectName, worker.loanHomeProjectName)
        let countsForRecruitmentKpi = entryDetail?.countsForRecruitmentKpi ?? worker.countsForRecruitmentKpi
        let activeLoanOutProjectName = pickNonEmpty(entryDetail?.activeLoanOutProjectName, worker.activeLoanOutProjectName)
        let pendingLoanTargetEntryId = pickNonEmpty(entryDetail?.pendingLoanTargetEntryId, worker.pendingLoanTargetEntryId)
        let pendingLoanTargetProjectName = pickNonEmpty(entryDetail?.pendingLoanTargetProjectName, worker.pendingLoanTargetProjectName)
        // PR #132 Borrowed CCCD resolved fields
        let isBorrowedId = (entryDetail?.isBorrowedId == true) || worker.isBorrowedId
        let borrowedHolderFullName = pickNonEmpty(entryDetail?.borrowedHolderFullName, worker.borrowedHolderFullName)
        let borrowedHolderCccdMasked = pickNonEmpty(entryDetail?.borrowedHolderCccdMasked, worker.borrowedHolderCccdMasked)
        let borrowedHolderCccdFull = pickNonEmpty(entryDetail?.borrowedHolderCccd)
        let borrowedBadgeText = BorrowedIdDisplay.formatBadge(
            isBorrowedId: isBorrowedId,
            holderFullName: borrowedHolderFullName,
            holderCccdMasked: borrowedHolderCccdMasked,
            holderCccd: borrowedHolderCccdFull
        )
        let borrowedCccdDisplay = !borrowedHolderCccdFull.isEmpty ? borrowedHolderCccdFull : borrowedHolderCccdMasked
        let isUnassignedRootOnly = entryDetail == nil
            && worker.entryId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && resolvedProject.isEmpty
            && !(worker.workerId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasEpisodeRecord = !isUnassignedRootOnly
            && !pickNonEmpty(entryDetail?.entryId, worker.entryId, worker.maNld).isEmpty
        let hasRootProfileInfo = profileDetail != nil
            || !pickNonEmpty(entryDetail?.workerId, worker.workerId, resolvedWorkerCode).isEmpty
        let resolvedCreatedBy = DirectEntryContract.formatProfileCreatedByVi(
            pickNonEmpty(profileDetail?.createdByDisplayName, worker.createdByDisplayName)
        )
        let resolvedCreatedAt = DirectEntryContract.formatProfileCreatedAtVi(
            pickNonEmpty(profileDetail?.createdAt, worker.createdAt)
        )
        let isEpisodeActive = rawEmpStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() != "OFF"
            && !rawEmpStatus.lowercased().contains("nghỉ")
        let resolvedLeaveDate = HrpDateFormatting.isoToDisplay(
            pickNonEmpty(
                entryDetail?.leaveDate,
                worker.ngayNghiViec,
                !isEpisodeActive ? entryDetail?.employmentEffectiveDate : nil,
                !isEpisodeActive ? worker.employmentEffectiveDate : nil
            )
        )
        let resolvedLeaveReason = pickNonEmpty(
            entryDetail?.leaveReason,
            entryDetail?.employmentLeaveReason,
            worker.lyDoNghi
        )
        let canDirectEditEpisode = (worker.canDirectEdit || entryDetail?.canDirectEdit == true) && hasEpisodeRecord
        let canProposeEpisodeChange = worker.canProposeChange && !canDirectEditEpisode && entryDetail != nil
        let canAdminDeleteEpisode = (entryDetail?.canAdminDeleteEpisode ?? worker.canAdminDeleteEpisode) && hasEpisodeRecord
        let canUploadBankQrInDetail = hasEpisodeRecord && (
            viewModel.currentUser?.hasCapability("document_upload") == true || canDirectEditEpisode
        )

        let portraitDoc = entryDetail?.documents.first(where: { $0.docType == DirectEntryContract.docTypeWorkerPortrait })
        let portraitPreviewPath = pickNonEmpty(entryDetail?.portraitPreviewPath, portraitDoc?.previewPath)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(resolvedName.isEmpty ? "(\(resolvedEpisodeCode))" : resolvedName)
                                    .font(.title3.weight(.bold))
                                    .foregroundColor(SemanticColors.textPrimary)

                                HStack(spacing: 6) {
                                    if !resolvedWorkerCode.isEmpty {
                                        Text("Mã NLĐ: \(resolvedWorkerCode)")
                                            .font(.caption2.weight(.bold).monospacedDigit())
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(theme.primaryLight)
                                            .foregroundColor(theme.primary)
                                            .clipShape(Capsule())
                                    }
                                    if hasEpisodeRecord && !resolvedEpisodeCode.isEmpty {
                                        Text("Mã đợt: \(resolvedEpisodeCode)")
                                            .font(.caption2.weight(.bold).monospacedDigit())
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(SemanticColors.surfaceMuted)
                                            .foregroundColor(SemanticColors.textPrimary)
                                            .clipShape(Capsule())
                                    }
                                }

                                HStack(spacing: 6) {
                                    Text(hasEpisodeRecord ? empBadge.label : "Hồ sơ NLĐ")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(hasEpisodeRecord ? empBadge.backgroundColor : SemanticColors.chipIdleBg)
                                        .foregroundColor(hasEpisodeRecord ? empBadge.textColor : SemanticColors.chipIdleText)
                                        .clipShape(Capsule())

                                    if hasEpisodeRecord, let confBadge {
                                        Text(confBadge.label)
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(confBadge.backgroundColor)
                                            .foregroundColor(confBadge.textColor)
                                            .clipShape(Capsule())
                                    }
                                }

                                Text("Dự án: \(resolvedProject.isEmpty ? "Chưa gắn dự án" : resolvedProject)")
                                    .font(.subheadline)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            Spacer()
                            if isLoadingEntryDetail || viewModel.isLoadingWorkerProfileDetail {
                                ProgressView()
                                    .scaleEffect(0.85)
                            }
                        }

                        // PR #132 Borrowed CCCD Warning Badge
                        if let borrowedBadgeText {
                            HStack(spacing: 6) {
                                Image(systemName: "person.text.rectangle.fill")
                                    .font(.caption)
                                Text(borrowedBadgeText)
                                    .font(.caption.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.warningBg)
                            .foregroundColor(SemanticColors.warningText)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(SemanticColors.warningBorder, lineWidth: 1)
                            )
                        }

                        // PR #101 Temporary Loan Status Banners
                        if !activeLoanOutProjectName.isEmpty || isTemporaryLoan || !pendingLoanTargetEntryId.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                if !activeLoanOutProjectName.isEmpty {
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.up.right.circle.fill")
                                            .font(.caption)
                                        Text("Đang tăng cường tại \(activeLoanOutProjectName)")
                                            .font(.caption.weight(.semibold))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(SemanticColors.infoBg)
                                    .foregroundColor(SemanticColors.infoText)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }

                                if isTemporaryLoan {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "arrow.down.left.circle.fill")
                                                .font(.caption)
                                            Text(loanHomeProjectName.isEmpty ? "Đợt làm việc tăng cường tạm thời" : "Tăng cường từ \(loanHomeProjectName)")
                                                .font(.caption.weight(.semibold))
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        if countsForRecruitmentKpi != true {
                                            Text("Không tính trùng KPI 30 ngày")
                                                .font(.caption2.weight(.medium))
                                                .foregroundColor(SemanticColors.textSecondary)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(SemanticColors.chipSelectedBg)
                                    .foregroundColor(SemanticColors.chipSelectedText)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }

                                if !pendingLoanTargetEntryId.isEmpty {
                                    Button {
                                        HapticsManager.selection()
                                        let targetId = pendingLoanTargetEntryId
                                        let homeName = resolvedProject.isEmpty ? (loanHomeProjectName.isEmpty ? nil : loanHomeProjectName) : resolvedProject
                                        let targetName = pendingLoanTargetProjectName.isEmpty ? nil : pendingLoanTargetProjectName
                                        let wName = resolvedName.isEmpty ? worker.hoTen : resolvedName
                                        viewModel.selectedWorkerDetail = nil
                                        dismiss()
                                        Task {
                                            try? await Task.sleep(nanoseconds: 220_000_000)
                                            viewModel.temporaryLoanDecisionError = nil
                                            viewModel.activeTemporaryLoanDecisionContext = TemporaryLoanDecisionContext(
                                                targetEntryId: targetId,
                                                workerName: wName,
                                                homeProjectName: homeName,
                                                targetProjectName: targetName,
                                                notificationId: nil
                                            )
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "clock.badge.exclamationmark.fill")
                                                .font(.caption)
                                            Text(
                                                pendingLoanTargetProjectName.isEmpty
                                                    ? "Chờ duyệt tăng cường — Bấm để xử lý"
                                                    : "Chờ duyệt tăng cường tại \(pendingLoanTargetProjectName)"
                                            )
                                            .font(.caption.weight(.semibold))
                                            .fixedSize(horizontal: false, vertical: true)
                                            Spacer()
                                            Text("Xử lý")
                                                .font(.caption.weight(.bold))
                                            Image(systemName: "chevron.right")
                                                .font(.caption2.weight(.bold))
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(SemanticColors.chipSelectedBg)
                                        .foregroundColor(SemanticColors.chipSelectedText)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(SemanticColors.chipSelectedBorder, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("worker_detail_pending_loan_button")
                                }
                            }
                        }

                        // Action Buttons Row (Privileged Edit, Offboard / Kết thúc tăng cường, Propose Change, Admin Delete Episode)
                        if canPrivilegedEditProfile || (canDirectEditEpisode && isEpisodeActive) || canProposeEpisodeChange || canAdminDeleteEpisode {
                            HrpFlowLayout(spacing: 8) {
                                if canPrivilegedEditProfile, profileDetail != nil {
                                    Button {
                                        HapticsManager.selection()
                                        viewModel.privilegedProfileEditError = nil
                                        viewModel.privilegedProfileEditConflictBanner = nil
                                        showPrivilegedProfileEditSheet = true
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "shield.lefthalf.filled")
                                            Text("Sửa hồ sơ gốc (Đặc quyền)")
                                        }
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(theme.primaryLight)
                                        .foregroundColor(theme.primary)
                                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("worker_detail_privileged_edit_button")
                                }

                                if canDirectEditEpisode && isEpisodeActive {
                                    Button {
                                        HapticsManager.selection()
                                        var editableWorker = worker
                                        editableWorker.canDirectEdit = true
                                        let entryKey = pickNonEmpty(entryDetail?.entryId, worker.entryId, worker.maNld)
                                        WorkerDirectEditSheet.pendingPreselectOffboardEntryId = entryKey
                                        viewModel.selectedWorkerDetail = nil
                                        dismiss()
                                        Task {
                                            try? await Task.sleep(nanoseconds: 220_000_000)
                                            await viewModel.openDirectEdit(editableWorker)
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: isTemporaryLoan ? "arrow.uturn.backward.circle.fill" : "person.crop.circle.badge.xmark")
                                            Text(isTemporaryLoan ? "Kết thúc tăng cường" : "Cho nghỉ")
                                        }
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(SemanticColors.dangerBg)
                                        .foregroundColor(SemanticColors.dangerText)
                                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier(isTemporaryLoan ? "worker_detail_end_loan_button" : "worker_detail_offboard_button")
                                }

                                if canProposeEpisodeChange {
                                    if isEpisodeActive {
                                        Button {
                                            HapticsManager.selection()
                                            let entryKey = pickNonEmpty(entryDetail?.entryId, worker.entryId, worker.maNld)
                                            WorkerProposeChangeSheet.pendingPreselectOffboardEntryId = entryKey
                                            showProposeChangeSheet = true
                                        } label: {
                                            HStack(spacing: 5) {
                                                Image(systemName: isTemporaryLoan ? "arrow.uturn.backward.circle.fill" : "person.crop.circle.badge.xmark")
                                                Text(isTemporaryLoan ? "Báo kết thúc tăng cường" : "Báo nghỉ")
                                            }
                                            .font(.caption.weight(.bold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(SemanticColors.dangerBg)
                                            .foregroundColor(SemanticColors.dangerText)
                                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityIdentifier("worker_detail_propose_off_button")
                                    }

                                    Button {
                                        HapticsManager.selection()
                                        WorkerProposeChangeSheet.pendingPreselectOffboardEntryId = nil
                                        showProposeChangeSheet = true
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "pencil.line")
                                            Text("Đề xuất chỉnh sửa")
                                        }
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(SemanticColors.chipIdleBg)
                                        .foregroundColor(SemanticColors.textPrimary)
                                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("worker_detail_propose_change_button")
                                }

                                if canAdminDeleteEpisode {
                                    Button {
                                        HapticsManager.warning()
                                        adminDeleteReason = ""
                                        adminDeleteError = nil
                                        showAdminDeleteEpisodeSheet = true
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "trash.fill")
                                            Text("Xóa đợt làm việc")
                                        }
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(SemanticColors.dangerBg)
                                        .foregroundColor(SemanticColors.dangerText)
                                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                                .stroke(SemanticColors.dangerBorder, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("worker_detail_admin_delete_episode_button")
                                }
                            }
                        }

                        if !portraitPreviewPath.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Ảnh chân dung NLĐ")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.primary)
                                AuthenticatedRemoteImageView(
                                    path: portraitPreviewPath,
                                    maxHeight: 220,
                                    contentMode: .fit,
                                    previewTitle: "Ảnh chân dung NLĐ"
                                )
                            }
                            .padding(.top, 4)
                        }

                        Divider()
                        Group {
                            if !resolvedWorkerCode.isEmpty {
                                detailRow("Mã NLĐ (Hồ sơ gốc)", resolvedWorkerCode)
                            }
                            if hasEpisodeRecord {
                                detailRow("Mã đợt (Dự án)", resolvedEpisodeCode)
                            }
                            detailRow("Họ và tên", resolvedName)
                            detailRow("Số CCCD", resolvedCccd)
                            if isBorrowedId {
                                detailRow("Hình thức CCCD", "Đang mượn CCCD")
                                detailRow("Người cho mượn CCCD", borrowedHolderFullName.isEmpty ? "Chủ CCCD" : borrowedHolderFullName)
                                if !borrowedCccdDisplay.isEmpty {
                                    detailRow("CCCD người cho mượn", borrowedCccdDisplay)
                                }
                            }
                            detailRow("Ngày sinh", resolvedDob)
                            detailRow("Giới tính", resolvedGender)
                            detailRow("Ngày cấp CCCD", resolvedIssueDate)
                            detailRow("Nơi cấp CCCD", resolvedIssuePlace)
                            detailRow("Địa chỉ / Quê quán", resolvedHometown)
                            if hasRootProfileInfo {
                                detailRow("Người tạo hồ sơ", resolvedCreatedBy)
                                detailRow("Thời điểm tạo", resolvedCreatedAt)
                            }
                            // BREAKING #3 Masked Phone Protection:
                            // Show masked indicator and HIDE Gọi / Mở Zalo / Sao chép whenever masked
                            HStack(alignment: .top) {
                                Text("Số điện thoại")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                                Spacer()
                                if isPhoneMasked {
                                    Text(displayPhone)
                                        .font(.caption.weight(.medium))
                                        .monospacedDigit()
                                        .foregroundColor(SemanticColors.textSecondary)
                                        .multilineTextAlignment(.trailing)
                                } else {
                                    Text(displayPhone)
                                        .font(.caption.weight(.medium))
                                        .monospacedDigit()
                                        .textSelection(.enabled)
                                        .foregroundColor(SemanticColors.textPrimary)
                                        .multilineTextAlignment(.trailing)
                                }
                            }
                            if !resolvedPhone.isEmpty && !isPhoneMasked {
                                HStack(spacing: 8) {
                                    if !dialablePhoneDigits.isEmpty, let telUrl = URL(string: "tel://\(dialablePhoneDigits)") {
                                        Button {
                                            HapticsManager.lightImpact()
                                            openURL(telUrl)
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "phone.fill")
                                                Text("Gọi")
                                            }
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(SemanticColors.successBg)
                                            .foregroundColor(SemanticColors.successText)
                                            .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityIdentifier("worker_detail_call_phone_button")
                                    }

                                    if !zaloPhoneDigits.isEmpty, let zaloUrl = URL(string: "https://zalo.me/\(zaloPhoneDigits)") {
                                        Button {
                                            HapticsManager.lightImpact()
                                            openURL(zaloUrl)
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "message.fill")
                                                Text("Mở Zalo")
                                            }
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(SemanticColors.infoBg)
                                            .foregroundColor(SemanticColors.infoText)
                                            .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityIdentifier("worker_detail_zalo_phone_button")
                                    }

                                    Button {
                                        HapticsManager.lightImpact()
                                        UIPasteboard.general.string = resolvedPhone
                                        viewModel.showBanner("Đã sao chép số điện thoại.")
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "doc.on.doc")
                                            Text("Sao chép")
                                        }
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(SemanticColors.chipIdleBg)
                                        .foregroundColor(SemanticColors.chipIdleText)
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("worker_detail_copy_phone_button")

                                    Spacer()
                                }
                                .padding(.top, 2)
                            }
                        }
                        Divider()
                        Group {
                            detailRow("Dự án", resolvedProject)
                            detailRow("Loại hình lao động", resolvedLaborType)
                            detailRow("Quản lý", resolvedManager)
                            detailRow("Nguồn tuyển", resolvedSourceMode.shortDisplayTitle)
                            if resolvedSourceMode == .ctv {
                                detailRow("Cộng tác viên (CTV)", resolvedCollaboratorName)
                            }
                            detailRow("Người tuyển", resolvedRecruiter)
                            detailRow("Ngày vào làm", resolvedStartDate)
                            detailRow("Trạng thái làm việc", empBadge.label)
                            if let confBadge {
                                detailRow("Xác nhận tiếp nhận", resolvedIntakeConfirmedAt.isEmpty ? confBadge.label : "\(confBadge.label) (\(resolvedIntakeConfirmedAt))")
                            }
                            if !resolvedEffectiveDate.isEmpty {
                                detailRow("Ngày hiệu lực", resolvedEffectiveDate)
                            }
                            if !isEpisodeActive || !resolvedLeaveDate.isEmpty {
                                if !resolvedLeaveDate.isEmpty {
                                    detailRow("Ngày nghỉ", resolvedLeaveDate)
                                }
                            }
                            if !isEpisodeActive || !resolvedLeaveReason.isEmpty {
                                if !resolvedLeaveReason.isEmpty {
                                    detailRow("Lý do nghỉ", resolvedLeaveReason)
                                }
                            }
                            if isTemporaryLoan {
                                detailRow("Hình thức phân công", "Tăng cường tạm thời")
                                if !loanHomeProjectName.isEmpty {
                                    detailRow("Tăng cường từ dự án", loanHomeProjectName)
                                } else if !loanHomeEntryId.isEmpty {
                                    detailRow("Đợt gốc tăng cường", loanHomeEntryId)
                                }
                                detailRow(
                                    "Tính KPI tuyển dụng 30 ngày",
                                    countsForRecruitmentKpi == true ? "Có tính KPI" : "Không tính trùng KPI 30 ngày"
                                )
                            }
                            if !activeLoanOutProjectName.isEmpty {
                                detailRow("Đang tăng cường tại", activeLoanOutProjectName)
                            }
                            if !pendingLoanTargetProjectName.isEmpty || !pendingLoanTargetEntryId.isEmpty {
                                detailRow(
                                    "Chờ duyệt tăng cường tại",
                                    pendingLoanTargetProjectName.isEmpty ? "Đang chờ xác nhận" : pendingLoanTargetProjectName
                                )
                            }
                        }
                        Divider()
                        Group {
                            detailRow("Chủ tài khoản", resolvedHolder)
                            detailRow("Số tài khoản", resolvedAccount)
                            detailRow("Ngân hàng", resolvedBank)
                        }
                    }
                    .padding(14)
                    .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)

                    // Các đợt làm việc (Episodes) từ hồ sơ gốc Phase 4
                    if let episodes = profileDetail?.episodes, !episodes.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Các đợt làm việc (\(episodes.count))")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(theme.primary)
                                Spacer()
                            }
                            ForEach(episodes) { ep in
                                let epBadge = HrpWorkerStatusStyle.employment(ep.employmentStatus)
                                HStack(alignment: .top, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(ep.projectName.isEmpty ? ep.projectId : ep.projectName)
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        HStack(spacing: 6) {
                                            if !ep.employeeCode.isEmpty {
                                                Text(ep.employeeCode)
                                                    .font(.caption2.monospacedDigit())
                                                    .foregroundColor(SemanticColors.textSecondary)
                                            }
                                            let startDisp = HrpDateFormatting.isoToDisplay(ep.firstWorkDate)
                                            if !startDisp.isEmpty {
                                                Text("Bắt đầu: \(startDisp)")
                                                    .font(.caption2)
                                                    .foregroundColor(SemanticColors.textMuted)
                                            }
                                        }
                                        if let epBorrowedBadge = ep.borrowedIdBadgeText {
                                            HStack(spacing: 4) {
                                                Image(systemName: "person.text.rectangle.fill")
                                                    .font(.system(size: 9))
                                                Text(epBorrowedBadge)
                                                    .font(.caption2.weight(.semibold))
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(SemanticColors.warningBg)
                                            .foregroundColor(SemanticColors.warningText)
                                            .clipShape(Capsule())
                                        }
                                    }
                                    Spacer()
                                    Text(epBadge.label)
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(epBadge.backgroundColor)
                                        .foregroundColor(epBadge.textColor)
                                        .clipShape(Capsule())
                                }
                                .padding(10)
                                .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                            }
                        }
                        .padding(14)
                        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
                    }

                    // Lịch sử chỉnh sửa hồ sơ gốc (Revisions)
                    if let revisions = profileDetail?.revisions, !revisions.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Lịch sử chỉnh sửa hồ sơ gốc (\(revisions.count))")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.primary)

                            ForEach(revisions) { rev in
                                let sourceLabel = DirectEntryContract.formatRevisionSourceLabel(
                                    source: rev.sourceFlow,
                                    reasonNote: rev.reasonNote,
                                    version: rev.version
                                )
                                let timestampLabel = DirectEntryContract.formatRevisionTimestampUi(rev.createdAt)
                                let friendlyFields = DirectEntryContract.formatRevisionChangedFieldsUi(rev.changedFields)
                                let friendlyReason = DirectEntryContract.formatRevisionReasonUi(
                                    source: rev.sourceFlow,
                                    reasonNote: rev.reasonNote
                                )

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("Lần \(rev.version) · \(sourceLabel)")
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer()
                                        if !timestampLabel.isEmpty {
                                            Text(timestampLabel)
                                                .font(.caption2.monospacedDigit())
                                                .foregroundColor(SemanticColors.textMuted)
                                        }
                                    }
                                    if let actor = rev.actorDisplayName, !actor.isEmpty {
                                        Text("Người sửa: \(actor)")
                                            .font(.caption2)
                                            .foregroundColor(SemanticColors.textSecondary)
                                    }
                                    if !friendlyFields.isEmpty {
                                        Text("Trường thay đổi: \(friendlyFields.joined(separator: ", "))")
                                            .font(.caption2.weight(.medium))
                                            .foregroundColor(SemanticColors.textSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if let friendlyReason {
                                        Text("Lý do: \(friendlyReason)")
                                            .font(.caption2)
                                            .foregroundColor(theme.primaryDark)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                            }
                        }
                        .padding(14)
                        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
                    }

                    // Hồ sơ & Ảnh đính kèm
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Hồ sơ & Ảnh đính kèm")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.primary)
                            Spacer()
                            if isLoadingEntryDetail {
                                Text("Đang tải...")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                        }

                        workerDetailDocumentCard(
                            title: "1. Ảnh chân dung NLĐ",
                            docType: DirectEntryContract.docTypeWorkerPortrait,
                            doc: portraitDoc,
                            fallbackPreviewPath: portraitPreviewPath,
                            fallbackDownloadPath: entryDetail?.portraitDownloadPath
                        )

                        workerDetailDocumentCard(
                            title: "2. CCCD mặt trước",
                            docType: DirectEntryContract.docTypeCccdFront,
                            doc: entryDetail?.documents.first(where: { $0.docType == DirectEntryContract.docTypeCccdFront }),
                            fallbackPreviewPath: nil,
                            fallbackDownloadPath: nil
                        )

                        workerDetailDocumentCard(
                            title: "3. CCCD mặt sau",
                            docType: DirectEntryContract.docTypeCccdBack,
                            doc: entryDetail?.documents.first(where: { $0.docType == DirectEntryContract.docTypeCccdBack }),
                            fallbackPreviewPath: nil,
                            fallbackDownloadPath: nil
                        )

                        workerDetailDocumentCard(
                            title: "4. Hợp đồng lao động",
                            docType: DirectEntryContract.docTypeEmploymentContract,
                            doc: entryDetail?.documents.first(where: { $0.docType == DirectEntryContract.docTypeEmploymentContract }),
                            fallbackPreviewPath: nil,
                            fallbackDownloadPath: worker.contractFileUrl
                        )

                        workerDetailBankQrCard(
                            doc: entryDetail?.documents.first(where: { $0.docType == DirectEntryContract.docTypeBankQr }),
                            canUpload: canUploadBankQrInDetail,
                            entryKey: pickNonEmpty(entryDetail?.entryId, worker.entryId, worker.maNld),
                            entryVersion: entryDetail?.entryVersion
                        )
                    }
                    .padding(14)
                    .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
                }
                .padding(14)
            }
            .refreshable {
                await viewModel.performRefreshable {
                    await loadFullWorkerDetail()
                }
            }
            .background(theme.background)
            .navigationTitle("Chi tiết hồ sơ NLĐ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        dismiss()
                    }
                }
                if worker.canDirectEdit || entryDetail?.canDirectEdit == true {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            HapticsManager.selection()
                            var editableWorker = worker
                            editableWorker.canDirectEdit = true
                            viewModel.selectedWorkerDetail = nil
                            dismiss()
                            Task {
                                try? await Task.sleep(nanoseconds: 220_000_000)
                                await viewModel.openDirectEdit(editableWorker)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "square.and.pencil")
                                Text("Sửa hồ sơ")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.primary)
                        }
                    }
                }
            }
            .task {
                await loadFullWorkerDetail()
            }
            .onDisappear {
                viewModel.clearSelectedWorkerProfileDetail()
            }
            .sheet(isPresented: $showPrivilegedProfileEditSheet) {
                if let profile = viewModel.selectedWorkerProfileDetail {
                    PrivilegedWorkerProfileEditSheet(viewModel: viewModel, initialProfile: profile)
                        .hrpSheetPresentation(detents: [.medium, .large])
                }
            }
            .sheet(isPresented: $showProposeChangeSheet) {
                if let detail = entryDetail {
                    WorkerProposeChangeSheet(viewModel: viewModel, detail: detail)
                        .hrpSheetPresentation(detents: [.medium, .large])
                }
            }
            .sheet(isPresented: $showAdminDeleteEpisodeSheet) {
                adminDeleteEpisodeConfirmationSheet(
                    entryKey: pickNonEmpty(entryDetail?.entryId, worker.entryId, worker.maNld),
                    expectedVersion: entryDetail?.entryVersion ?? worker.entryVersion,
                    workerName: resolvedName,
                    projectName: resolvedProject
                )
                .hrpSheetPresentation(detents: [.medium])
            }
            .sheet(isPresented: $showBankQrCamera) {
                CameraPhotoCaptureSheet { capturedData in
                    let entryKey = pickNonEmpty(entryDetail?.entryId, worker.entryId, worker.maNld)
                    Task {
                        await uploadBankQrDirectly(
                            entryKey: entryKey,
                            entryVersion: entryDetail?.entryVersion,
                            rawData: capturedData,
                            mimeType: "image/jpeg",
                            fileName: "bank-qr-\(Int(Date().timeIntervalSince1970)).jpg"
                        )
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { downloadedShareUrl != nil },
                set: { if !$0 { downloadedShareUrl = nil } }
            )) {
                if let url = downloadedShareUrl {
                    ActivityShareSheet(activityItems: [url])
                }
            }
        }
    }

    private func loadFullWorkerDetail() async {
        let isUnassignedRootOnly = worker.entryId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && worker.duAn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !(worker.workerId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let entryKey = pickNonEmpty(worker.entryId, worker.maNld, worker.id)
        if !isUnassignedRootOnly && !entryKey.isEmpty {
            isLoadingEntryDetail = true
            let detailRes = await viewModel.directEntryService.fetchWorkerEntryDetail(entryId: entryKey)
            isLoadingEntryDetail = false

            if case .success(let loadedDetail, _) = detailRes {
                entryDetail = loadedDetail
            }
        }

        let resolvedWorkerId = pickNonEmpty(entryDetail?.workerId, worker.workerId)
        if !resolvedWorkerId.isEmpty {
            await viewModel.loadWorkerProfileDetail(workerId: resolvedWorkerId, includeRevisions: true)
        }
    }

    @ViewBuilder
    private func workerDetailBankQrCard(
        doc: WorkerDocumentSummary?,
        canUpload: Bool,
        entryKey: String,
        entryVersion: Int?
    ) -> some View {
        let previewPath = pickNonEmpty(doc?.previewPath, doc?.downloadPath)
        let downloadPath = pickNonEmpty(doc?.downloadPath, doc?.previewPath)
        let hasFile = (doc?.hasFile == true) || !previewPath.isEmpty || !downloadPath.isEmpty

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("5. \(DirectEntryContract.docTypeBankQrLabelVi)")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                Text(hasFile ? "Đã có tệp trên hệ thống" : "Chưa có tệp")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(hasFile ? SemanticColors.successText : SemanticColors.textMuted)
            }

            if !previewPath.isEmpty {
                AuthenticatedRemoteImageView(
                    path: previewPath,
                    maxHeight: 210,
                    contentMode: .fit,
                    previewTitle: DirectEntryContract.docTypeBankQrLabelVi
                )
            }

            HStack(spacing: 8) {
                if hasFile && !downloadPath.isEmpty {
                    Button {
                        HapticsManager.lightImpact()
                        Task {
                            await downloadAndShareDocument(
                                docType: DirectEntryContract.docTypeBankQr,
                                path: downloadPath,
                                suggestedFileName: nil
                            )
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if downloadingDocType == DirectEntryContract.docTypeBankQr {
                                ProgressView().scaleEffect(0.75)
                            } else {
                                Image(systemName: "arrow.down.doc.fill")
                            }
                            Text("Tải / Chia sẻ QR")
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.white)
                        .foregroundColor(viewModel.selectedTheme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(viewModel.selectedTheme.primary.opacity(0.35), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(downloadingDocType == DirectEntryContract.docTypeBankQr || isUploadingBankQr)
                }

                if canUpload && !entryKey.isEmpty {
                    PhotosPicker(selection: $bankQrPickerItem, matching: .images) {
                        HStack(spacing: 4) {
                            if isUploadingBankQr {
                                ProgressView().scaleEffect(0.75)
                            } else {
                                Image(systemName: "qrcode.viewfinder")
                            }
                            Text(hasFile ? "Đổi ảnh QR" : "Chọn ảnh QR")
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color(hex: 0xEBF3FB))
                        .foregroundColor(Color(hex: 0x1E6BB8))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .disabled(isUploadingBankQr)
                    .onChange(of: bankQrPickerItem) { newItem in
                        guard let newItem else { return }
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self) {
                                let magic = PdfContractMerger.isJpegOrPngData(data)
                                let mime = magic.isSupported ? magic.mimeType : "image/jpeg"
                                let ext = mime == "image/png" ? "png" : "jpg"
                                await uploadBankQrDirectly(
                                    entryKey: entryKey,
                                    entryVersion: entryVersion,
                                    rawData: data,
                                    mimeType: mime,
                                    fileName: "bank-qr-\(Int(Date().timeIntervalSince1970)).\(ext)"
                                )
                            }
                            bankQrPickerItem = nil
                        }
                    }

                    Button {
                        HapticsManager.selection()
                        showBankQrCamera = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "camera.fill")
                            Text("Chụp QR")
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.white)
                        .foregroundColor(SemanticColors.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isUploadingBankQr)
                }

                Spacer()
            }

            Text("Hỗ trợ ảnh JPG hoặc PNG (tối đa 10 MB, không nhận PDF).")
                .font(.caption2)
                .foregroundColor(SemanticColors.textMuted)
        }
        .padding(10)
        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
    }

    private func uploadBankQrDirectly(
        entryKey: String,
        entryVersion: Int?,
        rawData: Data,
        mimeType: String,
        fileName: String
    ) async {
        if let err = DirectEntryContract.validateDocumentUpload(
            docType: DirectEntryContract.docTypeBankQr,
            mimeType: mimeType,
            sizeBytes: rawData.count,
            rawData: rawData
        ) {
            viewModel.showBanner(err.message, isError: true)
            return
        }
        isUploadingBankQr = true
        let att = LocalAttachmentItem(fileName: fileName, mimeType: mimeType, data: rawData)
        let outcome = await viewModel.directEntryService.uploadEntryDocumentAttachmentsWithVersion(
            entryIdUuid: entryKey,
            docType: DirectEntryContract.docTypeBankQr,
            attachments: [att],
            initialEntryVersion: entryVersion
        )
        isUploadingBankQr = false
        switch outcome.result {
        case .success:
            viewModel.showBanner("Đã tải lên ảnh mã QR nhận tiền.")
            await loadFullWorkerDetail()
        case .failure(let msg, _, _, _):
            viewModel.showBanner(msg, isError: true)
            await loadFullWorkerDetail()
        }
    }

    @ViewBuilder
    private func adminDeleteEpisodeConfirmationSheet(
        entryKey: String,
        expectedVersion: Int,
        workerName: String,
        projectName: String
    ) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.title3)
                            .foregroundColor(SemanticColors.dangerText)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Xóa đợt làm việc của \(workerName.isEmpty ? "NLĐ" : workerName)?")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Text("Dự án: \(projectName.isEmpty ? "—" : projectName) · Phiên bản v\(expectedVersion). Thao tác dành cho BoD / Admin và không thể hoàn tác nếu đợt làm việc chưa phát sinh ứng lương, điều động hoặc bảng lương.")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(12)
                    .background(SemanticColors.dangerBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Lý do xóa đợt làm việc (3–500 ký tự) *")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.dangerText)
                        TextField("Nhập lý do xóa đợt làm việc...", text: $adminDeleteReason, axis: .vertical)
                            .lineLimit(3...6)
                            .font(.subheadline)
                            .padding(10)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        Text("\(adminDeleteReason.trimmingCharacters(in: .whitespacesAndNewlines).count)/500 ký tự")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(SemanticColors.textMuted)
                    }

                    if let err = adminDeleteError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    Button(role: .destructive) {
                        KeyboardDismissal.dismiss()
                        let trimmed = adminDeleteReason.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let validationErr = DirectEntryContract.validateEpisodeDeleteReason(trimmed) {
                            adminDeleteError = validationErr
                            return
                        }
                        adminDeleteError = nil
                        isDeletingEpisode = true
                        Task {
                            let outcome = await viewModel.adminDeleteWorkerEpisode(
                                entryId: entryKey,
                                expectedVersion: entryDetail?.entryVersion ?? expectedVersion,
                                reason: trimmed
                            )
                            isDeletingEpisode = false
                            if let latest = outcome.refreshedDetail {
                                entryDetail = latest
                            }
                            if outcome.deleted {
                                showAdminDeleteEpisodeSheet = false
                                dismiss()
                            } else if let errMsg = outcome.errorMessage {
                                adminDeleteError = errMsg
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isDeletingEpisode {
                                ProgressView().tint(.white).scaleEffect(0.85)
                            } else {
                                Image(systemName: "trash.fill")
                            }
                            Text(isDeletingEpisode ? "Đang xóa đợt làm việc..." : "Xác nhận xóa đợt làm việc")
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(SemanticColors.dangerText)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isDeletingEpisode)
                    .accessibilityIdentifier("confirm_admin_delete_episode_button")
                }
                .padding(16)
            }
            .background(SemanticColors.canvasCalm)
            .navigationTitle("Xóa đợt làm việc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") {
                        showAdminDeleteEpisodeSheet = false
                    }
                    .disabled(isDeletingEpisode)
                }
            }
        }
    }

    @ViewBuilder
    private func workerDetailDocumentCard(
        title: String,
        docType: String,
        doc: WorkerDocumentSummary?,
        fallbackPreviewPath: String?,
        fallbackDownloadPath: String?
    ) -> some View {
        let previewPath = pickNonEmpty(doc?.previewPath, fallbackPreviewPath)
        let downloadPath = docType == DirectEntryContract.docTypeWorkerPortrait
            ? pickNonEmpty(previewPath, doc?.downloadPath, fallbackDownloadPath)
            : pickNonEmpty(doc?.downloadPath, fallbackDownloadPath, previewPath)
        let hasFile = (doc?.hasFile == true) || !previewPath.isEmpty || !downloadPath.isEmpty
        let isInherited = !(doc?.inheritedFromEntryId ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                Text(hasFile ? "Đã có tệp trên hệ thống" : "Chưa có tệp")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(hasFile ? SemanticColors.successText : SemanticColors.textMuted)
            }

            if isInherited {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 10, weight: .bold))
                    Text("Kế thừa từ hồ sơ gốc")
                        .font(.system(size: 10, weight: .bold))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(SemanticColors.infoBg)
                .foregroundColor(SemanticColors.infoText)
                .clipShape(Capsule())
            }

            if !previewPath.isEmpty && docType != DirectEntryContract.docTypeEmploymentContract {
                AuthenticatedRemoteImageView(
                    path: previewPath,
                    maxHeight: 190,
                    contentMode: .fit,
                    previewTitle: DirectEntryContract.documentTypeLabelVi(docType)
                )
            }

            if hasFile && !downloadPath.isEmpty {
                HStack {
                    Button {
                        HapticsManager.lightImpact()
                        Task {
                            await downloadAndShareDocument(
                                docType: docType,
                                path: downloadPath,
                                suggestedFileName: nil
                            )
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if downloadingDocType == docType {
                                ProgressView().scaleEffect(0.75)
                            } else {
                                Image(systemName: "arrow.down.doc.fill")
                            }
                            Text(docType == DirectEntryContract.docTypeEmploymentContract ? "Xem / Tải hợp đồng" : "Tải / Chia sẻ ảnh")
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .foregroundColor(viewModel.selectedTheme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(viewModel.selectedTheme.primary.opacity(0.35), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(downloadingDocType == docType)

                    Spacer()
                }
            }
        }
        .padding(10)
        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
    }

    private func downloadAndShareDocument(
        docType: String,
        path: String,
        suggestedFileName: String?
    ) async {
        downloadingDocType = docType
        let res = await BackendHttpClient.shared.fetchBinaryData(path: path, useCache: false)
        downloadingDocType = nil
        if res.isSuccess && !res.rawData.isEmpty {
            let data = res.rawData
            let mime = (res.headers["Content-Type"] as? String)
                ?? (res.headers["content-type"] as? String)
                ?? ""
            let ext: String
            if mime.lowercased().contains("pdf") || docType == DirectEntryContract.docTypeEmploymentContract {
                ext = "pdf"
            } else if mime.lowercased().contains("png") {
                ext = "png"
            } else {
                ext = "jpg"
            }
            let baseName = (suggestedFileName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let fileName = baseName.isEmpty ? "\(docType.lowercased())-\(Int(Date().timeIntervalSince1970)).\(ext)" : baseName
            let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            do {
                try data.write(to: tempUrl, options: [.atomic])
                downloadedShareUrl = tempUrl
            } catch {
                viewModel.showBanner("Không thể lưu tệp tạm để mở.", isError: true)
            }
        } else {
            viewModel.showBanner(res.errorMessage ?? "Không thể tải tệp đính kèm.", isError: true)
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.caption)
                .foregroundColor(SemanticColors.textMuted)
            Spacer()
            Text(value.isEmpty ? "—" : value)
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .textSelection(.enabled)
                .foregroundColor(SemanticColors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - PR #101 Temporary Loan Decision Sheet ("Xác nhận tăng cường tạm thời")

public struct TemporaryLoanDecisionSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var note: String = ""

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let context = viewModel.activeTemporaryLoanDecisionContext
        let homeProject = (context?.homeProjectName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let targetProject = (context?.targetProjectName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let workerName = (context?.workerName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let context {
                        // Calm Summary Card
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                HrpInitialsAvatar(
                                    fullName: workerName.isEmpty ? "NLĐ" : workerName,
                                    tint: Color(hex: 0xEA580C),
                                    size: 40
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(workerName.isEmpty ? "Người lao động" : workerName)
                                        .font(.headline)
                                        .foregroundColor(SemanticColors.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("Yêu cầu tăng cường tạm thời")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textSecondary)
                                }
                            }

                            Divider()

                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .top) {
                                    Text("Tăng cường từ")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textMuted)
                                    Spacer()
                                    Text(homeProject.isEmpty ? "Dự án gốc" : homeProject)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(SemanticColors.textPrimary)
                                        .multilineTextAlignment(.trailing)
                                }

                                HStack(alignment: .top) {
                                    Text("Đến dự án")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textMuted)
                                    Spacer()
                                    Text(targetProject.isEmpty ? "Dự án nhận tăng cường" : targetProject)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(Color(hex: 0xEA580C))
                                        .multilineTextAlignment(.trailing)
                                }
                            }

                            HStack(spacing: 6) {
                                Image(systemName: "info.circle.fill")
                                    .font(.caption2)
                                Text("Không tính trùng KPI 30 ngày")
                                    .font(.caption2.weight(.semibold))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.chipSelectedBg)
                            .foregroundColor(SemanticColors.chipSelectedText)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .padding(14)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .stroke(SemanticColors.cardHairline, lineWidth: 0.75)
                        )
                        .accessibilityIdentifier("temporary_loan_decision_card_\(context.targetEntryId)")

                        // Optional Note Field
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Ghi chú (tùy chọn)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            TextField("Nhập ghi chú phản hồi (không bắt buộc)...", text: $note, axis: .vertical)
                                .lineLimit(2...4)
                                .submitLabel(.done)
                                .font(.subheadline)
                                .foregroundColor(SemanticColors.textPrimary)
                                .padding(11)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(SemanticColors.cardHairline, lineWidth: 1)
                                )
                                .disabled(viewModel.temporaryLoanDecisionSubmitting)
                                .accessibilityIdentifier("temporary_loan_decision_note_field")
                        }

                        if let err = viewModel.temporaryLoanDecisionError, !err.isEmpty {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.dangerText)
                                Text(err)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.dangerText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        if viewModel.temporaryLoanDecisionSubmitting {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .scaleEffect(0.85)
                                Text("Đang gửi quyết định tăng cường...")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 6)
                        }
                    } else {
                        Text("Không có yêu cầu tăng cường nào đang chọn.")
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 32)
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(SemanticColors.canvasCalm)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Xử lý tăng cường tạm thời")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        viewModel.temporaryLoanDecisionError = nil
                        viewModel.activeTemporaryLoanDecisionContext = nil
                        dismiss()
                    }
                    .disabled(viewModel.temporaryLoanDecisionSubmitting)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if viewModel.activeTemporaryLoanDecisionContext != nil {
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(SemanticColors.cardHairline)
                            .frame(height: 0.5)
                        VStack(spacing: 8) {
                            Button {
                                KeyboardDismissal.dismiss()
                                HapticsManager.success()
                                Task {
                                    let ok = await viewModel.submitTemporaryLoanDecision(
                                        decision: "APPROVE",
                                        note: note
                                    )
                                    if ok {
                                        dismiss()
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if viewModel.temporaryLoanDecisionSubmitting {
                                        ProgressView().tint(.white).scaleEffect(0.85)
                                    } else {
                                        Image(systemName: "checkmark.circle.fill")
                                    }
                                    Text("Xác nhận tăng cường")
                                        .font(.subheadline.weight(.bold))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(Color(hex: 0xEA580C))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .disabled(viewModel.temporaryLoanDecisionSubmitting)
                            .accessibilityIdentifier("temporary_loan_approve_button")

                            Button {
                                KeyboardDismissal.dismiss()
                                HapticsManager.warning()
                                Task {
                                    let ok = await viewModel.submitTemporaryLoanDecision(
                                        decision: "REJECT",
                                        note: note
                                    )
                                    if ok {
                                        dismiss()
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "xmark.circle.fill")
                                    Text("Từ chối tăng cường")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(SemanticColors.dangerBg)
                                .foregroundColor(SemanticColors.dangerText)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(SemanticColors.dangerBorder, lineWidth: 1)
                                )
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                            .disabled(viewModel.temporaryLoanDecisionSubmitting)
                            .accessibilityIdentifier("temporary_loan_reject_button")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.white)
                    }
                }
            }
        }
    }
}

// MARK: - Privileged Worker Profile / CCCD Edit Sheet (`POST /worker-profiles/{workerId}/privileged-edit`)

struct PrivilegedWorkerProfileEditSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    let initialProfile: WorkerProfileDetail
    @Environment(\.dismiss) private var dismiss

    @State private var input: WorkerProfilePrivilegedEditInput = WorkerProfilePrivilegedEditInput()
    @State private var hasInitialized: Bool = false

    var body: some View {
        let theme = viewModel.selectedTheme
        let liveProfile = viewModel.selectedWorkerProfileDetail ?? initialProfile
        let canEditCccd = liveProfile.allowedActions.canPrivilegedEditCccd && !liveProfile.cccdLocked
        let isOriginalPhoneMasked = HrpMaskedPhone.isMasked(
            liveProfile.phone,
            phoneMaskedFlag: liveProfile.phoneMasked
        )

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("\(liveProfile.workerCode) · v\(liveProfile.version)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundColor(theme.primary)
                        Spacer()
                        if liveProfile.cccdLocked {
                            Text("CCCD đã khóa theo tài khoản")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.warningText)
                        }
                    }

                    if let conflict = viewModel.privilegedProfileEditConflictBanner, !conflict.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(SemanticColors.warningText)
                            Text(conflict)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.warningText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.warningBg)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                    }

                    if let err = viewModel.privilegedProfileEditError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                    }

                    // Required Reason Field
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Lý do chỉnh sửa đặc quyền *")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(SemanticColors.dangerText)
                        TextField("Nhập lý do chỉnh sửa hồ sơ gốc (bắt buộc)...", text: $input.reason)
                            .submitLabel(.done)
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textPrimary)
                            .padding(10)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(
                                        input.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                            ? SemanticColors.dangerBorder
                                            : SemanticColors.borderSubtle,
                                        lineWidth: 1
                                    )
                            )
                    }

                    privilegedField("Họ và tên *", text: $input.displayName)

                    if canEditCccd {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Số CCCD (12 chữ số)")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            TextField("Nhập đủ 12 chữ số CCCD", text: Binding(
                                get: { input.nationalId },
                                set: { input.nationalId = String($0.filter { $0.isASCII && $0.isNumber }.prefix(12)) }
                            ))
                            .keyboardType(.numberPad)
                            .submitLabel(.done)
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(SemanticColors.textPrimary)
                            .padding(10)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Số CCCD (Chỉ đọc)")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                            HStack {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                                Text(liveProfile.nationalId ?? liveProfile.nationalIdMasked ?? "—")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.surfaceMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Giới tính")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HStack(spacing: 8) {
                            ForEach(["Nam", "Nữ", "Khác"], id: \.self) { g in
                                let selected = input.gender.caseInsensitiveCompare(g) == .orderedSame
                                Button {
                                    input.gender = selected ? "" : g
                                } label: {
                                    Text(g)
                                        .font(.caption.weight(selected ? .bold : .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(selected ? theme.primary : SemanticColors.surfaceMuted)
                                        .foregroundColor(selected ? .white : SemanticColors.textPrimary)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    privilegedField("Ngày sinh (dd/MM/yyyy)", text: $input.dateOfBirth, placeholder: "VD: 15/08/1995")
                    VStack(alignment: .leading, spacing: 4) {
                        privilegedField(
                            "Số điện thoại",
                            text: $input.phone,
                            placeholder: isOriginalPhoneMasked
                                ? HrpMaskedPhone.placeholder(maskedPhone: liveProfile.phone)
                                : "09...",
                            keyboard: .phonePad
                        )
                        if isOriginalPhoneMasked {
                            Text(HrpMaskedPhone.keepUnchangedHint)
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                    }
                    privilegedField("Địa chỉ / Quê quán", text: $input.address)
                    privilegedField("Ngày cấp CCCD (dd/MM/yyyy)", text: $input.nationalIdIssuedAt, placeholder: "VD: 20/10/2021")
                    privilegedField("Nơi cấp CCCD", text: $input.nationalIdIssuedPlace)
                }
                .padding(14)
            }
            .background(theme.background)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Sửa hồ sơ gốc (Đặc quyền)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        KeyboardDismissal.dismiss()
                        Task {
                            let ok = await viewModel.submitPrivilegedWorkerProfileEdit(
                                workerId: liveProfile.workerId,
                                expectedVersion: liveProfile.version,
                                baseline: liveProfile,
                                input: input
                            )
                            if ok {
                                dismiss()
                            }
                        }
                    } label: {
                        if viewModel.privilegedProfileEditSaving {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Text("Lưu")
                                .fontWeight(.bold)
                        }
                    }
                    .disabled(viewModel.privilegedProfileEditSaving)
                }
            }
            .onAppear {
                guard !hasInitialized else { return }
                hasInitialized = true
                let maskedPhoneBaseline = HrpMaskedPhone.isMasked(
                    liveProfile.phone,
                    phoneMaskedFlag: liveProfile.phoneMasked
                )
                input = WorkerProfilePrivilegedEditInput(
                    displayName: liveProfile.displayName,
                    nationalId: liveProfile.nationalId ?? "",
                    dateOfBirth: HrpDateFormatting.isoToDisplay(liveProfile.dateOfBirth),
                    gender: MiniBiViewModel.workerIdentityGenderToUi(liveProfile.gender),
                    phone: maskedPhoneBaseline ? "" : (liveProfile.phone ?? ""),
                    address: liveProfile.address ?? "",
                    nationalIdIssuedAt: HrpDateFormatting.isoToDisplay(liveProfile.nationalIdIssuedAt),
                    nationalIdIssuedPlace: liveProfile.nationalIdIssuedPlace ?? "",
                    reason: ""
                )
            }
        }
    }

    private func privilegedField(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(SemanticColors.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .submitLabel(.done)
                .font(.subheadline)
                .foregroundColor(SemanticColors.textPrimary)
                .padding(10)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                )
        }
    }
}

// MARK: - Worker Direct Edit Sheet ("Sửa trực tiếp hồ sơ NLĐ")

struct WorkerDirectEditSheet: View {
    @MainActor static var pendingPreselectOffboardEntryId: String? = nil

    @ObservedObject var viewModel: MiniBiViewModel
    let worker: WorkerItem
    @Environment(\.dismiss) private var dismiss

    @State private var form: DirectEditFormInput = DirectEditFormInput()
    @State private var syncedEntryVersion: Int = -1
    @State private var stagedFiles: [String: [LocalAttachmentItem]] = [:]
    @State private var reopenReason: String = ""
    @State private var localReopenReasonError: String? = nil

    @State private var showProjectPicker: Bool = false
    @State private var showRecruiterPicker: Bool = false
    @State private var showCollaboratorPicker: Bool = false
    @State private var showLaborTypePicker: Bool = false
    @State private var showBankPicker: Bool = false

    @State private var portraitPhotoItem: PhotosPickerItem?
    @State private var cccdFrontPhotoItem: PhotosPickerItem?
    @State private var cccdBackPhotoItem: PhotosPickerItem?
    @State private var bankQrPhotoItem: PhotosPickerItem?
    @State private var activeCameraDocType: String?

    var body: some View {
        let theme = viewModel.selectedTheme
        let detail = viewModel.directEditBaselineDetail

        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Header subtitle
                        VStack(alignment: .leading, spacing: 4) {
                            let code = detail?.maNld ?? worker.displayEmployeeCode
                            let ver = detail?.entryVersion ?? worker.entryVersion
                            let name = (detail?.hoTen ?? "").isEmpty ? worker.hoTen : (detail?.hoTen ?? "")
                            Text("\(name)\(code.isEmpty ? "" : " (\(code))") · v\(ver)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textSecondary)
                        }

                        // Error Banner + Detailed Per-Field Error Breakdown
                        if let errorMsg = viewModel.directEditErrorMessage, !errorMsg.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(errorMsg)
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(SemanticColors.dangerText)
                                if !viewModel.directEditFieldErrors.isEmpty {
                                    ForEach(Array(viewModel.directEditFieldErrors.keys.sorted()), id: \.self) { key in
                                        if let fieldErr = viewModel.directEditFieldErrors[key] {
                                            Text("• \(fieldErr)")
                                                .font(.caption2)
                                                .foregroundColor(SemanticColors.dangerText)
                                        }
                                    }
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .cornerRadius(10)
                        }

                        if let savedMsg = viewModel.directEditProfileSavedMessage, !savedMsg.isEmpty {
                            Text(savedMsg)
                                .font(.caption.weight(.bold))
                                .foregroundColor(SemanticColors.successText)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(SemanticColors.successBg)
                                .cornerRadius(10)
                        }

                        if viewModel.directEditLoadingDetail && detail == nil {
                            HStack {
                                Spacer()
                                ProgressView("Đang tải dữ liệu mới nhất từ máy chủ...")
                                    .padding(.vertical, 32)
                                Spacer()
                            }
                        } else if let detail {
                            personalSection(detail: detail)
                            employmentSection(detail: detail)
                            paymentSection()
                            if viewModel.currentUser?.hasCapability("document_upload") == true {
                                documentsSection(detail: detail)
                            }
                        }
                    }
                    .padding(14)
                }

                Divider()

                // Bottom Action Bar
                HStack(spacing: 12) {
                    Button {
                        KeyboardDismissal.dismiss()
                        viewModel.closeDirectEdit()
                        dismiss()
                    } label: {
                        Text("Hủy")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(hex: 0xF1F5F9))
                            .foregroundColor(SemanticColors.textPrimary)
                            .cornerRadius(10)
                    }
                    .buttonStyle(.plain)

                    Button {
                        KeyboardDismissal.dismiss()
                        localReopenReasonError = nil
                        let requiresOffReason = detail.map { requiresOffEmploymentEditReason(detail: $0) } ?? false
                        let nextStatusUpper = form.employmentStatusCode
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .uppercased()
                        let trimmedReopenReason = reopenReason.trimmingCharacters(in: .whitespacesAndNewlines)
                        if requiresOffReason && trimmedReopenReason.isEmpty {
                            localReopenReasonError = nextStatusUpper != "OFF"
                                ? "Vui lòng nhập lý do khôi phục trạng thái."
                                : "Vui lòng nhập lý do chỉnh sửa thông tin nghỉ việc."
                            return
                        }
                        Task {
                            await viewModel.submitDirectEditProfileAndDocuments(
                                form: form,
                                stagedFiles: stagedFiles,
                                reason: requiresOffReason ? trimmedReopenReason : nil,
                                onAllComplete: {
                                    dismiss()
                                }
                            )
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if viewModel.directEditSavingProfile {
                                ProgressView().tint(.white).scaleEffect(0.85)
                            }
                            Text("Lưu thay đổi")
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(theme.primary)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.directEditLoadingDetail || viewModel.directEditSavingProfile || detail == nil)
                }
                .padding(14)
                .background(Color.white)
            }
            .background(theme.background)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Sửa trực tiếp hồ sơ")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: viewModel.directEditBaselineDetail) { newDetail in
                guard let newDetail else { return }
                if syncedEntryVersion < 0 {
                    syncedEntryVersion = newDetail.entryVersion
                    var initialForm = DirectEntryService.buildDirectEditFormInput(from: newDetail)
                    applyPendingOffboardPreselectIfNeeded(for: newDetail, into: &initialForm)
                    form = initialForm
                } else if syncedEntryVersion != newDetail.entryVersion {
                    // Preserve user's unsaved draft edits when baseline version is refreshed after a 409 conflict
                    syncedEntryVersion = newDetail.entryVersion
                }
            }
            .onAppear {
                if let detail = viewModel.directEditBaselineDetail, syncedEntryVersion < 0 {
                    syncedEntryVersion = detail.entryVersion
                    var initialForm = DirectEntryService.buildDirectEditFormInput(from: detail)
                    applyPendingOffboardPreselectIfNeeded(for: detail, into: &initialForm)
                    form = initialForm
                }
            }
            .sheet(isPresented: $showProjectPicker) {
                let projectItems: [(id: String, label: String)] = {
                    if !viewModel.directEntryOptions.catalogProjects.isEmpty {
                        return viewModel.directEntryOptions.catalogProjects.map { ($0.projectId, $0.displayName) }
                    }
                    return viewModel.directEntryOptions.projects.map { ($0, $0) }
                }()
                DirectEntrySearchablePickerSheet(
                    title: "Chọn dự án",
                    placeholder: "Tìm tên dự án...",
                    items: projectItems,
                    allowCustomInput: false
                ) { selectedId, selectedLabel in
                    form.projectId = selectedId
                    form.duAn = selectedLabel
                }
            }
            .sheet(isPresented: $showLaborTypePicker) {
                let laborItems: [(id: String, label: String)] = viewModel.directEntryOptions.catalogLaborTypes.map {
                    ($0.laborTypeKey, $0.displayName)
                }
                DirectEntrySearchablePickerSheet(
                    title: "Chọn loại hình lao động",
                    placeholder: "Tìm loại hình lao động...",
                    items: laborItems,
                    allowCustomInput: false
                ) { selectedKey, selectedLabel in
                    form.laborTypeKey = selectedKey
                    form.nganhNghe = selectedLabel
                }
            }
            .sheet(isPresented: $showRecruiterPicker) {
                let targetProvider = form.sourceMode.apiProviderType
                let filtered = viewModel.directEntryOptions.catalogRecruiters.filter {
                    $0.providerType.lowercased() == targetProvider
                }
                let recruiterItems: [(id: String, label: String)] = filtered.map {
                    ($0.recruiterId, $0.label)
                }
                DirectEntrySearchablePickerSheet(
                    title: form.sourceMode == .vendor ? "Chọn Nhà cung cấp (Vendor)" : "Chọn Người tuyển (HRP)",
                    placeholder: "Tìm tên người tuyển hoặc mã...",
                    items: recruiterItems,
                    allowCustomInput: false
                ) { selectedId, selectedLabel in
                    form.recruiterId = selectedId
                    let cleanName = selectedLabel.components(separatedBy: " · ").first ?? selectedLabel
                    form.nguoiTuyen = cleanName.replacingOccurrences(of: "Vendor: ", with: "")
                }
            }
            .sheet(isPresented: $showCollaboratorPicker) {
                let collabItems: [(id: String, label: String)] = viewModel.directEntryOptions.activeCollaborators.map {
                    ($0.collaboratorId, $0.displayName)
                }
                DirectEntrySearchablePickerSheet(
                    title: "Chọn Cộng tác viên (CTV)",
                    placeholder: "Tìm tên hoặc mã CTV...",
                    items: collabItems,
                    allowCustomInput: false
                ) { selectedId, selectedLabel in
                    form.sourceMode = .ctv
                    form.collaboratorId = selectedId
                    form.collaboratorDisplayName = selectedLabel
                }
            }
            .sheet(isPresented: $showBankPicker) {
                var bankItems: [(id: String, label: String)] = VietQrBankCatalog.banks.map {
                    ($0.shortName, "\($0.shortName) — \($0.fullName)")
                }
                bankItems.insert(("__CUSTOM__", "Khác (nhập tên ngân hàng tham chiếu)"), at: 0)
                return DirectEntrySearchablePickerSheet(
                    title: "Chọn ngân hàng VietQR",
                    placeholder: "Tìm tên viết tắt hoặc tên đầy đủ ngân hàng...",
                    items: bankItems,
                    allowCustomInput: true
                ) { selectedId, _ in
                    if selectedId == "__CUSTOM__" {
                        form.isCustomBank = true
                        form.bankId = nil
                        form.bankName = ""
                    } else if let matched = VietQrBankCatalog.banks.first(where: { $0.shortName == selectedId }) {
                        form.isCustomBank = false
                        form.bankId = matched.id
                        form.bankName = matched.shortName
                    } else {
                        form.isCustomBank = true
                        form.bankId = nil
                        form.customBankName = selectedId
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { activeCameraDocType != nil },
                set: { if !$0 { activeCameraDocType = nil } }
            )) {
                if let docType = activeCameraDocType {
                    CameraPhotoCaptureSheet { data in
                        let item = LocalAttachmentItem(
                            fileName: "chup-\(docType.lowercased())-\(Int(Date().timeIntervalSince1970)).jpg",
                            mimeType: "image/jpeg",
                            data: data
                        )
                        stagedFiles[docType] = [item]
                        activeCameraDocType = nil
                    }
                }
            }
        }
    }

    @MainActor
    private func applyPendingOffboardPreselectIfNeeded(
        for detail: WorkerEntryDetail,
        into targetForm: inout DirectEditFormInput
    ) {
        guard let pendingId = Self.pendingPreselectOffboardEntryId,
              !pendingId.isEmpty,
              (pendingId == detail.entryId || pendingId == detail.employeeCode || pendingId == worker.entryId || pendingId == worker.maNld) else {
            return
        }
        Self.pendingPreselectOffboardEntryId = nil
        let wasAlreadyOff = detail.employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "OFF"
        targetForm.employmentStatusCode = "OFF"
        if !wasAlreadyOff || targetForm.employmentEffectiveDate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let guidance = viewModel.resolveSmartOffDateGuidance(for: detail, fallbackWorker: worker)
            targetForm.employmentEffectiveDate = guidance.defaultEffectiveDateUi
        }
    }

    private func fieldError(_ primaryKey: String, _ fallbackKey: String? = nil) -> String? {
        if let err = viewModel.directEditFieldErrors[primaryKey], !err.isEmpty {
            return err
        }
        if let fallbackKey, let err = viewModel.directEditFieldErrors[fallbackKey], !err.isEmpty {
            return err
        }
        return nil
    }

    @ViewBuilder
    private func personalSection(detail: WorkerEntryDetail) -> some View {
        let theme = viewModel.selectedTheme
        let isPhoneMasked = HrpMaskedPhone.isMasked(detail.phone, phoneMaskedFlag: detail.phoneMasked)
        let isBlankOnMaskedPhone = isPhoneMasked && form.sdt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(alignment: .leading, spacing: 10) {
            Text("Thông tin cá nhân")
                .font(.subheadline.weight(.bold))
                .foregroundColor(theme.primary)

            directEditTextField("Họ và tên *", text: $form.hoTen, error: fieldError("display_name", "ho_ten"))

            VStack(alignment: .leading, spacing: 4) {
                Text("Giới tính")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(SemanticColors.textSecondary)
                HStack(spacing: 8) {
                    ForEach(["Nam", "Nữ", "Khác"], id: \.self) { g in
                        let selected = form.gioiTinh.caseInsensitiveCompare(g) == .orderedSame
                        Button {
                            form.gioiTinh = selected ? "" : g
                        } label: {
                            Text(g)
                                .font(.caption.weight(selected ? .bold : .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(selected ? theme.primary : Color(hex: 0xF1F5F9))
                                .foregroundColor(selected ? .white : SemanticColors.textPrimary)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            directEditTextField(
                "Ngày sinh (DD/MM/YYYY)",
                text: $form.ngaySinh,
                placeholder: "VD: 15/08/1995",
                error: fieldError("date_of_birth", "ngay_sinh")
            )
            directEditTextField(
                "Số CCCD (12 chữ số)",
                text: $form.soCccd,
                keyboard: .numberPad,
                error: fieldError("national_id", "national_id_number")
            )
            directEditTextField(
                "Ngày cấp CCCD (DD/MM/YYYY)",
                text: $form.ngayCapCccd,
                placeholder: "VD: 20/10/2021",
                error: fieldError("national_id_issued_at", "national_id_issue_date")
            )
            directEditTextField(
                "Nơi cấp CCCD",
                text: $form.noiCapCccd,
                error: fieldError("national_id_issued_place", "noi_cap_cccd")
            )
            directEditTextField(
                "Địa chỉ / Quê quán",
                text: $form.queQuan,
                error: fieldError("address", "que_quan")
            )
            VStack(alignment: .leading, spacing: 4) {
                directEditTextField(
                    "Số điện thoại",
                    text: $form.sdt,
                    placeholder: isPhoneMasked
                        ? HrpMaskedPhone.placeholder(maskedPhone: detail.phone)
                        : "Nhập số điện thoại",
                    keyboard: .phonePad,
                    error: isBlankOnMaskedPhone ? nil : fieldError("phone", "sdt")
                )
                if isPhoneMasked {
                    Text(HrpMaskedPhone.keepUnchangedHint)
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textSecondary)
                }
            }
        }
        .padding(14)
        .background(Color.white)
        .cornerRadius(12)
    }

    private func requiresOffEmploymentEditReason(detail: WorkerEntryDetail) -> Bool {
        let baselineWasOff = detail.employmentStatus
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased() == "OFF"
        guard baselineWasOff else { return false }
        let nextStatusUpper = form.employmentStatusCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        if nextStatusUpper != "OFF" {
            return true
        }
        let baseEff = (detail.employmentEffectiveDate.isEmpty ? detail.firstWorkDate : detail.employmentEffectiveDate)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let nextEff = DirectEntryContract.uiDateToIsoDate(form.employmentEffectiveDate)
        if !nextEff.isEmpty && nextEff != baseEff {
            return true
        }
        let baseLeave = (detail.employmentLeaveReason ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nextLeave = form.leaveReason.trimmingCharacters(in: .whitespacesAndNewlines)
        return nextLeave != baseLeave
    }

    @ViewBuilder
    private func employmentSection(detail: WorkerEntryDetail) -> some View {
        let theme = viewModel.selectedTheme
        let requiresOffReason = requiresOffEmploymentEditReason(detail: detail)
        let nextStatusUpper = form.employmentStatusCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        VStack(alignment: .leading, spacing: 10) {
            Text("Thông tin công việc")
                .font(.subheadline.weight(.bold))
                .foregroundColor(theme.primary)

            directEditTextField(
                "Mã NLĐ (hrp-MMYY-XXXXXX) *",
                text: $form.maNld,
                placeholder: "VD: hrp-1026-000123",
                error: fieldError("employee_code", "ma_nld")
            )

            // PR #132 Borrowed CCCD fields in Privileged Edit
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(
                    get: { form.isBorrowedId },
                    set: { next in
                        form.isBorrowedId = next
                        if !next {
                            form.borrowedHolderFullName = ""
                            form.borrowedHolderCccd = ""
                        }
                    }
                )) {
                    Text("Mượn CCCD cho đợt làm việc này")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SemanticColors.textPrimary)
                }
                .tint(theme.primary)
                .accessibilityIdentifier("direct_edit_is_borrowed_id_toggle")

                if form.isBorrowedId {
                    directEditTextField(
                        "Họ tên người cho mượn CCCD *",
                        text: $form.borrowedHolderFullName,
                        placeholder: "VD: Nguyễn Văn A",
                        error: fieldError("borrowed_holder_full_name")
                    )
                    directEditTextField(
                        "Số CCCD 12 số người cho mượn *",
                        text: Binding(
                            get: { form.borrowedHolderCccd },
                            set: { val in
                                form.borrowedHolderCccd = String(val.filter { $0.isASCII && $0.isNumber }.prefix(12))
                            }
                        ),
                        placeholder: (detail.isBorrowedId && detail.borrowedHolderCccd == nil && !(detail.borrowedHolderCccdMasked ?? "").isEmpty)
                            ? "Đã ẩn (\(detail.borrowedHolderCccdMasked ?? "")) — để trống để giữ nguyên"
                            : "Nhập đủ 12 chữ số (giữ số 0 đầu)",
                        keyboard: .numberPad,
                        error: fieldError("borrowed_holder_cccd")
                    )
                }
            }
            .padding(10)
            .background(form.isBorrowedId ? SemanticColors.warningBg : Color(hex: 0xF8FAFC))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(form.isBorrowedId ? SemanticColors.warningBorder : SemanticColors.borderSubtle, lineWidth: 1)
            )

            directEditPickerButton(
                label: "Dự án",
                value: form.duAn.isEmpty ? "Chọn dự án..." : form.duAn,
                error: fieldError("project_id", "du_an")
            ) {
                KeyboardDismissal.dismiss()
                showProjectPicker = true
            }

            directEditPickerButton(
                label: "Loại hình lao động",
                value: form.nganhNghe.isEmpty ? "Chọn loại hình lao động..." : form.nganhNghe,
                error: fieldError("labor_type", "nganh_nghe")
            ) {
                KeyboardDismissal.dismiss()
                showLaborTypePicker = true
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Nguồn tuyển")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(SemanticColors.textSecondary)
                let showCtvSource = viewModel.directEntryOptions.supportsCollaborators
                    || !viewModel.directEntryOptions.catalogCollaborators.isEmpty
                    || form.sourceMode == .ctv
                let sourceModes: [WorkerSourceMode] = showCtvSource
                    ? [.hrpDirect, .vendor, .ctv]
                    : [.hrpDirect, .vendor]
                HStack(spacing: 8) {
                    ForEach(sourceModes) { mode in
                        let selected = form.sourceMode == mode
                        Button {
                            KeyboardDismissal.dismiss()
                            form.switchSourceMode(to: mode)
                        } label: {
                            Text(mode.displayTitle)
                                .font(.caption.weight(selected ? .bold : .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(selected ? theme.primaryLight : Color(hex: 0xF8FAFC))
                                .foregroundColor(selected ? theme.primary : SemanticColors.textSecondary)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            directEditPickerButton(
                label: form.sourceMode == .vendor ? "Nhà cung cấp (Vendor)" : (form.sourceMode == .ctv ? "Người tuyển (HRP)" : "Người tuyển"),
                value: form.nguoiTuyen.isEmpty ? (form.sourceMode == .vendor ? "Chọn Nhà cung cấp (Vendor)..." : "Chọn người tuyển...") : form.nguoiTuyen,
                error: fieldError("recruiter_id", "nguoi_tuyen")
            ) {
                KeyboardDismissal.dismiss()
                showRecruiterPicker = true
            }

            if form.sourceMode == .ctv {
                let matchedCatalogCollab = viewModel.directEntryOptions.catalogCollaborators.first(where: {
                    $0.collaboratorId == form.collaboratorId
                })
                let isHistoricalInactive = !form.collaboratorId.isEmpty && (matchedCatalogCollab?.active == false)
                let baseCollabDisplay = form.collaboratorDisplayName.isEmpty ? form.collaboratorId : form.collaboratorDisplayName
                let collabValueText: String = {
                    if form.collaboratorId.isEmpty {
                        return "Chọn Cộng tác viên (CTV)..."
                    }
                    return isHistoricalInactive ? "\(baseCollabDisplay) (Ngừng HĐ)" : baseCollabDisplay
                }()
                directEditPickerButton(
                    label: "Cộng tác viên (CTV) *",
                    value: collabValueText,
                    error: fieldError("collaborator_id")
                ) {
                    KeyboardDismissal.dismiss()
                    showCollaboratorPicker = true
                }
            }

            directEditTextField(
                "Ngày bắt đầu (DD/MM/YYYY)",
                text: $form.ngayVaoLam,
                placeholder: "VD: 01/10/2026",
                error: fieldError("first_work_date", "started_on")
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("Trạng thái làm việc")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(SemanticColors.textSecondary)
                HStack(spacing: 8) {
                    let isOn = form.employmentStatusCode.uppercased() == "ON"
                    let isOff = form.employmentStatusCode.uppercased() == "OFF"
                    Button {
                        form.employmentStatusCode = "ON"
                    } label: {
                        Text("Đang làm")
                            .font(.caption.weight(isOn ? .bold : .medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isOn ? theme.primaryLight : Color(hex: 0xF8FAFC))
                            .foregroundColor(isOn ? theme.primary : SemanticColors.textSecondary)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)

                    Button {
                        let wasOff = form.employmentStatusCode.uppercased() == "OFF"
                        form.employmentStatusCode = "OFF"
                        localReopenReasonError = nil
                        if !wasOff || form.employmentEffectiveDate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            let baselineWasOff = detail.employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "OFF"
                            if baselineWasOff && !detail.employmentEffectiveDate.isEmpty {
                                form.employmentEffectiveDate = DirectEntryContract.isoDateToUiDate(detail.employmentEffectiveDate)
                            } else {
                                let guidance = viewModel.resolveSmartOffDateGuidance(for: detail, fallbackWorker: worker)
                                form.employmentEffectiveDate = guidance.defaultEffectiveDateUi
                            }
                        }
                    } label: {
                        Text(detail.isTemporaryLoan ? "Kết thúc tăng cường" : "Đã nghỉ")
                            .font(.caption.weight(isOff ? .bold : .medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isOff ? theme.primaryLight : Color(hex: 0xF8FAFC))
                            .foregroundColor(isOff ? theme.primary : SemanticColors.textSecondary)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            if requiresOffReason {
                let isReopen = nextStatusUpper != "OFF"
                directEditTextField(
                    isReopen ? "Lý do khôi phục trạng thái *" : "Lý do chỉnh sửa thông tin nghỉ việc *",
                    text: Binding(
                        get: { reopenReason },
                        set: {
                            reopenReason = $0
                            if !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                localReopenReasonError = nil
                            }
                        }
                    ),
                    placeholder: isReopen
                        ? "Nhập lý do khôi phục trạng thái làm việc..."
                        : "Nhập lý do chỉnh sửa ngày/lý do nghỉ việc...",
                    error: localReopenReasonError ?? fieldError("reason", "edit_reason")
                )
            }

            if form.employmentStatusCode.uppercased() == "OFF" {
                WorkerOffDatePickerField(
                    label: detail.isTemporaryLoan
                        ? "Ngày kết thúc tăng cường *"
                        : "Ngày hiệu lực nghỉ việc *",
                    effectiveDateUi: $form.employmentEffectiveDate,
                    guidance: viewModel.resolveSmartOffDateGuidance(for: detail, fallbackWorker: worker),
                    error: fieldError("employment_effective_date", "effective_date")
                )
                directEditTextField(
                    detail.isTemporaryLoan
                        ? "Lý do kết thúc tăng cường *"
                        : "Lý do nghỉ việc *",
                    text: $form.leaveReason,
                    placeholder: detail.isTemporaryLoan
                        ? "Nhập lý do kết thúc tăng cường..."
                        : "Nhập lý do nghỉ việc...",
                    error: fieldError("employment_leave_reason", "reason")
                )
            }
        }
        .padding(14)
        .background(Color.white)
        .cornerRadius(12)
    }

    @ViewBuilder
    private func paymentSection() -> some View {
        let theme = viewModel.selectedTheme
        VStack(alignment: .leading, spacing: 10) {
            Text("Thông tin ngân hàng")
                .font(.subheadline.weight(.bold))
                .foregroundColor(theme.primary)

            directEditTextField(
                "Tên chủ tài khoản",
                text: $form.chuTaiKhoan,
                error: fieldError("account_holder_name", "payment")
            )
            VStack(alignment: .leading, spacing: 4) {
                let accErr = fieldError("account_number", "so_tai_khoan")
                Text("Số tài khoản (chữ không dấu / số)")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(accErr != nil ? SemanticColors.dangerText : SemanticColors.textSecondary)
                TextField(
                    "Nhập STK (chữ không dấu / số)",
                    text: Binding(
                        get: { form.soTaiKhoan },
                        set: { form.soTaiKhoan = DirectEntryContract.sanitizePaymentAccountInput($0) }
                    )
                )
                .keyboardType(.asciiCapable)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.characters)
                .submitLabel(.done)
                .font(.subheadline.monospaced())
                .foregroundColor(SemanticColors.textPrimary)
                .padding(10)
                .background(Color(hex: 0xF8FAFC))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(accErr != nil ? SemanticColors.dangerText : SemanticColors.borderSubtle, lineWidth: 1)
                )
                if let accErr, !accErr.isEmpty {
                    Text(accErr)
                        .font(.caption2)
                        .foregroundColor(SemanticColors.dangerText)
                }
            }

            let bankLabel: String = {
                if form.isCustomBank {
                    return "Khác (nhập tên ngân hàng tham chiếu)"
                }
                if !form.nganHang.isEmpty {
                    return form.nganHang
                }
                return "Chọn ngân hàng VietQR..."
            }()

            directEditPickerButton(
                label: "Ngân hàng",
                value: bankLabel,
                error: nil
            ) {
                KeyboardDismissal.dismiss()
                showBankPicker = true
            }

            if form.isCustomBank {
                directEditTextField(
                    "Tên ngân hàng tham chiếu *",
                    text: $form.customBankName,
                    placeholder: "Nhập tên ngân hàng...",
                    error: fieldError("payment", "ngan_hang")
                )
            } else if let bankErr = fieldError("payment", "ngan_hang") {
                Text(bankErr)
                    .font(.caption2)
                    .foregroundColor(SemanticColors.dangerText)
            }
        }
        .padding(14)
        .background(Color.white)
        .cornerRadius(12)
    }

    @ViewBuilder
    private func documentsSection(detail: WorkerEntryDetail) -> some View {
        let theme = viewModel.selectedTheme
        VStack(alignment: .leading, spacing: 12) {
            Text("Hồ sơ đính kèm")
                .font(.subheadline.weight(.bold))
                .foregroundColor(theme.primary)

            directEditSingleImageDocCard(
                title: "1. Ảnh chân dung NLĐ",
                docType: DirectEntryContract.docTypeWorkerPortrait,
                existingDoc: detail.documents.first(where: { $0.docType == DirectEntryContract.docTypeWorkerPortrait }),
                fallbackPreviewPath: detail.portraitPreviewPath,
                pickerItem: $portraitPhotoItem
            )

            directEditSingleImageDocCard(
                title: "2. CCCD mặt trước",
                docType: DirectEntryContract.docTypeCccdFront,
                existingDoc: detail.documents.first(where: { $0.docType == DirectEntryContract.docTypeCccdFront }),
                fallbackPreviewPath: nil,
                pickerItem: $cccdFrontPhotoItem
            )

            directEditSingleImageDocCard(
                title: "3. CCCD mặt sau",
                docType: DirectEntryContract.docTypeCccdBack,
                existingDoc: detail.documents.first(where: { $0.docType == DirectEntryContract.docTypeCccdBack }),
                fallbackPreviewPath: nil,
                pickerItem: $cccdBackPhotoItem
            )

            VStack(alignment: .leading, spacing: 8) {
                let contractDoc = detail.documents.first(where: { $0.docType == DirectEntryContract.docTypeEmploymentContract })
                HStack {
                    Text("4. Hợp đồng lao động")
                        .font(.caption.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Spacer()
                    Text(contractDoc?.hasFile == true ? "Đã có tệp trên hệ thống" : "Chưa có tệp")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(contractDoc?.hasFile == true ? SemanticColors.successText : SemanticColors.textMuted)
                }

                ContractMultiAttachmentPickerView(
                    title: "Chọn ảnh / PDF hợp đồng mới",
                    attachments: stagedFiles[DirectEntryContract.docTypeEmploymentContract] ?? [],
                    onAddAttachments: { added in
                        var cur = stagedFiles[DirectEntryContract.docTypeEmploymentContract] ?? []
                        cur.append(contentsOf: added)
                        stagedFiles[DirectEntryContract.docTypeEmploymentContract] = cur
                    },
                    onRemoveAttachment: { id in
                        var cur = stagedFiles[DirectEntryContract.docTypeEmploymentContract] ?? []
                        cur.removeAll(where: { $0.id == id })
                        stagedFiles[DirectEntryContract.docTypeEmploymentContract] = cur
                    }
                )

                directEditFileStatusRow(docType: DirectEntryContract.docTypeEmploymentContract)
            }
            .padding(10)
            .background(Color(hex: 0xF8FAFC))
            .cornerRadius(8)

            directEditSingleImageDocCard(
                title: "5. \(DirectEntryContract.docTypeBankQrLabelVi)",
                docType: DirectEntryContract.docTypeBankQr,
                existingDoc: detail.documents.first(where: { $0.docType == DirectEntryContract.docTypeBankQr }),
                fallbackPreviewPath: nil,
                pickerItem: $bankQrPhotoItem
            )
        }
        .padding(14)
        .background(Color.white)
        .cornerRadius(12)
    }

    private func directEditTextField(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        keyboard: UIKeyboardType = .default,
        error: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(error != nil ? SemanticColors.dangerText : SemanticColors.textSecondary)
            TextField(placeholder.isEmpty ? label : placeholder, text: text)
                .keyboardType(keyboard)
                .submitLabel(.done)
                .font(.subheadline)
                .foregroundColor(SemanticColors.textPrimary)
                .padding(10)
                .background(Color(hex: 0xF8FAFC))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(error != nil ? SemanticColors.dangerText : SemanticColors.borderSubtle, lineWidth: 1)
                )
            if let error, !error.isEmpty {
                Text(error)
                    .font(.caption2)
                    .foregroundColor(SemanticColors.dangerText)
            }
        }
    }

    private func directEditPickerButton(
        label: String,
        value: String,
        error: String?,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(error != nil ? SemanticColors.dangerText : SemanticColors.textSecondary)
            Button(action: action) {
                HStack {
                    Text(value)
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(10)
                .background(Color(hex: 0xF8FAFC))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(error != nil ? SemanticColors.dangerText : SemanticColors.borderSubtle, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            if let error, !error.isEmpty {
                Text(error)
                    .font(.caption2)
                    .foregroundColor(SemanticColors.dangerText)
            }
        }
    }

    private func directEditSingleImageDocCard(
        title: String,
        docType: String,
        existingDoc: WorkerDocumentSummary?,
        fallbackPreviewPath: String?,
        pickerItem: Binding<PhotosPickerItem?>
    ) -> some View {
        let currentStaged = stagedFiles[docType]?.first
        let remotePreviewPath: String = {
            if let p = existingDoc?.previewPath, !p.isEmpty { return p }
            if let f = fallbackPreviewPath, !f.isEmpty { return f }
            return ""
        }()
        let hasServerFile = (existingDoc?.hasFile == true) || !remotePreviewPath.isEmpty

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                if currentStaged != nil {
                    Text("Đã chọn tệp mới")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(viewModel.selectedTheme.primary)
                } else {
                    Text(hasServerFile ? "Đã có tệp trên hệ thống" : "Chưa có tệp")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(hasServerFile ? SemanticColors.successText : SemanticColors.textMuted)
                }
            }

            if let currentStaged, let localUiImage = UIImage(data: currentStaged.data) {
                Image(uiImage: localUiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 150)
                    .background(Color.white)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(viewModel.selectedTheme.primary.opacity(0.4), lineWidth: 1)
                    )
            } else if !remotePreviewPath.isEmpty {
                AuthenticatedRemoteImageView(
                    path: remotePreviewPath,
                    maxHeight: 150,
                    contentMode: .fit,
                    previewTitle: title
                )
            }

            HStack(spacing: 8) {
                PhotosPicker(selection: pickerItem, matching: .images) {
                    HStack(spacing: 4) {
                        Image(systemName: "photo")
                        Text("Chọn ảnh")
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: 0xEBF3FB))
                    .foregroundColor(Color(hex: 0x1E6BB8))
                    .cornerRadius(8)
                }
                .onChange(of: pickerItem.wrappedValue) { newItem in
                    guard let newItem else { return }
                    Task {
                        if let data = try? await newItem.loadTransferable(type: Data.self) {
                            let att = LocalAttachmentItem(
                                fileName: "\(docType.lowercased())-\(Int(Date().timeIntervalSince1970)).jpg",
                                mimeType: "image/jpeg",
                                data: data
                            )
                            stagedFiles[docType] = [att]
                        }
                        pickerItem.wrappedValue = nil
                    }
                }

                Button {
                    activeCameraDocType = docType
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "camera.fill")
                        Text("Chụp ảnh")
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: 0xF1F5F9))
                    .foregroundColor(SemanticColors.textPrimary)
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)

                if let currentStaged {
                    Text(currentStaged.fileName)
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textSecondary)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        stagedFiles[docType] = []
                        viewModel.directEditFileStatuses.removeValue(forKey: docType)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(SemanticColors.dangerText)
                    }
                    .buttonStyle(.plain)
                }
            }

            directEditFileStatusRow(docType: docType)
        }
        .padding(10)
        .background(Color(hex: 0xF8FAFC))
        .cornerRadius(8)
    }

    @ViewBuilder
    private func directEditFileStatusRow(docType: String) -> some View {
        if let st = viewModel.directEditFileStatuses[docType], st.state != .idle {
            HStack(spacing: 8) {
                switch st.state {
                case .uploading:
                    ProgressView().scaleEffect(0.75)
                    Text(st.message.isEmpty ? "Đang tải tệp..." : st.message)
                        .font(.caption2)
                        .foregroundColor(SemanticColors.infoText)
                case .saved:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(SemanticColors.successText)
                        .font(.caption)
                    Text(st.message.isEmpty ? "Đã tải tệp thành công." : st.message)
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.successText)
                case .error:
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(SemanticColors.dangerText)
                        .font(.caption)
                    Text(st.message.isEmpty ? "Lỗi tải tệp." : st.message)
                        .font(.caption2)
                        .foregroundColor(SemanticColors.dangerText)
                    Spacer()
                    if let files = stagedFiles[docType], !files.isEmpty {
                        Button("Thử lại") {
                            Task {
                                await viewModel.retryDirectEditDocument(docType: docType, attachments: files)
                            }
                        }
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(SemanticColors.dangerBg)
                        .foregroundColor(SemanticColors.dangerText)
                        .cornerRadius(6)
                    }
                case .idle, .pending:
                    EmptyView()
                }
            }
        }
    }
}

// MARK: - Smart Off-Date Picker & Overlap Prevention Helper Banner (PR #139 / PR #140)

private struct WorkerOffDatePickerField: View {
    let label: String
    @Binding var effectiveDateUi: String
    let guidance: WorkerSmartOffDateGuidance
    let error: String?

    private var clampedSelectionBinding: Binding<Date> {
        Binding(
            get: {
                let parsed = DirectEntryContract.parseValidVietnamIsoDate(effectiveDateUi) ?? guidance.defaultEffectiveDate
                var clamped = min(parsed, guidance.maxDate)
                if let minDate = guidance.minDate, minDate <= guidance.maxDate {
                    clamped = max(clamped, minDate)
                }
                return clamped
            },
            set: { newDate in
                effectiveDateUi = HrpDateFormatting.dateToDisplay(newDate)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(error != nil ? SemanticColors.dangerText : SemanticColors.textSecondary)

            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(SemanticColors.textMuted)
                Text(effectiveDateUi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? guidance.defaultEffectiveDateUi : effectiveDateUi)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundColor(SemanticColors.textPrimary)
                Spacer()
                if let minDate = guidance.minDate, minDate <= guidance.maxDate {
                    DatePicker(
                        "",
                        selection: clampedSelectionBinding,
                        in: minDate...guidance.maxDate,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "vi_VN"))
                    .environment(\.timeZone, HrpDateFormatting.vietnamTimeZone)
                } else {
                    DatePicker(
                        "",
                        selection: clampedSelectionBinding,
                        in: ...guidance.maxDate,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "vi_VN"))
                    .environment(\.timeZone, HrpDateFormatting.vietnamTimeZone)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(hex: 0xF8FAFC))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(error != nil ? SemanticColors.dangerText : SemanticColors.borderSubtle, lineWidth: 1)
            )

            if let bannerText = guidance.helperBannerText, !bannerText.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.caption)
                        .foregroundColor(SemanticColors.infoText)
                        .padding(.top, 1)
                    Text(bannerText)
                        .font(.caption)
                        .foregroundColor(SemanticColors.infoText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.infoBg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityIdentifier("worker_smart_off_date_helper_banner")
            }

            if let error, !error.isEmpty {
                Text(error)
                    .font(.caption2)
                    .foregroundColor(SemanticColors.dangerText)
            }
        }
    }
}

// MARK: - Worker Propose Change Sheet ("Đề xuất chỉnh sửa hồ sơ NLĐ" / "Báo nghỉ")

struct WorkerProposeChangeSheet: View {
    @MainActor static var pendingPreselectOffboardEntryId: String? = nil

    @ObservedObject var viewModel: MiniBiViewModel
    let detail: WorkerEntryDetail
    @Environment(\.dismiss) private var dismiss

    @State private var form: DirectEditFormInput = DirectEditFormInput()
    @State private var reason: String = ""
    @State private var localError: String? = nil
    @State private var isSubmitting: Bool = false
    @State private var hasInitialized: Bool = false

    var body: some View {
        let theme = viewModel.selectedTheme
        let isPhoneMasked = HrpMaskedPhone.isMasked(detail.phone, phoneMaskedFlag: detail.phoneMasked)
        let offGuidance = viewModel.resolveSmartOffDateGuidance(for: detail, fallbackWorker: viewModel.proposeChangeWorkerTarget)
        let isProposingOff = form.employmentStatusCode.uppercased() == "OFF"

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let localError, !localError.isEmpty {
                        Text(localError)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    // Work Status / Báo nghỉ section
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Trạng thái làm việc")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        HStack(spacing: 8) {
                            let isOn = form.employmentStatusCode.uppercased() != "OFF"
                            Button {
                                form.employmentStatusCode = "ON"
                            } label: {
                                Text("Đang làm")
                                    .font(.caption.weight(isOn ? .bold : .medium))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(isOn ? theme.primaryLight : Color.white)
                                    .foregroundColor(isOn ? theme.primary : SemanticColors.textSecondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            Button {
                                let wasOff = form.employmentStatusCode.uppercased() == "OFF"
                                form.employmentStatusCode = "OFF"
                                if !wasOff || form.employmentEffectiveDate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    form.employmentEffectiveDate = offGuidance.defaultEffectiveDateUi
                                }
                            } label: {
                                Text(detail.isTemporaryLoan ? "Kết thúc tăng cường" : "Đã nghỉ")
                                    .font(.caption.weight(isProposingOff ? .bold : .medium))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(isProposingOff ? SemanticColors.dangerBg : Color.white)
                                    .foregroundColor(isProposingOff ? SemanticColors.dangerText : SemanticColors.textSecondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }

                        if isProposingOff {
                            WorkerOffDatePickerField(
                                label: detail.isTemporaryLoan
                                    ? "Ngày kết thúc tăng cường *"
                                    : "Ngày hiệu lực nghỉ việc *",
                                effectiveDateUi: $form.employmentEffectiveDate,
                                guidance: offGuidance,
                                error: nil
                            )

                            proposeField(
                                detail.isTemporaryLoan ? "Lý do kết thúc tăng cường *" : "Lý do nghỉ việc *",
                                text: $form.leaveReason,
                                placeholder: detail.isTemporaryLoan
                                    ? "Nhập lý do kết thúc tăng cường..."
                                    : "Nhập lý do nghỉ việc..."
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(isProposingOff ? "Ghi chú đề xuất (hoặc dùng lý do nghỉ ở trên)" : "Lý do đề xuất chỉnh sửa *")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(isProposingOff ? SemanticColors.textSecondary : SemanticColors.dangerText)
                        TextField("Nhập lý do đề xuất chỉnh sửa...", text: $reason, axis: .vertical)
                            .lineLimit(2...4)
                            .submitLabel(.done)
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textPrimary)
                            .padding(10)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(
                                        (!isProposingOff && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                            ? SemanticColors.dangerBorder
                                            : SemanticColors.cardHairline,
                                        lineWidth: 1
                                    )
                            )
                    }

                    proposeField("Họ và tên *", text: $form.hoTen)
                    proposeField("Ngày sinh (DD/MM/YYYY)", text: $form.ngaySinh, placeholder: "VD: 15/08/1995")

                    VStack(alignment: .leading, spacing: 4) {
                        proposeField(
                            "Số điện thoại",
                            text: $form.sdt,
                            placeholder: isPhoneMasked
                                ? HrpMaskedPhone.placeholder(maskedPhone: detail.phone)
                                : "09...",
                            keyboard: .phonePad
                        )
                        if isPhoneMasked {
                            Text(HrpMaskedPhone.keepUnchangedHint)
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textSecondary)
                        }
                    }

                    proposeField("Địa chỉ / Quê quán", text: $form.queQuan)
                    proposeField("Chủ tài khoản", text: $form.chuTaiKhoan)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Số tài khoản (chữ không dấu / số)")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField(
                            "Nhập STK (chữ không dấu / số)",
                            text: Binding(
                                get: { form.soTaiKhoan },
                                set: { form.soTaiKhoan = DirectEntryContract.sanitizePaymentAccountInput($0) }
                            )
                        )
                        .keyboardType(.asciiCapable)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.characters)
                        .submitLabel(.done)
                        .font(.subheadline.monospaced())
                        .foregroundColor(SemanticColors.textPrimary)
                        .padding(10)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(SemanticColors.cardHairline, lineWidth: 1)
                        )
                    }
                }
                .padding(14)
                .padding(.bottom, 24)
            }
            .background(SemanticColors.canvasCalm)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Đề xuất chỉnh sửa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        KeyboardDismissal.dismiss()
                        localError = nil
                        var submissionForm = form
                        let trimmedLeaveReason = submissionForm.leaveReason.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedProposalReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleanReason: String
                        if submissionForm.employmentStatusCode.uppercased() == "OFF" {
                            let resolvedLeave = trimmedLeaveReason.isEmpty ? trimmedProposalReason : trimmedLeaveReason
                            guard !resolvedLeave.isEmpty else {
                                localError = detail.isTemporaryLoan
                                    ? "Vui lòng nhập lý do kết thúc tăng cường."
                                    : "Vui lòng nhập lý do nghỉ việc."
                                return
                            }
                            submissionForm.leaveReason = resolvedLeave
                            if submissionForm.employmentEffectiveDate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                submissionForm.employmentEffectiveDate = offGuidance.defaultEffectiveDateUi
                            }
                            cleanReason = trimmedProposalReason.isEmpty ? resolvedLeave : trimmedProposalReason
                        } else {
                            guard !trimmedProposalReason.isEmpty else {
                                localError = "Vui lòng nhập lý do đề xuất chỉnh sửa."
                                return
                            }
                            cleanReason = trimmedProposalReason
                        }
                        let cleanPhone = submissionForm.sdt.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !isPhoneMasked && cleanPhone.contains("*") {
                            localError = BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                                ?? "Số điện thoại người lao động chưa hợp lệ."
                            return
                        }
                        isSubmitting = true
                        Task {
                            let ok = await viewModel.submitWorkerChangeRequest(
                                entryId: detail.entryId,
                                expectedVersion: detail.entryVersion,
                                baseline: detail,
                                input: submissionForm,
                                reason: cleanReason
                            )
                            isSubmitting = false
                            if ok {
                                dismiss()
                            }
                        }
                    } label: {
                        if isSubmitting {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Text("Gửi đề xuất")
                                .fontWeight(.bold)
                        }
                    }
                    .disabled(isSubmitting)
                }
            }
            .onAppear {
                guard !hasInitialized else { return }
                hasInitialized = true
                var initialForm = DirectEntryService.buildDirectEditFormInput(from: detail)
                if let pendingId = Self.pendingPreselectOffboardEntryId,
                   !pendingId.isEmpty,
                   (pendingId == detail.entryId || pendingId == detail.employeeCode) {
                    Self.pendingPreselectOffboardEntryId = nil
                    let wasAlreadyOff = detail.employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "OFF"
                    initialForm.employmentStatusCode = "OFF"
                    if !wasAlreadyOff || initialForm.employmentEffectiveDate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        initialForm.employmentEffectiveDate = offGuidance.defaultEffectiveDateUi
                    }
                }
                form = initialForm
            }
        }
    }

    private func proposeField(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(SemanticColors.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .submitLabel(.done)
                .font(.subheadline)
                .foregroundColor(SemanticColors.textPrimary)
                .padding(10)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SemanticColors.cardHairline, lineWidth: 1)
                )
        }
    }
}

// MARK: - Salary Advance Standalone Workspace ("Ứng lương" for QLDA)

private enum SalaryAdvanceSubTab: String, Identifiable, Hashable, CaseIterable {
    case create
    case list
    var id: String { rawValue }
}

struct SalaryAdvanceWorkspaceView: View {
    @ObservedObject var viewModel: MiniBiViewModel

    private enum FocusedField: Hashable {
        case workerSearch
        case amount
        case initialContent
        case listSearch
        case actionNote
        case evidenceCaption
        case evidenceReviewNote
        case messageDraft
    }

    @FocusState private var focusedField: FocusedField?
    @State private var listFilterExpanded: Bool = false
    @State private var showWithdrawConfirmAlert: Bool = false
    @State private var showConfirmDisbursedSheet: Bool = false
    @State private var showApproveDisburseSheet: Bool = false
    @State private var confirmDisbursedNote: String = ""
    @State private var confirmDisbursedChecked: Bool = false
    @State private var disburseReceiptItems: [(id: UUID, data: Data, fileName: String)] = []
    @State private var disburseReceiptPhotoItems: [PhotosPickerItem] = []
    @State private var showDisburseReceiptCamera: Bool = false
    @State private var disburseSheetError: String? = nil
    @State private var showRejectConfirmSheet: Bool = false
    @State private var rejectReasonNote: String = ""
    @State private var evidenceReviewNoteDraft: String = ""
    @State private var evidencePhotoItems: [PhotosPickerItem] = []
    @State private var topBillPhotoItems: [PhotosPickerItem] = []
    @State private var showEvidenceCamera: Bool = false

    // Quick STK / BANK_QR Update Panel (Create SA Screen — PR #154 & #399)
    @State private var quickBankOpen: Bool = false
    @State private var quickBankId: String = ""
    @State private var quickBankCustomName: String = ""
    @State private var quickBankAccountNumber: String = ""
    @State private var quickBankAccountHolder: String = ""
    @State private var quickQrPhotoItem: PhotosPickerItem? = nil
    @State private var quickPortraitPhotoItem: PhotosPickerItem? = nil
    @State private var showQuickPortraitCamera: Bool = false
    @State private var detailPortraitPhotoItem: PhotosPickerItem? = nil
    @State private var showDetailPortraitCamera: Bool = false

    private static func detectImageMimeAndExtension(from data: Data) -> (mime: String, ext: String) {
        if data.count >= 8 && data.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            return ("image/png", "png")
        }
        return ("image/jpeg", "jpg")
    }

    var body: some View {
        let theme = viewModel.selectedTheme
        let canCreateAsPm = SalaryAdvanceContract.canShowPmSalaryAdvanceEntry(viewModel.salaryAdvanceContext)
        let activeTab = canCreateAsPm
            ? viewModel.salaryAdvanceWorkspaceTab
            : (viewModel.salaryAdvanceWorkspaceTab == "DETAIL" ? "DETAIL" : "LIST")
        let isListMode = activeTab == "LIST" || activeTab == "DETAIL"
        let requestCount = viewModel.salaryAdvanceRequests.count
        let badgeCount = viewModel.salaryAdvancePmBadgeCount

        let tabSelection = Binding<SalaryAdvanceSubTab>(
            get: { isListMode ? .list : .create },
            set: { next in
                KeyboardDismissal.dismiss()
                viewModel.selectSalaryAdvanceWorkspaceTab(next == .create ? "CREATE" : "LIST")
            }
        )

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    HapticsManager.selection()
                    KeyboardDismissal.dismiss()
                    viewModel.closeSalaryAdvanceSheet()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: viewModel.currentDestination == .workers ? "chevron.left" : "xmark")
                            .font(.system(size: 13, weight: .bold))
                        Text(viewModel.currentDestination == .workers ? "Quay lại" : "Đóng")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(theme.primary)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("salary_advance_close_button")

                Spacer()

                Text("Ứng lương người lao động")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                Color.clear.frame(width: 56, height: 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.white)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(SemanticColors.cardHairline)
                    .frame(height: 0.75)
            }

            if canCreateAsPm {
                // Visual Calm Underline Sub-Tab Bar
                HrpUnderlineTabs(
                    items: SalaryAdvanceSubTab.allCases,
                    selection: tabSelection,
                    title: { tab in
                        switch tab {
                        case .create:
                            return "Tạo yêu cầu"
                        case .list:
                            return requestCount > 0 ? "Yêu cầu (\(requestCount))" : "Yêu cầu dự án"
                        }
                    },
                    badgeCount: { tab in
                        tab == .list && badgeCount > 0 ? badgeCount : nil
                    },
                    accentColor: Color(hex: 0xEA580C),
                    scrollable: false,
                    accessibilityIdPrefix: "salary_advance_subtab"
                )
            }

            switch activeTab {
            case "LIST":
                requestListTab(theme: theme)
            case "DETAIL":
                requestDetailTab(theme: theme)
            default:
                createRequestTab(theme: theme)
            }
        }
        .background(SemanticColors.canvasCalm)
        .sheet(isPresented: $viewModel.salaryAdvanceHistoryOpen) {
            SalaryAdvanceWorkerHistorySheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showEvidenceCamera) {
            CameraPhotoCaptureSheet { capturedData in
                Task {
                    await viewModel.uploadSalaryAdvanceEvidenceData(
                        capturedData,
                        fileName: "chup-chung-tu-\(Int(Date().timeIntervalSince1970)).jpg"
                    )
                }
            }
        }
        .sheet(isPresented: $showQuickPortraitCamera) {
            CameraPhotoCaptureSheet { capturedData in
                let fmt = Self.detectImageMimeAndExtension(from: capturedData)
                Task {
                    _ = await viewModel.uploadSalaryAdvanceQuickWorkerPortrait(
                        data: capturedData,
                        fileName: "chan-dung-nld-\(Int(Date().timeIntervalSince1970)).\(fmt.ext)",
                        mimeType: fmt.mime
                    )
                }
            }
        }
        .sheet(isPresented: $showDetailPortraitCamera) {
            CameraPhotoCaptureSheet { capturedData in
                let fmt = Self.detectImageMimeAndExtension(from: capturedData)
                Task {
                    _ = await viewModel.uploadSalaryAdvanceDetailWorkerPortrait(
                        data: capturedData,
                        fileName: "chan-dung-nld-\(Int(Date().timeIntervalSince1970)).\(fmt.ext)",
                        mimeType: fmt.mime
                    )
                }
            }
        }
        .sheet(isPresented: $showConfirmDisbursedSheet) {
            transitionDisbursementSheetView(action: "CONFIRM_DISBURSED", theme: theme)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: $showApproveDisburseSheet) {
            transitionDisbursementSheetView(action: "APPROVE", theme: theme)
                .hrpSheetPresentation(detents: [.large])
        }
        .sheet(isPresented: $showDisburseReceiptCamera) {
            CameraPhotoCaptureSheet { capturedData in
                let maxSlots: Int = {
                    guard let detail = viewModel.salaryAdvanceActiveDetail else {
                        return SalaryAdvanceContract.evidenceMaxPhotosPerBatch
                    }
                    return showApproveDisburseSheet
                        ? SalaryAdvanceContract.evidenceMaxPhotosPerBatch
                        : max(0, SalaryAdvanceContract.evidenceMaxPhotosPerBatch - SalaryAdvanceContract.countCurrentCycleEvidencePhotos(detail: detail))
                }()
                guard disburseReceiptItems.count < maxSlots else { return }
                let fmt = Self.detectImageMimeAndExtension(from: capturedData)
                disburseReceiptItems.append((
                    id: UUID(),
                    data: capturedData,
                    fileName: "chung-tu-chi-\(Int(Date().timeIntervalSince1970)).\(fmt.ext)"
                ))
            }
        }
        .sheet(isPresented: $showRejectConfirmSheet) {
            rejectOrCancelRequestSheetView(theme: theme)
                .hrpSheetPresentation(detents: [.medium])
        }
        .alert("Xác nhận rút yêu cầu ứng lương?", isPresented: $showWithdrawConfirmAlert) {
            Button("Hủy", role: .cancel) {}
            Button("Xác nhận rút", role: .destructive) {
                Task {
                    await viewModel.submitSalaryAdvanceTransitionAction("WITHDRAW")
                }
            }
        } message: {
            Text("Sau khi rút, yêu cầu sẽ đóng vĩnh viễn và không thể khôi phục.")
        }
    }

    // MARK: - Tab 1: `+ Tạo yêu cầu`

    @ViewBuilder
    private func createRequestTab(theme: MiniBiThemePalette) -> some View {
        let projects = viewModel.salaryAdvanceContext?.activeManagedProjects ?? []
        let selectedProject = projects.first(where: { $0.projectId == viewModel.salaryAdvanceSelectedProjectId }) ?? projects.first
        let selectedWorker = viewModel.selectedSalaryAdvanceWorker
        let trimmedQuery = viewModel.salaryAdvanceWorkerSearch.trimmingCharacters(in: .whitespacesAndNewlines)

        let canSubmit: Bool = {
            guard let worker = selectedWorker,
                  selectedProject?.hasActiveAccountant != false,
                  SalaryAdvanceContract.describeWorkerEligibility(worker).isEligible,
                  !viewModel.salaryAdvanceCreateSubmitting,
                  SalaryAdvanceContract.normalizePositiveVndInput(viewModel.salaryAdvanceAmountRaw) != nil,
                  viewModel.salaryAdvanceInitialContent.trimmingCharacters(in: .whitespacesAndNewlines).count <= 2000 else {
                return false
            }
            if viewModel.salaryAdvancePaymentMethod == SalaryAdvanceContract.paymentMethodBankTransfer &&
                !SalaryAdvanceContract.describeWorkerBankTransferEligibility(worker).canUseBankTransfer {
                return false
            }
            return true
        }()

        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let err = viewModel.salaryAdvanceCreateError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .cornerRadius(10)
                    }

                    // Card 1: Dự án quản lý & Tìm người lao động
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Dự án quản lý *")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)

                        Menu {
                            ForEach(projects) { project in
                                Button {
                                    KeyboardDismissal.dismiss()
                                    Task { await viewModel.selectSalaryAdvanceProject(project.projectId) }
                                } label: {
                                    HStack {
                                        Text(project.displayName)
                                        if project.projectId == selectedProject?.projectId {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack {
                                Text(selectedProject?.displayName ?? "Chọn dự án quản lý...")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(11)
                            .background(Color(hex: 0xF8FAFC))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }

                        if let proj = selectedProject {
                            if !proj.hasActiveAccountant {
                                Text("Dự án hiện chưa có Kế toán dự án đang hoạt động (không thể gửi đề nghị ứng lương).")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.dangerText)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(SemanticColors.dangerBg)
                                    .cornerRadius(8)
                            } else {
                                let accNames = proj.accountantDisplayNames.joined(separator: ", ")
                                Text("Kế toán phụ trách dự án: \(accNames.isEmpty ? "Đã phân công" : accNames)")
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                        }

                        Divider()

                        // Tìm người lao động ứng lương (Search-first lookup + Collapsible when selected)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Tìm người lao động ứng lương *")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                                if selectedWorker != nil {
                                    Button {
                                        KeyboardDismissal.dismiss()
                                        viewModel.expandSalaryAdvanceWorkerPicker(!viewModel.salaryAdvanceWorkerPickerExpanded)
                                    } label: {
                                        Text(viewModel.salaryAdvanceWorkerPickerExpanded ? "Thu gọn" : "Đổi NLĐ")
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(theme.primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            if let worker = selectedWorker, !viewModel.salaryAdvanceWorkerPickerExpanded {
                                let selectedElig = SalaryAdvanceContract.describeWorkerEligibility(worker)
                                let codeSubtitle = [worker.workerCode, worker.employeeCode]
                                    .compactMap { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · ")
                                HStack(spacing: 8) {
                                    Image(systemName: selectedElig.isWarningTone ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                                        .foregroundColor(selectedElig.isWarningTone ? SemanticColors.warningText : SemanticColors.successText)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Đã chọn: \(worker.displayName)")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        Text("Mã: \(codeSubtitle.isEmpty ? "—" : codeSubtitle) · Tuyển: \(SalaryAdvanceContract.formatWorkerRecruiterLabel(worker))")
                                            .font(.caption2)
                                            .foregroundColor(SemanticColors.textSecondary)
                                        if selectedElig.isWarningTone {
                                            Text(selectedElig.statusLabel)
                                                .font(.caption2.weight(.bold))
                                                .foregroundColor(SemanticColors.warningText)
                                        }
                                        if let borrowedBadge = SalaryAdvanceContract.formatBorrowedIdBadge(worker) {
                                            Text(borrowedBadge)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(SemanticColors.warningText)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(SemanticColors.warningBg)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Spacer()
                                    Button("Đổi") {
                                        viewModel.expandSalaryAdvanceWorkerPicker(true)
                                    }
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.white)
                                    .foregroundColor(theme.primary)
                                    .cornerRadius(6)
                                }
                                .padding(10)
                                .background(selectedElig.isWarningTone ? SemanticColors.warningBg : SemanticColors.successBg)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(selectedElig.isWarningTone ? SemanticColors.warningBorder : SemanticColors.successBorder, lineWidth: 1)
                                )
                            } else {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                        .foregroundColor(SemanticColors.textMuted)
                                    TextField(
                                        "Nhập họ tên hoặc mã NLĐ để tìm kiếm...",
                                        text: Binding(
                                            get: { viewModel.salaryAdvanceWorkerSearch },
                                            set: { viewModel.updateSalaryAdvanceWorkerSearch($0) }
                                        )
                                    )
                                    .focused($focusedField, equals: .workerSearch)
                                    .submitLabel(.search)
                                    .font(.subheadline)
                                    .foregroundColor(SemanticColors.textPrimary)

                                    if !viewModel.salaryAdvanceWorkerSearch.isEmpty {
                                        Button {
                                            viewModel.updateSalaryAdvanceWorkerSearch("")
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(SemanticColors.textMuted)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(10)
                                .background(SemanticColors.chipIdleBg)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .id(FocusedField.workerSearch)

                                if let workerErr = viewModel.salaryAdvanceWorkersError, !workerErr.isEmpty {
                                    Text(workerErr)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(SemanticColors.dangerText)
                                }

                                if (selectedProject?.projectId ?? "").isEmpty {
                                    Text("Chọn dự án để xem danh sách NLĐ.")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textSecondary)
                                } else if viewModel.salaryAdvanceWorkersLoading {
                                    HStack(spacing: 8) {
                                        ProgressView().scaleEffect(0.85)
                                        Text(
                                            trimmedQuery.isEmpty
                                                ? "Đang tải danh sách người lao động..."
                                                : "Đang tìm người lao động theo từ khóa \"\(trimmedQuery)\"..."
                                        )
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.textSecondary)
                                    }
                                    .padding(.vertical, 8)
                                } else {
                                    let matchingWorkers = viewModel.salaryAdvanceWorkers.filter { w in
                                        SalaryAdvanceContract.matchesWorkerSearchQuery(
                                            worker: w,
                                            query: trimmedQuery,
                                            eligibilityFilter: viewModel.salaryAdvanceWorkerEligibilityFilter
                                        )
                                    }
                                    let allForQuery = viewModel.salaryAdvanceWorkers.filter { w in
                                        SalaryAdvanceContract.matchesWorkerSearchQuery(
                                            worker: w,
                                            query: trimmedQuery,
                                            eligibilityFilter: "ALL"
                                        )
                                    }
                                    let eligibleCount = allForQuery.filter { SalaryAdvanceContract.describeWorkerEligibility($0).isEligible }.count
                                    let ineligibleCount = allForQuery.count - eligibleCount

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 6) {
                                            ForEach(SalaryAdvanceContract.workerPickerEligibilityFilterOptions, id: \.0) { code, baseLabel in
                                                let chipLabel: String = {
                                                    switch code {
                                                    case "ALL": return "\(baseLabel) (\(allForQuery.count))"
                                                    case "ELIGIBLE": return "\(baseLabel) (\(eligibleCount))"
                                                    case "INELIGIBLE": return "\(baseLabel) (\(ineligibleCount))"
                                                    default: return baseLabel
                                                    }
                                                }()
                                                let isSelected = viewModel.salaryAdvanceWorkerEligibilityFilter == code
                                                Button {
                                                    viewModel.updateSalaryAdvanceWorkerEligibilityFilter(code)
                                                } label: {
                                                    Text(chipLabel)
                                                        .font(.caption2.weight(isSelected ? .bold : .medium))
                                                        .padding(.horizontal, 10)
                                                        .padding(.vertical, 5)
                                                        .background(isSelected ? theme.primaryLight : Color.white)
                                                        .foregroundColor(isSelected ? theme.primary : SemanticColors.textSecondary)
                                                        .cornerRadius(6)
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: 6)
                                                                .stroke(isSelected ? theme.primary : SemanticColors.borderSubtle, lineWidth: 1)
                                                        )
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }

                                    if matchingWorkers.isEmpty {
                                        Text(
                                            trimmedQuery.isEmpty
                                                ? "Chưa có NLĐ HRP đang làm việc hoặc chờ việc thuộc dự án này."
                                                : "Không tìm thấy NLĐ khớp với từ khóa \"\(trimmedQuery)\"."
                                        )
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.textSecondary)
                                            .padding(.vertical, 6)
                                    } else {
                                        VStack(spacing: 6) {
                                            ForEach(matchingWorkers) { item in
                                                let isSelected = viewModel.salaryAdvanceSelectedWorkerId == item.workerEntryId
                                                let eligibilityDesc = SalaryAdvanceContract.describeWorkerEligibility(item)
                                                let recLabel = SalaryAdvanceContract.formatWorkerRecruiterLabel(item)
                                                let workDateLabel = SalaryAdvanceContract.formatWorkDateVi(item.firstWorkDate)
                                                let codeJoin = [item.workerCode, item.employeeCode]
                                                    .compactMap { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
                                                    .filter { !$0.isEmpty }
                                                    .joined(separator: " · ")
                                                let badgeLabel = eligibilityDesc.isEligible
                                                    ? (eligibilityDesc.isWarningTone ? eligibilityDesc.statusLabel : "Đủ điều kiện")
                                                    : "Chưa đủ ĐK"
                                                let badgeBg = (eligibilityDesc.isEligible && !eligibilityDesc.isWarningTone)
                                                    ? SemanticColors.successBg
                                                    : SemanticColors.warningBg
                                                let badgeFg = (eligibilityDesc.isEligible && !eligibilityDesc.isWarningTone)
                                                    ? SemanticColors.successText
                                                    : SemanticColors.warningText
                                                Button {
                                                    KeyboardDismissal.dismiss()
                                                    viewModel.selectSalaryAdvanceWorker(item.workerEntryId)
                                                } label: {
                                                    VStack(alignment: .leading, spacing: 4) {
                                                        HStack {
                                                            Text(codeJoin.isEmpty ? item.displayName : "\(item.displayName) · \(codeJoin)")
                                                                .font(.caption.weight(.bold))
                                                                .foregroundColor(SemanticColors.textPrimary)
                                                                .lineLimit(1)
                                                            Spacer()
                                                            Text(badgeLabel)
                                                                .font(.caption2.weight(.bold))
                                                                .padding(.horizontal, 7)
                                                                .padding(.vertical, 2)
                                                                .background(badgeBg)
                                                                .foregroundColor(badgeFg)
                                                                .clipShape(Capsule())
                                                        }
                                                        let bankDesc = SalaryAdvanceContract.describeWorkerBankTransferEligibility(item)
                                                        let bankStatusLabel = bankDesc.pickerStatusLabel
                                                        if let borrowedBadge = SalaryAdvanceContract.formatBorrowedIdBadge(item) {
                                                            HStack(spacing: 4) {
                                                                Image(systemName: "person.text.rectangle.fill")
                                                                    .font(.system(size: 9))
                                                                Text(borrowedBadge)
                                                                    .font(.caption2.weight(.semibold))
                                                                    .fixedSize(horizontal: false, vertical: true)
                                                            }
                                                            .padding(.horizontal, 7)
                                                            .padding(.vertical, 2)
                                                            .background(SemanticColors.warningBg)
                                                            .foregroundColor(SemanticColors.warningText)
                                                            .clipShape(Capsule())
                                                        }
                                                        Text("Ngày đầu: \(workDateLabel) · Tuyển: \(recLabel)")
                                                            .font(.caption2)
                                                            .foregroundColor(SemanticColors.textSecondary)
                                                            .lineLimit(1)
                                                        Text("\(eligibilityDesc.portraitStatusLabel) · \(bankStatusLabel)")
                                                            .font(.caption2)
                                                            .foregroundColor(SemanticColors.textSecondary)
                                                            .lineLimit(2)
                                                        if !eligibilityDesc.isEligible, let blockingMsg = eligibilityDesc.blockingMessage {
                                                            Text(blockingMsg)
                                                                .font(.caption2.weight(.semibold))
                                                                .foregroundColor(SemanticColors.dangerText)
                                                        }
                                                    }
                                                    .padding(10)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .background(isSelected ? theme.primaryLight : Color.white)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 8)
                                                            .stroke(isSelected ? theme.primary : SemanticColors.borderSubtle, lineWidth: isSelected ? 1.5 : 1)
                                                    )
                                                    .cornerRadius(8)
                                                }
                                                .buttonStyle(.plain)
                                            }

                                            if viewModel.salaryAdvanceWorkersHasMore {
                                                Button {
                                                    Task { await viewModel.loadMoreSalaryAdvanceWorkers() }
                                                } label: {
                                                    HStack {
                                                        if viewModel.salaryAdvanceWorkersLoadingMore {
                                                            ProgressView().scaleEffect(0.8)
                                                        }
                                                        Text(trimmedQuery.isEmpty ? "Tải thêm người lao động..." : "Tải thêm kết quả tìm kiếm...")
                                                            .font(.caption.weight(.bold))
                                                    }
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 8)
                                                    .background(Color.white)
                                                    .foregroundColor(theme.primary)
                                                    .cornerRadius(8)
                                                }
                                                .buttonStyle(.plain)
                                                .disabled(viewModel.salaryAdvanceWorkersLoadingMore)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Selected Worker 30d Summary & Eligibility Banner
                        if let worker = selectedWorker {
                            let eligibilityDesc = SalaryAdvanceContract.describeWorkerEligibility(worker)
                            let sumCount = worker.advance30dSummary?.totalCount ?? 0
                            let sumAmountRaw = worker.advance30dSummary?.totalAmountVnd ?? "0"

                            Divider()

                            VStack(alignment: .leading, spacing: 8) {
                                Text("Tóm tắt ứng trong 30 ngày gần nhất")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(SemanticColors.textPrimary)

                                HStack {
                                    Text("Số lần ứng (30 ngày):")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textSecondary)
                                    Spacer()
                                    Text("\(sumCount) lần")
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(SemanticColors.textPrimary)
                                }
                                HStack {
                                    Text("Tổng tiền ứng (30 ngày):")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textSecondary)
                                    Spacer()
                                    Text(SalaryAdvanceContract.formatVndAmount(sumAmountRaw))
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(theme.primary)
                                }

                                Button {
                                    KeyboardDismissal.dismiss()
                                    Task { await viewModel.openSalaryAdvanceWorkerHistory() }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "eye.fill")
                                        Text("Xem lịch sử ứng lương")
                                    }
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(SemanticColors.chipIdleBg)
                                    .foregroundColor(theme.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)

                                let bannerFg = eligibilityDesc.isEligible
                                    ? (eligibilityDesc.isWarningTone ? SemanticColors.warningText : SemanticColors.successText)
                                    : SemanticColors.dangerText
                                let bannerBg = eligibilityDesc.isEligible
                                    ? (eligibilityDesc.isWarningTone ? SemanticColors.warningBg : SemanticColors.successBg)
                                    : SemanticColors.dangerBg
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(eligibilityDesc.isEligible ? eligibilityDesc.statusLabel : "Chưa đủ điều kiện")
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(bannerFg)
                                    Text(eligibilityDesc.isEligible ? eligibilityDesc.portraitStatusLabel : (eligibilityDesc.blockingMessage ?? "NLĐ chưa đủ điều kiện ứng lương."))
                                        .font(.caption2)
                                        .foregroundColor(bannerFg)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(bannerBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                if let borrowedReminder = SalaryAdvanceContract.formatBorrowedIdReminder(worker) {
                                    HStack(alignment: .top, spacing: 6) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.warningText)
                                        Text(borrowedReminder)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(SemanticColors.warningText)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(SemanticColors.warningBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(SemanticColors.warningBorder, lineWidth: 1)
                                    )
                                }
                            }
                        }

                        // Phương thức nhận tiền, Số tiền ứng & Nội dung đề nghị
                        Text("Phương thức nhận tiền *")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)

                        HStack(spacing: 8) {
                            let isCash = viewModel.salaryAdvancePaymentMethod == SalaryAdvanceContract.paymentMethodCash
                            Button {
                                viewModel.updateSalaryAdvancePaymentMethod(SalaryAdvanceContract.paymentMethodCash)
                            } label: {
                                Text("Tiền mặt")
                                    .font(.caption.weight(isCash ? .bold : .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(isCash ? theme.primaryLight : Color(hex: 0xF8FAFC))
                                    .foregroundColor(isCash ? theme.primary : SemanticColors.textPrimary)
                                    .cornerRadius(8)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(isCash ? theme.primary : SemanticColors.borderSubtle, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)

                            let isBank = viewModel.salaryAdvancePaymentMethod == SalaryAdvanceContract.paymentMethodBankTransfer
                            Button {
                                viewModel.updateSalaryAdvancePaymentMethod(SalaryAdvanceContract.paymentMethodBankTransfer)
                            } label: {
                                Text("Chuyển khoản")
                                    .font(.caption.weight(isBank ? .bold : .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(isBank ? theme.primaryLight : Color(hex: 0xF8FAFC))
                                    .foregroundColor(isBank ? theme.primary : SemanticColors.textPrimary)
                                    .cornerRadius(8)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(isBank ? theme.primary : SemanticColors.borderSubtle, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        if viewModel.salaryAdvancePaymentMethod == SalaryAdvanceContract.paymentMethodCash,
                           let worker = selectedWorker {
                            if !worker.hasPortrait {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("NLĐ chưa có ảnh chân dung hồ sơ")
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        Spacer()
                                        Text("Cần bổ sung để đối chiếu")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(SemanticColors.warningBg)
                                            .foregroundColor(SemanticColors.warningText)
                                            .clipShape(Capsule())
                                    }
                                    Text("Ứng lương tiền mặt cần ảnh chân dung chuẩn trong hồ sơ của \(worker.displayName) để Kế toán đối chiếu.")
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let pErr = viewModel.salaryAdvanceQuickPortraitError, !pErr.isEmpty {
                                        Text(pErr)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(SemanticColors.dangerText)
                                    }
                                    HStack(spacing: 8) {
                                        Button {
                                            KeyboardDismissal.dismiss()
                                            showQuickPortraitCamera = true
                                        } label: {
                                            HStack(spacing: 5) {
                                                Image(systemName: "camera.fill")
                                                Text("Chụp ảnh")
                                            }
                                            .font(.caption.weight(.bold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(theme.primary)
                                            .foregroundColor(.white)
                                            .cornerRadius(8)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(viewModel.salaryAdvanceQuickPortraitUploading || viewModel.salaryAdvanceCreateSubmitting)

                                        PhotosPicker(selection: $quickPortraitPhotoItem, matching: .images) {
                                            HStack(spacing: 5) {
                                                if viewModel.salaryAdvanceQuickPortraitUploading {
                                                    ProgressView().scaleEffect(0.75)
                                                } else {
                                                    Image(systemName: "arrow.up.circle.fill")
                                                }
                                                Text(viewModel.salaryAdvanceQuickPortraitUploading ? "Đang tải ảnh chân dung..." : "Tải ảnh chân dung NLĐ ngay")
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.8)
                                            }
                                            .font(.caption.weight(.bold))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(Color.white)
                                            .foregroundColor(theme.primary)
                                            .cornerRadius(8)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .stroke(theme.primary, lineWidth: 1)
                                            )
                                        }
                                        .disabled(viewModel.salaryAdvanceQuickPortraitUploading || viewModel.salaryAdvanceCreateSubmitting)
                                        .accessibilityIdentifier("salary_advance_create_upload_portrait_button")
                                        .onChange(of: quickPortraitPhotoItem) { newItem in
                                            guard let newItem else { return }
                                            Task {
                                                if let data = try? await newItem.loadTransferable(type: Data.self) {
                                                    let fmt = Self.detectImageMimeAndExtension(from: data)
                                                    _ = await viewModel.uploadSalaryAdvanceQuickWorkerPortrait(
                                                        data: data,
                                                        fileName: "chan-dung-nld-\(Int(Date().timeIntervalSince1970)).\(fmt.ext)",
                                                        mimeType: fmt.mime
                                                    )
                                                } else {
                                                    viewModel.salaryAdvanceQuickPortraitError = "Không thể đọc dữ liệu ảnh đã chọn. Vui lòng thử ảnh JPEG hoặc PNG khác."
                                                }
                                                quickPortraitPhotoItem = nil
                                            }
                                        }
                                    }
                                    Text("JPEG / PNG · tối đa 10 MB")
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textMuted)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(SemanticColors.warningBg.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(SemanticColors.warningBorder, lineWidth: 1)
                                )
                            } else {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.successText)
                                    Text("Hồ sơ NLĐ đã có ảnh chân dung chuẩn — sẵn sàng đối chiếu ứng lương tiền mặt.")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(SemanticColors.successText)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(SemanticColors.successBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(SemanticColors.successBorder, lineWidth: 1)
                                )
                            }
                        }

                        if viewModel.salaryAdvancePaymentMethod == SalaryAdvanceContract.paymentMethodBankTransfer,
                           let worker = selectedWorker {
                            let bankDesc = SalaryAdvanceContract.describeWorkerBankTransferEligibility(worker)
                            if bankDesc.canUseBankTransfer {
                                let isBorrowedNonSelf = worker.isBorrowedId && !bankDesc.isSelfOwned
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(
                                        isBorrowedNonSelf
                                            ? bankDesc.statusLabel
                                            : (worker.bankAccount?.isQrOnly == true
                                                ? "Đủ điều kiện chuyển khoản bằng mã QR (BANK_QR)"
                                                : "Tài khoản thụ hưởng của NLĐ")
                                    )
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(isBorrowedNonSelf ? SemanticColors.warningText : SemanticColors.successText)
                                    Text(
                                        worker.bankAccount?.isQrOnly == true && (bankDesc.accountNumberDisplay ?? "").isEmpty
                                            ? "Hồ sơ đã có ảnh mã QR nhận tiền (BANK_QR)."
                                            : "\(bankDesc.institutionName ?? "—") · STK: \(bankDesc.accountNumberDisplay ?? "—") · Chủ TK: \(bankDesc.accountHolderName ?? "—")"
                                    )
                                        .font(.caption)
                                        .foregroundColor(SemanticColors.textPrimary)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(isBorrowedNonSelf ? SemanticColors.warningBg : SemanticColors.successBg)
                                .cornerRadius(8)
                            } else if let bankReason = bankDesc.blockingMessage {
                                Text(bankReason)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SemanticColors.dangerText)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(SemanticColors.dangerBg)
                                    .cornerRadius(8)
                            }

                            quickBankUpdatePanel(worker: worker, theme: theme)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Số tiền ứng (VND) *")
                                .font(.caption.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                            TextField(
                                "Nhập số tiền nguyên dương (VD: 1500000)",
                                text: Binding(
                                    get: { viewModel.salaryAdvanceAmountRaw },
                                    set: { viewModel.updateSalaryAdvanceAmount($0) }
                                )
                            )
                            .focused($focusedField, equals: .amount)
                            .keyboardType(.numberPad)
                            .submitLabel(.done)
                            .font(.subheadline)
                            .padding(10)
                            .background(Color(hex: 0xF8FAFC))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                            if let parsed = SalaryAdvanceContract.normalizePositiveVndInput(viewModel.salaryAdvanceAmountRaw) {
                                Text("Định dạng: \(SalaryAdvanceContract.formatVndAmount(parsed))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(theme.primary)
                            }
                        }
                        .id(FocusedField.amount)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Nội dung đề nghị (tùy chọn)")
                                .font(.caption.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                            TextField(
                                "Nhập lý do / nội dung đề nghị ứng lương (không bắt buộc)...",
                                text: Binding(
                                    get: { viewModel.salaryAdvanceInitialContent },
                                    set: { viewModel.updateSalaryAdvanceInitialContent($0) }
                                ),
                                axis: .vertical
                            )
                            .focused($focusedField, equals: .initialContent)
                            .lineLimit(2...4)
                            .submitLabel(.done)
                            .font(.subheadline)
                            .padding(10)
                            .background(SemanticColors.chipIdleBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .id(FocusedField.initialContent)
                    }
                    .padding(14)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .stroke(SemanticColors.cardHairline, lineWidth: 0.75)
                    )
                }
                .padding(14)
                .padding(.bottom, focusedField != nil ? 140 : 100)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(SemanticColors.cardHairline)
                        .frame(height: 0.5)
                    Button {
                        KeyboardDismissal.dismiss()
                        Task { await viewModel.submitSalaryAdvanceRequest() }
                    } label: {
                        HStack(spacing: 6) {
                            if viewModel.salaryAdvanceCreateSubmitting {
                                ProgressView().tint(.white).scaleEffect(0.85)
                            }
                            Text(viewModel.salaryAdvanceCreateSubmitting ? "Đang gửi yêu cầu..." : "Gửi yêu cầu ứng lương")
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(canSubmit ? Color(hex: 0xEA580C) : Color.gray.opacity(0.45))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSubmit)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.white)
                }
            }
            .refreshable {
                await viewModel.performRefreshable {
                    await viewModel.refreshSalaryAdvanceCreateTab()
                }
            }
            .onChange(of: focusedField) { target in
                guard let target else { return }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    withAnimation(.easeInOut(duration: 0.22)) {
                        scrollProxy.scrollTo(target, anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: `Yêu cầu (N)` (Collapsible Filter + Clean 3-Row Cards)

    @ViewBuilder
    private func requestListTab(theme: MiniBiThemePalette) -> some View {
        let projects = viewModel.salaryAdvanceContext?.filterableProjects ?? []
        let availableQueues = SalaryAdvanceContract.availableQueues(for: viewModel.salaryAdvanceContext)
        let requestCreators = viewModel.salaryAdvanceContext?.requestCreators ?? []
        let activeFilterCount = (viewModel.salaryAdvanceListProjectFilter != "ALL" ? 1 : 0)
            + (viewModel.salaryAdvanceListStateFilter != "ALL" ? 1 : 0)
            + (viewModel.salaryAdvanceListEvidenceFilter != "ALL" ? 1 : 0)
            + (viewModel.salaryAdvanceListCreatorFilter != "ALL" ? 1 : 0)
        let roleMode = SalaryAdvanceContract.resolveSalaryAdvanceQueueRoleMode(
            queue: viewModel.salaryAdvanceListQueue,
            isDisbursingAccountant: viewModel.salaryAdvanceContext?.isDisbursingAccountant == true,
            isProjectAccountant: viewModel.salaryAdvanceContext?.isProjectAccountant == true
        )
        let filterCopy = SalaryAdvanceContract.getSalaryAdvanceCompletionFilterCopy(roleMode)
        let filteredResult = SalaryAdvanceContract.filterSalaryAdvanceRequests(
            requests: viewModel.salaryAdvanceRequests,
            completionFilter: viewModel.salaryAdvanceListCompletionFilter,
            roleMode: roleMode,
            requestStateFilter: viewModel.salaryAdvanceListStateFilter,
            evidenceStateFilter: viewModel.salaryAdvanceListEvidenceFilter,
            appliedSearch: viewModel.salaryAdvanceListSearch
        )

        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // Collapsible Search & Filter Card
                VStack(alignment: .leading, spacing: 8) {
                    // Role-scoped completion filter toolbar (BI commit 67bd81da)
                    VStack(alignment: .leading, spacing: 5) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(SalaryAdvanceCompletionFilter.allCases, id: \.rawValue) { mode in
                                    let isSelected = viewModel.salaryAdvanceListCompletionFilter == mode
                                    let chipTitle: String = {
                                        switch mode {
                                        case .pending:
                                            return "\(filterCopy.pendingLabel) (\(filteredResult.pendingCount))"
                                        case .completed:
                                            return "\(filterCopy.completedLabel) (\(filteredResult.completedCount))"
                                        case .all:
                                            return "\(filterCopy.allLabel) (\(viewModel.salaryAdvanceRequests.count))"
                                        }
                                    }()
                                    Button {
                                        viewModel.updateSalaryAdvanceListCompletionFilter(mode)
                                    } label: {
                                        Text(chipTitle)
                                            .font(.caption2.weight(isSelected ? .bold : .medium))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(isSelected ? theme.primary : Color(hex: 0xF1F5F9))
                                            .foregroundColor(isSelected ? .white : SemanticColors.textSecondary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if viewModel.salaryAdvanceListCompletionFilter == .pending {
                            Text(filterCopy.pendingHint)
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                        }
                    }

                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(SemanticColors.textMuted)
                            TextField(
                                "Tìm tên hoặc mã NLĐ...",
                                text: Binding(
                                    get: { viewModel.salaryAdvanceListSearch },
                                    set: { viewModel.updateSalaryAdvanceListSearch($0) }
                                )
                            )
                            .submitLabel(.search)
                            .font(.subheadline)
                            .foregroundColor(SemanticColors.textPrimary)

                            if !viewModel.salaryAdvanceListSearch.isEmpty {
                                Button {
                                    viewModel.updateSalaryAdvanceListSearch("")
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(SemanticColors.textMuted)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(9)
                        .background(Color(hex: 0xF8FAFC))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )

                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                listFilterExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "line.3.horizontal.decrease.circle")
                                Text(activeFilterCount > 0 ? "Lọc (\(activeFilterCount))" : "Bộ lọc")
                            }
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .background((listFilterExpanded || activeFilterCount > 0) ? theme.primaryLight : Color(hex: 0xF8FAFC))
                            .foregroundColor((listFilterExpanded || activeFilterCount > 0) ? theme.primary : SemanticColors.textPrimary)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke((listFilterExpanded || activeFilterCount > 0) ? theme.primary : SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            Task { await viewModel.refreshSalaryAdvanceRequests() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption.weight(.bold))
                                .padding(9)
                                .background(Color(hex: 0xF8FAFC))
                                .foregroundColor(theme.primary)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceRequestsLoading)
                    }

                    if availableQueues.count > 1 {
                        HStack(spacing: 6) {
                            ForEach(availableQueues, id: \.key) { queueItem in
                                let selected = viewModel.salaryAdvanceListQueue == queueItem.key
                                Button {
                                    viewModel.updateSalaryAdvanceListQueue(queueItem.key)
                                } label: {
                                    Text(queueItem.label)
                                        .font(.caption.weight(selected ? .bold : .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity)
                                        .background(selected ? theme.primaryLight : Color(hex: 0xF8FAFC))
                                        .foregroundColor(selected ? theme.primary : SemanticColors.textSecondary)
                                        .cornerRadius(8)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(selected ? theme.primary : SemanticColors.borderSubtle, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !requestCreators.isEmpty {
                        let selectedCreatorLabel: String = {
                            if viewModel.salaryAdvanceListCreatorFilter == "ALL" {
                                return "Tất cả người tạo"
                            }
                            return requestCreators.first(where: { $0.userId == viewModel.salaryAdvanceListCreatorFilter })?.displayName
                                ?? "Đã chọn người tạo"
                        }()
                        let isCreatorFiltered = viewModel.salaryAdvanceListCreatorFilter != "ALL"
                        Menu {
                            Button("Tất cả người tạo") {
                                viewModel.updateSalaryAdvanceListCreatorFilter("ALL")
                            }
                            ForEach(requestCreators) { creator in
                                Button {
                                    viewModel.updateSalaryAdvanceListCreatorFilter(creator.userId)
                                } label: {
                                    HStack {
                                        Text(creator.displayName)
                                        if creator.userId == viewModel.salaryAdvanceListCreatorFilter {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "person.crop.circle.badge.checkmark")
                                    .font(.caption)
                                Text("Người tạo: \(selectedCreatorLabel)")
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(isCreatorFiltered ? theme.primaryLight : Color(hex: 0xF8FAFC))
                            .foregroundColor(isCreatorFiltered ? theme.primary : SemanticColors.textPrimary)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isCreatorFiltered ? theme.primary : SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                    }

                    if listFilterExpanded {
                        Divider()

                        if projects.count > 1 {
                            let selectedProjLabel: String = {
                                if viewModel.salaryAdvanceListProjectFilter == "ALL" {
                                    return "Tất cả dự án"
                                }
                                return projects.first(where: { $0.projectId == viewModel.salaryAdvanceListProjectFilter })?.displayName ?? "Tất cả dự án"
                            }()

                            Menu {
                                Button("Tất cả dự án") {
                                    viewModel.updateSalaryAdvanceListProjectFilter("ALL")
                                }
                                ForEach(projects) { p in
                                    Button(p.displayName) {
                                        viewModel.updateSalaryAdvanceListProjectFilter(p.projectId)
                                    }
                                }
                            } label: {
                                HStack {
                                    Text("Dự án: \(selectedProjLabel)")
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(SemanticColors.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textMuted)
                                }
                                .padding(9)
                                .background(Color(hex: 0xF8FAFC))
                                .cornerRadius(8)
                            }
                        }

                        Text("Trạng thái đề nghị")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(SalaryAdvanceContract.requestStateFilterOptions, id: \.0) { code, label in
                                    let selected = viewModel.salaryAdvanceListStateFilter == code
                                    Button {
                                        viewModel.updateSalaryAdvanceListStateFilter(code)
                                    } label: {
                                        Text(label)
                                            .font(.caption2.weight(selected ? .bold : .medium))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(selected ? theme.primaryLight : Color(hex: 0xF8FAFC))
                                            .foregroundColor(selected ? theme.primary : SemanticColors.textSecondary)
                                            .cornerRadius(6)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Text("Đối chiếu chứng từ")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(SalaryAdvanceContract.evidenceReviewStateFilterOptions, id: \.0) { code, label in
                                    let selected = viewModel.salaryAdvanceListEvidenceFilter == code
                                    Button {
                                        viewModel.updateSalaryAdvanceListEvidenceFilter(code)
                                    } label: {
                                        Text(label)
                                            .font(.caption2.weight(selected ? .bold : .medium))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(selected ? theme.primaryLight : Color(hex: 0xF8FAFC))
                                            .foregroundColor(selected ? theme.primary : SemanticColors.textSecondary)
                                            .cornerRadius(6)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if activeFilterCount > 0 {
                            Button("Đặt lại mặc định") {
                                viewModel.updateSalaryAdvanceListProjectFilter("ALL")
                                viewModel.updateSalaryAdvanceListStateFilter("ALL")
                                viewModel.updateSalaryAdvanceListEvidenceFilter("ALL")
                                viewModel.updateSalaryAdvanceListCreatorFilter("ALL")
                            }
                            .font(.caption.weight(.bold))
                            .foregroundColor(theme.primary)
                        }
                    }
                }
                .padding(12)
                .background(Color.white)
                .cornerRadius(12)

                if let err = viewModel.salaryAdvanceRequestsError, !err.isEmpty {
                    Text(err)
                        .font(.caption.weight(.bold))
                        .foregroundColor(SemanticColors.dangerText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg)
                        .cornerRadius(10)
                }

                if viewModel.salaryAdvanceRequestsLoading && viewModel.salaryAdvanceRequests.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Đang tải danh sách yêu cầu ứng lương...")
                            .padding(.vertical, 24)
                        Spacer()
                    }
                    .background(Color.white)
                    .cornerRadius(12)
                } else if filteredResult.visibleRequests.isEmpty {
                    Text("Chưa có yêu cầu ứng lương nào phù hợp với bộ lọc hiện tại.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(12)
                } else {
                    ForEach(filteredResult.visibleRequests) { req in
                        requestSummaryCard(req: req, theme: theme)
                    }

                    if viewModel.salaryAdvanceRequestsHasMore {
                        Button {
                            Task { await viewModel.loadMoreSalaryAdvanceRequests() }
                        } label: {
                            HStack {
                                if viewModel.salaryAdvanceRequestsLoadingMore {
                                    ProgressView().scaleEffect(0.8)
                                }
                                Text("Tải thêm yêu cầu")
                                    .font(.caption.weight(.bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white)
                            .foregroundColor(theme.primary)
                            .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceRequestsLoadingMore)
                    }
                }
            }
            .padding(14)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.refreshSalaryAdvanceRequests()
            }
        }
    }

    @ViewBuilder
    private func requestSummaryCard(req: SalaryAdvanceRequestSummary, theme: MiniBiThemePalette) -> some View {
        let attention = SalaryAdvanceContract.evaluateRequestAttention(req)
        let stateColors = requestStateTone(req.requestState)

        Button {
            KeyboardDismissal.dismiss()
            Task { await viewModel.openSalaryAdvanceRequestDetail(req.requestId) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                // Row 1: Worker Name + Code & Request State Pill
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(req.workerDisplayName.isEmpty ? "—" : req.workerDisplayName)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)
                            .lineLimit(1)
                        Text(req.workerEmployeeCode)
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textMuted)
                        if let borrowedBadge = SalaryAdvanceContract.formatBorrowedIdBadge(req) {
                            HStack(spacing: 4) {
                                Image(systemName: "person.text.rectangle.fill")
                                    .font(.system(size: 9))
                                Text(borrowedBadge)
                                    .font(.caption2.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(SemanticColors.warningBg)
                            .foregroundColor(SemanticColors.warningText)
                            .clipShape(Capsule())
                        }
                    }
                    Spacer()
                    Text(SalaryAdvanceContract.requestStateShortLabel(req.requestState))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(stateColors.bg)
                        .foregroundColor(stateColors.fg)
                        .clipShape(Capsule())
                }

                // Row 2: Amount + Payment Method & Project Name
                HStack(alignment: .firstTextBaseline) {
                    Text("\(SalaryAdvanceContract.formatVndAmount(req.requestedAmountVnd)) · \(SalaryAdvanceContract.paymentMethodLabel(req.paymentMethod))")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.primary)
                    Spacer()
                    Text(req.projectDisplayName)
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                        .lineLimit(1)
                }

                // Row 3: Created Time & Evidence / Attention Chip
                HStack {
                    Text(SalaryAdvanceContract.formatDateTimeVi(req.createdAt))
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textMuted)
                    Spacer()
                    if SalaryAdvanceContract.isSalaryAdvanceRequestMissingBill(req) {
                        Text("Thiếu ảnh bill")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(SemanticColors.warningBg)
                            .foregroundColor(SemanticColors.warningText)
                            .clipShape(Capsule())
                    } else if attention.pmNeedsAction, let reason = attention.pmReasonLabel {
                        Text(reason)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(SemanticColors.warningBg)
                            .foregroundColor(SemanticColors.warningText)
                            .clipShape(Capsule())
                    } else if req.paymentMethod.uppercased() == "CASH" && req.requestState.uppercased() == "APPROVED" {
                        let evColors = evidenceStateTone(req.evidenceReviewState)
                        Text(SalaryAdvanceContract.evidenceReviewStateShortLabel(req.evidenceReviewState))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(evColors.bg)
                            .foregroundColor(evColors.fg)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(12)
            .background(Color.white)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(attention.pmNeedsAction ? theme.primary.opacity(0.6) : SemanticColors.borderSubtle, lineWidth: attention.pmNeedsAction ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab 3: `Chi tiết yêu cầu`

    @ViewBuilder
    private func requestDetailTab(theme: MiniBiThemePalette) -> some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Navigation Header
                    HStack {
                        Button {
                            KeyboardDismissal.dismiss()
                            viewModel.backFromSalaryAdvanceDetailToList()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.left")
                                Text("Danh sách yêu cầu")
                            }
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white)
                            .foregroundColor(theme.primary)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            Task { await viewModel.refreshSalaryAdvanceActiveDetail() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                Text("Làm mới")
                            }
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white)
                            .foregroundColor(theme.primary)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceDetailLoading)
                    }

                    if let conflictMsg = viewModel.salaryAdvanceConflictBanner, !conflictMsg.isEmpty {
                        Text(conflictMsg)
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.warningText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.warningBg)
                            .cornerRadius(10)
                    }

                    if let detailErr = viewModel.salaryAdvanceDetailError, !detailErr.isEmpty {
                        Text(detailErr)
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .cornerRadius(10)
                    }

                    if viewModel.salaryAdvanceDetailLoading && viewModel.salaryAdvanceActiveDetail == nil {
                        HStack {
                            Spacer()
                            ProgressView("Đang tải chi tiết yêu cầu ứng lương...")
                                .padding(.vertical, 28)
                            Spacer()
                        }
                        .background(Color.white)
                        .cornerRadius(12)
                    } else if let detail = viewModel.salaryAdvanceActiveDetail {
                        let req = detail.request
                        let viewer = SalaryAdvanceContract.resolveViewerPresentation(
                            detail: detail,
                            context: viewModel.salaryAdvanceContext
                        )
                        requestDetailSummaryCard(detail: detail, viewer: viewer, theme: theme)
                        requestDetailPmActionsCard(req: req, theme: theme)
                        if req.paymentMethod.uppercased() == "CASH"
                            || req.allowedActions.canUploadEvidence
                            || req.allowedActions.canReviewEvidence
                            || !SalaryAdvanceContract.extractQldaHandoverEvidenceItems(detail).isEmpty
                            || !SalaryAdvanceContract.extractSingleDisbursementAccountantBills(detail).isEmpty {
                            requestDetailCashEvidenceCard(detail: detail, viewer: viewer, theme: theme)
                        }
                        requestDetailEventsAndMessagesCard(detail: detail, theme: theme)
                    }
                }
                .padding(14)
                .padding(.bottom, focusedField != nil ? 120 : 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await viewModel.performRefreshable {
                    await viewModel.refreshSalaryAdvanceActiveDetail()
                }
            }
            .onChange(of: focusedField) { target in
                guard let target else { return }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    withAnimation(.easeInOut(duration: 0.22)) {
                        scrollProxy.scrollTo(target, anchor: .center)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func requestDetailSummaryCard(
        detail: SalaryAdvanceRequestDetail,
        viewer: SalaryAdvanceViewerPresentation,
        theme: MiniBiThemePalette
    ) -> some View {
        let req = detail.request
        let accountantBills = SalaryAdvanceContract.extractSingleDisbursementAccountantBills(detail)
        let stateColors = requestStateTone(req.requestState)
        let evColors = evidenceStateTone(req.evidenceReviewState)
        let accountantNames = req.projectAccountants.map { acc in
            SalaryAdvanceContract.resolveActorDisplayName(
                displayName: acc.displayName,
                username: acc.username,
                fallback: acc.userId
            )
        }.joined(separator: ", ")
        let recruiterLabel = SalaryAdvanceContract.resolveActorDisplayName(
            displayName: req.workerRecruiterDisplayName,
            username: req.workerRecruiterUsername,
            fallback: "—"
        )
        let creatorLabel = SalaryAdvanceContract.resolveActorDisplayName(
            displayName: req.createdByDisplayName,
            username: req.createdByUsername,
            fallback: "—"
        )

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(req.workerDisplayName)
                        .font(.headline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                    let codeParts = [req.workerCode, req.workerEmployeeCode]
                        .compactMap { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    Text("Mã: \(codeParts.isEmpty ? "—" : codeParts) · #\(String(req.requestId.prefix(8)))")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textMuted)
                    if let borrowedBadge = SalaryAdvanceContract.formatBorrowedIdBadge(req) {
                        HStack(spacing: 4) {
                            Image(systemName: "person.text.rectangle.fill")
                                .font(.system(size: 9))
                            Text(borrowedBadge)
                                .font(.caption2.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(SemanticColors.warningBg)
                        .foregroundColor(SemanticColors.warningText)
                        .clipShape(Capsule())
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(SalaryAdvanceContract.requestStateShortLabel(req.requestState))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(stateColors.bg)
                        .foregroundColor(stateColors.fg)
                        .clipShape(Capsule())
                    if req.paymentMethod.uppercased() == "CASH" && req.requestState.uppercased() == "APPROVED" {
                        Text(SalaryAdvanceContract.evidenceReviewStateShortLabel(req.evidenceReviewState))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(evColors.bg)
                            .foregroundColor(evColors.fg)
                            .clipShape(Capsule())
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Số tiền đề nghị")
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textMuted)
                    Text(SalaryAdvanceContract.formatVndAmount(req.requestedAmountVnd))
                        .font(.title3.weight(.bold))
                        .foregroundColor(theme.primary)
                }
                Spacer()
                Text(SalaryAdvanceContract.paymentMethodLabel(req.paymentMethod))
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white)
                    .foregroundColor(SemanticColors.textPrimary)
                    .cornerRadius(8)
            }
            .padding(10)
            .background(Color(hex: 0xF8FAFC))
            .cornerRadius(8)

            if let borrowedReminder = SalaryAdvanceContract.formatBorrowedIdReminder(req) {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(SemanticColors.warningText)
                    Text(borrowedReminder)
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.warningText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.warningBg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SemanticColors.warningBorder, lineWidth: 1)
                )
            }

            if req.paymentMethod.uppercased() == "BANK_TRANSFER", let snap = req.paymentDestinationSnapshot {
                VStack(alignment: .leading, spacing: 3) {
                    Text(
                        req.isBorrowedId
                            ? "Tài khoản ngân hàng nhận chuyển khoản (Mượn CCCD · STK người thân/chủ CCCD)"
                            : "Tài khoản ngân hàng nhận chuyển khoản"
                    )
                    .font(.caption2.weight(.bold))
                    .foregroundColor(req.isBorrowedId ? SemanticColors.warningText : SemanticColors.textSecondary)
                    Text("Thụ hưởng: \(snap.bankShortName ?? snap.bankCode ?? "—") · STK: \(snap.bankAccountNumber ?? "—") · Chủ TK: \(snap.bankAccountHolderName ?? "—")")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textPrimary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(req.isBorrowedId ? SemanticColors.warningBg.opacity(0.65) : Color(hex: 0xF8FAFC))
                .cornerRadius(8)
            }

            if let bankQr = req.workerBankQr, bankQr.available {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "qrcode.viewfinder")
                            .font(.caption.weight(.bold))
                            .foregroundColor(theme.primary)
                        Text("Ảnh mã QR nhận tiền (Bank / ZaloPay / MoMo)")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)
                        Spacer()
                        Text("v\(bankQr.version)")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(SemanticColors.textMuted)
                    }
                    AuthenticatedRemoteImageView(
                        path: SalaryAdvanceContract.buildWorkerBankQrPreviewPath(
                            requestId: req.requestId,
                            documentId: bankQr.documentId
                        ),
                        maxHeight: 230,
                        contentMode: .fit,
                        previewTitle: "Ảnh mã QR nhận tiền (v\(bankQr.version))"
                    )
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: 0xF8FAFC))
                .cornerRadius(8)
            }

            if (req.disbursedAt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                || req.disbursementBatch != nil
                || !accountantBills.isEmpty {
                let disburser = SalaryAdvanceContract.resolveActorDisplayName(
                    req.disbursedByDisplayName,
                    fallbackLabel: "Kế toán"
                )
                let disbursedAtStr = req.disbursedAt ?? req.disbursementBatch?.disbursedAt ?? ""
                // Use accountantBills.count so Disbursing Accountant can still upload bills after REVIEWED (BI cce5cab3)
                let remainingBillSlots = max(0, SalaryAdvanceContract.evidenceMaxPhotosPerBatch - accountantBills.count)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundColor(SemanticColors.successText)
                        Text(viewer.isPureQldaViewer ? "Kế toán đã chi tiền" : "Đã xác nhận chi tiền")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.successText)
                        if SalaryAdvanceContract.isSalaryAdvanceRequestMissingBill(req) {
                            Text("Thiếu ảnh bill")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(SemanticColors.warningBg)
                                .foregroundColor(SemanticColors.warningText)
                                .clipShape(Capsule())
                        }
                        Spacer()
                        if !disbursedAtStr.isEmpty {
                            Text(SalaryAdvanceContract.formatDateTimeVi(disbursedAtStr))
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundColor(SemanticColors.successText)
                        }
                    }
                    Text("Người xác nhận: \(disburser)")
                        .font(.caption)
                        .foregroundColor(SemanticColors.textPrimary)
                    if let note = req.disbursedNote?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                        Text("Ghi chú chi tiền: \(note)")
                            .font(.caption)
                            .foregroundColor(SemanticColors.textSecondary)
                    }

                    // Multi-bill disbursement batch OR single accountant bills (KT -> QLDA)
                    if let batch = req.disbursementBatch {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "square.stack.3d.up.fill")
                                    .font(.caption)
                                    .foregroundColor(theme.primary)
                                Text("Đợt chi gộp \(batch.batchCode)")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.primary)
                                Spacer()
                                Text("\(batch.requestCount) đơn · \(SalaryAdvanceContract.formatVndAmount(batch.totalAmountVnd))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            if !batch.recipientDisplayName.isEmpty {
                                Text("Chi cho: \(batch.recipientDisplayName)")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                            if batch.hasBill {
                                Text(viewer.isPureQldaViewer ? "Bill Kế toán chuyển tiền cho bạn" : "Chứng từ Kế toán chi tiền (KT → QLDA)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                let billEntries: [SalaryAdvanceDisbursementBatchBill] = batch.bills.isEmpty
                                    ? [SalaryAdvanceDisbursementBatchBill(billId: "", uploadedAt: batch.disbursedAt)]
                                    : batch.bills
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(Array(billEntries.enumerated()), id: \.offset) { idx, billEntry in
                                            let billPath = SalaryAdvanceContract.buildDisbursementBatchBillPath(
                                                batchId: batch.batchId,
                                                billId: billEntry.billId.isEmpty ? nil : billEntry.billId,
                                                cacheBust: billEntry.uploadedAt.isEmpty ? nil : billEntry.uploadedAt
                                            )
                                            VStack(spacing: 3) {
                                                AuthenticatedRemoteImageView(
                                                    path: billPath,
                                                    maxHeight: 88,
                                                    contentMode: .fill,
                                                    previewTitle: "Bill chi gộp \(batch.batchCode) · Ảnh #\(idx + 1)"
                                                )
                                                .frame(width: 88, height: 88)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                                Text("Ảnh #\(idx + 1)")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundColor(SemanticColors.textPrimary)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.85))
                        .cornerRadius(8)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(viewer.isPureQldaViewer ? "Bill Kế toán chuyển tiền cho bạn" : "Chứng từ Kế toán chi tiền (KT → QLDA)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                Spacer()
                                if req.allowedActions.canUploadEvidence
                                    && viewer.hideRedundantDisburserUploadForm
                                    && remainingBillSlots > 0 {
                                    PhotosPicker(
                                        selection: $topBillPhotoItems,
                                        maxSelectionCount: remainingBillSlots,
                                        matching: .images
                                    ) {
                                        HStack(spacing: 4) {
                                            Image(systemName: "plus.circle.fill")
                                            Text("Thêm ảnh bill")
                                        }
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(theme.primary)
                                        .foregroundColor(.white)
                                        .clipShape(Capsule())
                                    }
                                    .disabled(viewModel.salaryAdvanceEvidenceUploading)
                                    .accessibilityIdentifier("salary_advance_top_add_bill_button")
                                    .onChange(of: topBillPhotoItems) { newItems in
                                        guard !newItems.isEmpty else { return }
                                        let picked = Array(newItems.prefix(remainingBillSlots))
                                        Task {
                                            var payloads: [(data: Data, fileName: String)] = []
                                            let stamp = Int(Date().timeIntervalSince1970)
                                            for (idx, item) in picked.enumerated() {
                                                if let data = try? await item.loadTransferable(type: Data.self) {
                                                    let fmt = Self.detectImageMimeAndExtension(from: data)
                                                    payloads.append((data: data, fileName: "bill-kt-\(stamp)-\(idx + 1).\(fmt.ext)"))
                                                }
                                            }
                                            if !payloads.isEmpty {
                                                await viewModel.uploadSalaryAdvanceEvidenceBatch(payloads)
                                            }
                                            topBillPhotoItems = []
                                        }
                                    }
                                }
                            }

                            if let progressText = viewModel.salaryAdvanceEvidenceUploadProgress,
                               viewer.hideRedundantDisburserUploadForm,
                               !progressText.isEmpty {
                                HStack(spacing: 6) {
                                    ProgressView().scaleEffect(0.75)
                                    Text(progressText)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(theme.primary)
                                }
                            }

                            if !accountantBills.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(Array(accountantBills.enumerated()), id: \.element.evidenceVersion) { idx, bill in
                                            VStack(spacing: 3) {
                                                AuthenticatedRemoteImageView(
                                                    path: bill.previewUrl,
                                                    maxHeight: 88,
                                                    contentMode: .fill,
                                                    previewTitle: viewer.isPureQldaViewer
                                                        ? "Bill Kế toán chuyển tiền · Ảnh #\(idx + 1)"
                                                        : "Chứng từ Kế toán chi tiền · Ảnh #\(idx + 1)"
                                                )
                                                .frame(width: 88, height: 88)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                                Text("Ảnh #\(idx + 1)")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundColor(SemanticColors.textPrimary)
                                            }
                                        }
                                    }
                                }
                            } else {
                                Text("Kế toán chi tiền chưa đính kèm bill chuyển khoản / phiếu chi lẻ.")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.85))
                        .cornerRadius(8)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.successBg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SemanticColors.successBorder, lineWidth: 1)
                )
            }

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 8) {
                detailGridCell("Dự án", req.projectDisplayName)
                detailGridCell("Kế toán phụ trách", accountantNames.isEmpty ? "—" : accountantNames)
                detailGridCell("Ngày đầu làm việc", SalaryAdvanceContract.formatWorkDateVi(req.workerStartDate))
                detailGridCell("Người tuyển", recruiterLabel)
                detailGridCell("Người tạo (QLDA)", creatorLabel)
                detailGridCell("Thời gian gửi", SalaryAdvanceContract.formatDateTimeVi(req.createdAt))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Nội dung đề nghị ban đầu")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(SemanticColors.textMuted)
                Text(req.initialContent.isEmpty ? "—" : req.initialContent)
                    .font(.caption)
                    .foregroundColor(SemanticColors.textPrimary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0xF8FAFC))
            .cornerRadius(8)

            if req.requestState.uppercased() == "HANDLED_EXTERNALLY",
               let extNote = req.handledExternallyNote, !extNote.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ghi chú xử lý ngoài BI (lịch sử)")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(SemanticColors.textMuted)
                    Text(extNote)
                        .font(.caption)
                        .foregroundColor(SemanticColors.textPrimary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.chipIdleBg)
                .cornerRadius(8)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Ứng 30 ngày gần nhất: \(req.workerAdvance30dSummary.totalCount) lần · \(SalaryAdvanceContract.formatVndAmount(req.workerAdvance30dSummary.totalAmountVnd))")
                        .font(.caption.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Spacer()
                    Button {
                        Task { await viewModel.openSalaryAdvanceRequestWorkerHistory(req.requestId) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "eye.fill")
                            Text("Lịch sử ứng")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0xF8FAFC))
                        .foregroundColor(theme.primary)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
                Text(SalaryAdvanceContract.historyQualifyingRuleDescription(req.workerAdvance30dSummary.qualifyingRule))
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
            }
        }
        .padding(14)
        .background(Color.white)
        .cornerRadius(12)
    }

    @ViewBuilder
    private func detailGridCell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundColor(SemanticColors.textMuted)
            Text(value.isEmpty ? "—" : value)
                .font(.caption.weight(.semibold))
                .foregroundColor(SemanticColors.textPrimary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func quickBankUpdatePanel(worker: SalaryAdvanceWorkerOption, theme: MiniBiThemePalette) -> some View {
        let isBusy = viewModel.salaryAdvanceQuickBankSaving || viewModel.salaryAdvanceQuickQrUploading
        let catalog = viewModel.salaryAdvanceQuickBankCatalog

        VStack(alignment: .leading, spacing: 8) {
            Button {
                KeyboardDismissal.dismiss()
                if !quickBankOpen {
                    let existing = worker.bankAccount
                    quickBankId = existing?.bankId ?? ""
                    quickBankCustomName = (existing?.bankId?.isEmpty == false) ? "" : (existing?.institutionName ?? "")
                    quickBankAccountNumber = existing?.accountNumber ?? ""
                    quickBankAccountHolder = existing?.accountHolderName ?? worker.displayName
                    viewModel.salaryAdvanceQuickBankError = nil
                    viewModel.salaryAdvanceQuickQrError = nil
                    Task { await viewModel.loadSalaryAdvanceQuickBankCatalogIfNeeded() }
                }
                withAnimation(.easeInOut(duration: 0.18)) {
                    quickBankOpen.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "building.columns.fill")
                        .font(.caption)
                    Text("Cập nhật nhanh STK / Mã QR")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Image(systemName: quickBankOpen ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .foregroundColor(theme.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(theme.primaryLight.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("salary_advance_quick_bank_toggle_button")

            if quickBankOpen {
                VStack(alignment: .leading, spacing: 10) {
                    // Cách 1: Nhập / Cập nhật STK vào hồ sơ NLĐ
                    Text("Cách 1: Lưu STK ngân hàng vào hồ sơ NLĐ")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(SemanticColors.textSecondary)

                    if let bankErr = viewModel.salaryAdvanceQuickBankError, !bankErr.isEmpty {
                        Text(bankErr)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .cornerRadius(6)
                    }

                    if !catalog.isEmpty {
                        Menu {
                            ForEach(catalog) { bank in
                                Button {
                                    quickBankId = bank.bankId
                                    quickBankCustomName = ""
                                } label: {
                                    HStack {
                                        Text(bank.displayName)
                                        if quickBankId == bank.bankId {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                            Button("Ngân hàng / Ví khác (nhập tay)") {
                                quickBankId = "__OTHER__"
                            }
                        } label: {
                            HStack {
                                let labelText: String = {
                                    if quickBankId == "__OTHER__" {
                                        return "Ngân hàng / Ví khác (nhập tay)"
                                    }
                                    if let found = catalog.first(where: { $0.bankId == quickBankId }) {
                                        return found.displayName
                                    }
                                    return "Chọn ngân hàng..."
                                }()
                                Text(labelText)
                                    .font(.caption)
                                    .foregroundColor(SemanticColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(9)
                            .background(Color.white)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .disabled(isBusy)
                    }

                    if catalog.isEmpty || quickBankId.isEmpty || quickBankId == "__OTHER__" {
                        TextField(
                            viewModel.salaryAdvanceQuickBankCatalogLoading
                                ? "Đang tải danh sách ngân hàng..."
                                : "Tên ngân hàng / Ví (VD: Vietcombank, MBBank...)",
                            text: $quickBankCustomName
                        )
                        .font(.caption)
                        .padding(9)
                        .background(Color.white)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )
                        .disabled(isBusy)
                    }

                    TextField("Số tài khoản (hỗ trợ chữ & số, không dấu cách)", text: $quickBankAccountNumber)
                        .font(.caption.monospaced())
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .padding(9)
                        .background(Color.white)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )
                        .disabled(isBusy)

                    TextField("Tên chủ tài khoản (chính chủ NLĐ)", text: $quickBankAccountHolder)
                        .font(.caption)
                        .padding(9)
                        .background(Color.white)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                        )
                        .disabled(isBusy)

                    Button {
                        KeyboardDismissal.dismiss()
                        Task {
                            let ok = await viewModel.saveSalaryAdvanceQuickBankAccount(
                                bankId: quickBankId,
                                customBankName: quickBankCustomName,
                                accountNumber: quickBankAccountNumber,
                                accountHolderName: quickBankAccountHolder
                            )
                            if ok {
                                quickBankOpen = false
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if viewModel.salaryAdvanceQuickBankSaving {
                                ProgressView().tint(.white).scaleEffect(0.8)
                            }
                            Text(viewModel.salaryAdvanceQuickBankSaving ? "Đang lưu STK..." : "Lưu STK vào hồ sơ NLĐ")
                                .font(.caption.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(theme.primary)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                    .accessibilityIdentifier("salary_advance_create_save_bank_button")

                    Divider()

                    // Cách 2: Tải ảnh mã QR nhận tiền (BANK_QR)
                    Text("Cách 2: Tải ảnh mã QR nhận tiền (Ngân hàng / MoMo / ZaloPay)")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(SemanticColors.textSecondary)

                    if let qrErr = viewModel.salaryAdvanceQuickQrError, !qrErr.isEmpty {
                        Text(qrErr)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .cornerRadius(6)
                    }

                    PhotosPicker(selection: $quickQrPhotoItem, matching: .images) {
                        HStack(spacing: 6) {
                            if viewModel.salaryAdvanceQuickQrUploading {
                                ProgressView().scaleEffect(0.8)
                            } else {
                                Image(systemName: "qrcode.viewfinder")
                            }
                            Text(viewModel.salaryAdvanceQuickQrUploading ? "Đang tải ảnh mã QR..." : "Tải ảnh mã QR nhận tiền (BANK_QR)")
                                .font(.caption.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Color(hex: 0xEBF3FB))
                        .foregroundColor(Color(hex: 0x1E6BB8))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .disabled(isBusy)
                    .onChange(of: quickQrPhotoItem) { newItem in
                        guard let newItem else { return }
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self) {
                                let fmt = Self.detectImageMimeAndExtension(from: data)
                                let ok = await viewModel.uploadSalaryAdvanceQuickBankQr(
                                    data: data,
                                    fileName: "bank-qr-\(Int(Date().timeIntervalSince1970)).\(fmt.ext)",
                                    mimeType: fmt.mime
                                )
                                if ok {
                                    quickBankOpen = false
                                }
                            } else {
                                viewModel.salaryAdvanceQuickQrError = "Không thể đọc dữ liệu ảnh đã chọn. Vui lòng thử ảnh JPEG hoặc PNG khác."
                            }
                            quickQrPhotoItem = nil
                        }
                    }

                    Text("Chấp nhận JPEG/PNG (tối đa 10 MB). Có mã QR sẽ đủ điều kiện tạo đơn chuyển khoản ngay.")
                        .font(.caption2)
                        .foregroundColor(SemanticColors.textMuted)
                }
                .padding(10)
                .background(Color(hex: 0xF8FAFC))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                )
            }
        }
    }

    @ViewBuilder
    private func requestDetailPmActionsCard(req: SalaryAdvanceRequestSummary, theme: MiniBiThemePalette) -> some View {
        let canConfirmDisbursed = req.canConfirmDisbursed || req.allowedActions.canConfirmDisbursed
        let hasAccountantActions = canConfirmDisbursed
            || req.allowedActions.canApprove
            || req.allowedActions.canRequestInfo
            || req.allowedActions.canReject
        let hasPmActions = req.allowedActions.canProvideInfo || req.allowedActions.canWithdraw

        if hasAccountantActions || hasPmActions {
            VStack(alignment: .leading, spacing: 10) {
                Text(hasAccountantActions ? "Thao tác xử lý & Xác nhận chi tiền" : "Thao tác của Quản lý dự án (QLDA)")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)

                if canConfirmDisbursed {
                    Button {
                        KeyboardDismissal.dismiss()
                        confirmDisbursedNote = ""
                        confirmDisbursedChecked = false
                        disburseReceiptItems = []
                        disburseReceiptPhotoItems = []
                        disburseSheetError = nil
                        showConfirmDisbursedSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            if viewModel.salaryAdvanceActionSubmitting {
                                ProgressView().tint(.white).scaleEffect(0.85)
                            } else {
                                Image(systemName: "checkmark.seal.fill")
                            }
                            Text("Xác nhận đã chi tiền")
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(SemanticColors.successText)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.salaryAdvanceActionSubmitting || viewModel.salaryAdvanceEvidenceUploading)
                    .accessibilityIdentifier("salary_advance_confirm_disbursed_button")
                }

                if req.allowedActions.canProvideInfo
                    || req.allowedActions.canWithdraw
                    || req.allowedActions.canApprove
                    || req.allowedActions.canRequestInfo {
                    TextField(
                        req.allowedActions.canProvideInfo
                            ? "Nội dung phản hồi bổ sung thông tin (tùy chọn)..."
                            : (req.allowedActions.canRequestInfo
                                ? "Ghi chú chấp thuận hoặc yêu cầu bổ sung (tùy chọn)..."
                                : "Ghi chú xử lý (tùy chọn)..."),
                        text: Binding(
                            get: { viewModel.salaryAdvanceActionNoteDraft },
                            set: { viewModel.updateSalaryAdvanceActionNoteDraft($0) }
                        ),
                        axis: .vertical
                    )
                    .focused($focusedField, equals: .actionNote)
                    .lineLimit(2...4)
                    .font(.subheadline)
                    .padding(10)
                    .background(Color(hex: 0xF8FAFC))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                    )
                    .id(FocusedField.actionNote)
                }

                if req.allowedActions.canApprove || req.allowedActions.canRequestInfo {
                    HStack(spacing: 8) {
                        if req.allowedActions.canApprove {
                            Button {
                                KeyboardDismissal.dismiss()
                                if viewModel.salaryAdvanceContext?.isDisbursingAccountant == true {
                                    confirmDisbursedNote = viewModel.salaryAdvanceActionNoteDraft
                                    confirmDisbursedChecked = false
                                    disburseReceiptItems = []
                                    disburseReceiptPhotoItems = []
                                    disburseSheetError = nil
                                    showApproveDisburseSheet = true
                                } else {
                                    Task { await viewModel.submitSalaryAdvanceTransitionAction("APPROVE") }
                                }
                            } label: {
                                Text("Chấp thuận")
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(theme.primary)
                                    .foregroundColor(.white)
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.salaryAdvanceActionSubmitting || viewModel.salaryAdvanceEvidenceUploading)
                        }

                        if req.allowedActions.canRequestInfo {
                            Button {
                                KeyboardDismissal.dismiss()
                                Task { await viewModel.submitSalaryAdvanceTransitionAction("REQUEST_INFO") }
                            } label: {
                                Text("Yêu cầu bổ sung")
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(SemanticColors.warningBg)
                                    .foregroundColor(SemanticColors.warningText)
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.salaryAdvanceActionSubmitting || viewModel.salaryAdvanceEvidenceUploading)
                        }
                    }
                }

                HStack(spacing: 8) {
                    if req.allowedActions.canProvideInfo {
                        Button {
                            KeyboardDismissal.dismiss()
                            Task { await viewModel.submitSalaryAdvanceTransitionAction("PROVIDE_INFO") }
                        } label: {
                            HStack(spacing: 6) {
                                if viewModel.salaryAdvanceActionSubmitting {
                                    ProgressView().tint(.white).scaleEffect(0.8)
                                }
                                Text("Gửi bổ sung thông tin")
                                    .font(.caption.weight(.bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(theme.primary)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceActionSubmitting)
                    }

                    if req.allowedActions.canReject {
                        let isApprovedCancel = req.requestState.uppercased() == "APPROVED"
                        Button {
                            KeyboardDismissal.dismiss()
                            rejectReasonNote = viewModel.salaryAdvanceActionNoteDraft
                            showRejectConfirmSheet = true
                        } label: {
                            Text(isApprovedCancel ? "Hủy đơn đã duyệt" : "Từ chối / Hủy đơn")
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(SemanticColors.dangerBg)
                                .foregroundColor(SemanticColors.dangerText)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceActionSubmitting)
                        .accessibilityIdentifier("salary_advance_reject_button")
                    }

                    if req.allowedActions.canWithdraw {
                        Button {
                            KeyboardDismissal.dismiss()
                            showWithdrawConfirmAlert = true
                        } label: {
                            Text("Rút yêu cầu")
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(SemanticColors.dangerBg)
                                .foregroundColor(SemanticColors.dangerText)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceActionSubmitting)
                    }
                }
            }
            .padding(14)
            .background(Color.white)
            .cornerRadius(12)
        }
    }

    @ViewBuilder
    private func transitionDisbursementSheetView(action: String, theme: MiniBiThemePalette) -> some View {
        let detail = viewModel.salaryAdvanceActiveDetail
        let req = detail?.request
        let remainingSlots: Int = {
            if action == "APPROVE" {
                return SalaryAdvanceContract.evidenceMaxPhotosPerBatch
            }
            guard let detail else { return SalaryAdvanceContract.evidenceMaxPhotosPerBatch }
            return max(0, SalaryAdvanceContract.evidenceMaxPhotosPerBatch - SalaryAdvanceContract.countCurrentCycleEvidencePhotos(detail: detail))
        }()
        let uiState = SalaryAdvanceContract.resolveTransitionDisbursementUiState(
            action: action,
            paymentMethod: req?.paymentMethod,
            canDisburse: viewModel.salaryAdvanceContext?.isDisbursingAccountant == true,
            confirmDisbursedChecked: confirmDisbursedChecked,
            selectedFileCount: disburseReceiptItems.count,
            remainingEvidenceSlots: remainingSlots,
            defaultSubmitLabel: action == "APPROVE" ? "Chấp thuận yêu cầu" : "Xác nhận đã chi tiền"
        )
        let isSubmitting = viewModel.salaryAdvanceActionSubmitting || viewModel.salaryAdvanceEvidenceUploading
        let canPressSubmit = !isSubmitting && !uiState.submitBlockedByCheckbox
        let pickerRemaining = max(0, remainingSlots - disburseReceiptItems.count)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let err = disburseSheetError, !err.isEmpty {
                        Text(err)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg)
                            .cornerRadius(8)
                    }

                    if let req {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("SỐ TIỀN ĐỢT CHI")
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(SemanticColors.textSecondary)
                                    Text(SalaryAdvanceContract.formatVndAmount(req.requestedAmountVnd))
                                        .font(.title3.weight(.bold))
                                        .foregroundColor(theme.primary)
                                }
                                Spacer()
                                Text(SalaryAdvanceContract.paymentMethodLabel(req.paymentMethod))
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(theme.primaryLight)
                                    .foregroundColor(theme.primary)
                                    .clipShape(Capsule())
                            }
                            Text("NLĐ: \(req.workerDisplayName) (\(req.workerEmployeeCode))")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                            Text("Dự án: \(req.projectDisplayName)")
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textSecondary)
                            if req.paymentMethod.uppercased() == SalaryAdvanceContract.paymentMethodBankTransfer,
                               let snap = req.paymentDestinationSnapshot {
                                Text("TK nhận: \(snap.institutionName) · \(snap.accountNumber) · \(snap.accountHolderName)")
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(SemanticColors.textPrimary)
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.white)
                                    .cornerRadius(6)
                            }
                        }
                        .padding(12)
                        .background(theme.primaryLight.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(action == "APPROVE" ? "Ghi chú chấp thuận / chi tiền (tùy chọn)" : "Ghi chú xác nhận chi tiền (tùy chọn)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Nhập mã giao dịch hoặc ghi chú (không bắt buộc)...", text: $confirmDisbursedNote, axis: .vertical)
                            .lineLimit(2...4)
                            .font(.subheadline)
                            .padding(10)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                            .disabled(isSubmitting)
                    }

                    if uiState.showDisbursementSection {
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                confirmDisbursedChecked.toggle()
                                if !confirmDisbursedChecked {
                                    disburseReceiptItems = []
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: confirmDisbursedChecked ? "checkmark.square.fill" : "square")
                                        .font(.title3)
                                        .foregroundColor(confirmDisbursedChecked ? theme.primary : SemanticColors.textMuted)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Xác nhận đã chi tiền")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        Text(
                                            action == "APPROVE"
                                                ? "Tick nếu đã chuyển khoản / chi tiền mặt ngay lúc duyệt để mở nút tải lên Bill CK hoặc Phiếu chi."
                                                : "Tick sau khi đã đối chiếu đúng số tiền & người đề nghị để mở nút tải lên Bill CK hoặc Phiếu chi."
                                        )
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(isSubmitting)
                            .accessibilityIdentifier("salary_advance_transition_confirm_disbursed_checkbox")

                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(uiState.uploadSectionLabel)
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(SemanticColors.textPrimary)
                                    Spacer()
                                    if !disburseReceiptItems.isEmpty {
                                        Text("\(disburseReceiptItems.count) ảnh đã chọn")
                                            .font(.caption2.weight(.bold))
                                            .foregroundColor(theme.primary)
                                    }
                                }

                                Text(uiState.uploadHelperText)
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textSecondary)

                                HStack(spacing: 8) {
                                    Button {
                                        KeyboardDismissal.dismiss()
                                        showDisburseReceiptCamera = true
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "camera.fill")
                                            Text("Chụp ảnh")
                                        }
                                        .font(.caption.weight(.bold))
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                        .background(uiState.uploadButtonEnabled ? theme.primary : Color.gray.opacity(0.3))
                                        .foregroundColor(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!uiState.uploadButtonEnabled || isSubmitting)

                                    PhotosPicker(
                                        selection: $disburseReceiptPhotoItems,
                                        maxSelectionCount: max(1, pickerRemaining),
                                        matching: .images
                                    ) {
                                        HStack(spacing: 5) {
                                            Image(systemName: "photo.on.rectangle.angled")
                                            Text(uiState.uploadButtonLabel)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.8)
                                        }
                                        .font(.caption.weight(.bold))
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                        .background(uiState.uploadButtonEnabled ? Color(hex: 0xEBF3FB) : Color(hex: 0xF1F5F9))
                                        .foregroundColor(uiState.uploadButtonEnabled ? Color(hex: 0x1E6BB8) : SemanticColors.textMuted)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                    .disabled(!uiState.uploadButtonEnabled || isSubmitting)
                                    .onChange(of: disburseReceiptPhotoItems) { newItems in
                                        guard !newItems.isEmpty else { return }
                                        let allowed = max(0, remainingSlots - disburseReceiptItems.count)
                                        let picked = Array(newItems.prefix(allowed))
                                        Task {
                                            let stamp = Int(Date().timeIntervalSince1970)
                                            for (idx, item) in picked.enumerated() {
                                                if let data = try? await item.loadTransferable(type: Data.self) {
                                                    let fmt = Self.detectImageMimeAndExtension(from: data)
                                                    disburseReceiptItems.append((
                                                        id: UUID(),
                                                        data: data,
                                                        fileName: "chung-tu-chi-\(stamp)-\(idx + 1).\(fmt.ext)"
                                                    ))
                                                }
                                            }
                                            disburseReceiptPhotoItems = []
                                        }
                                    }
                                }

                                if !disburseReceiptItems.isEmpty {
                                    VStack(spacing: 6) {
                                        ForEach(disburseReceiptItems, id: \.id) { item in
                                            HStack(spacing: 8) {
                                                if let uiImg = UIImage(data: item.data) {
                                                    Image(uiImage: uiImg)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: 40, height: 40)
                                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                                }
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(item.fileName)
                                                        .font(.caption2.weight(.semibold))
                                                        .lineLimit(1)
                                                    Text(SalaryAdvanceContract.formatFileSizeBytes(Int64(item.data.count)))
                                                        .font(.caption2)
                                                        .foregroundColor(SemanticColors.textMuted)
                                                }
                                                Spacer()
                                                Button {
                                                    disburseReceiptItems.removeAll { $0.id == item.id }
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .foregroundColor(SemanticColors.dangerText)
                                                }
                                                .buttonStyle(.plain)
                                                .disabled(isSubmitting)
                                            }
                                            .padding(6)
                                            .background(Color.white)
                                            .cornerRadius(8)
                                        }
                                    }
                                }
                            }
                            .padding(10)
                            .background(Color.white.opacity(uiState.uploadButtonEnabled ? 1 : 0.65))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(uiState.uploadButtonEnabled ? theme.primary.opacity(0.4) : SemanticColors.borderSubtle, style: StrokeStyle(lineWidth: 1, dash: [4]))
                            )
                        }
                        .padding(12)
                        .background(Color(hex: 0xF8FAFC))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    if let progressText = viewModel.salaryAdvanceEvidenceUploadProgress, !progressText.isEmpty {
                        HStack(spacing: 6) {
                            ProgressView().scaleEffect(0.8)
                            Text(progressText)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.primary)
                        }
                    }

                    Button {
                        KeyboardDismissal.dismiss()
                        disburseSheetError = nil
                        let note = confirmDisbursedNote
                        let checked = confirmDisbursedChecked
                        let receipts = disburseReceiptItems.map { (data: $0.data, fileName: $0.fileName) }
                        Task {
                            let res = await viewModel.submitSalaryAdvanceTransitionWithOptionalReceipts(
                                action: action,
                                note: note,
                                confirmDisbursed: checked,
                                receipts: receipts
                            )
                            if res.ok {
                                disburseReceiptItems = []
                                confirmDisbursedNote = ""
                                confirmDisbursedChecked = false
                                showConfirmDisbursedSheet = false
                                showApproveDisburseSheet = false
                            } else {
                                disburseSheetError = res.errorMessage
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isSubmitting {
                                ProgressView().tint(.white).scaleEffect(0.85)
                            } else {
                                Image(systemName: "checkmark.seal.fill")
                            }
                            Text(isSubmitting ? "Đang xử lý..." : uiState.submitLabel)
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(canPressSubmit ? SemanticColors.successText : Color.gray.opacity(0.4))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canPressSubmit)
                }
                .padding(16)
            }
            .background(SemanticColors.canvasCalm)
            .navigationTitle(action == "APPROVE" ? "Chấp thuận & Chi tiền" : "Xác nhận đã chi tiền")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") {
                        showConfirmDisbursedSheet = false
                        showApproveDisburseSheet = false
                    }
                    .disabled(isSubmitting)
                }
            }
        }
    }

    @ViewBuilder
    private func rejectOrCancelRequestSheetView(theme: MiniBiThemePalette) -> some View {
        let isApproved = viewModel.salaryAdvanceActiveDetail?.request.requestState.uppercased() == "APPROVED"
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(isApproved ? "Hủy đơn ứng lương đã duyệt (chưa chi tiền)?" : "Từ chối yêu cầu ứng lương?")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Lý do từ chối / hủy đơn (tùy chọn)")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.textSecondary)
                        TextField("Nhập lý do từ chối hoặc hủy đơn (không bắt buộc)...", text: $rejectReasonNote, axis: .vertical)
                            .lineLimit(2...5)
                            .font(.subheadline)
                            .padding(10)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                            )
                    }

                    Button(role: .destructive) {
                        KeyboardDismissal.dismiss()
                        let trimmed = rejectReasonNote.trimmingCharacters(in: .whitespacesAndNewlines)
                        showRejectConfirmSheet = false
                        Task {
                            await viewModel.submitSalaryAdvanceTransitionAction("REJECT", noteOverride: trimmed.isEmpty ? nil : trimmed)
                        }
                    } label: {
                        Text(isApproved ? "Xác nhận hủy đơn" : "Xác nhận từ chối")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(SemanticColors.dangerText)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .background(SemanticColors.canvasCalm)
            .navigationTitle(isApproved ? "Hủy đơn ứng lương" : "Từ chối yêu cầu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { showRejectConfirmSheet = false }
                }
            }
        }
    }

    @ViewBuilder
    private func detailMissingPortraitCard(
        req: SalaryAdvanceRequestSummary,
        viewer: SalaryAdvanceViewerPresentation,
        theme: MiniBiThemePalette
    ) -> some View {
        // Matches BI commit 02955862 gating: `isCurrentRequestProjectManager || is_supervisory_viewer`
        let canUploadPortrait = viewer.isCurrentRequestProjectManager
            || viewModel.salaryAdvanceContext?.isSupervisoryViewer == true
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .font(.caption)
                    .foregroundColor(SemanticColors.warningText)
                Text("NLĐ chưa có ảnh chân dung hồ sơ")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
            }
            Text("Vui lòng bổ sung ảnh chân dung chuẩn trong hồ sơ của \(req.workerDisplayName) (\(req.workerEmployeeCode)) để Kế toán mở khóa xác nhận «Đã đối chiếu».")
                .font(.caption2)
                .foregroundColor(SemanticColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let err = viewModel.salaryAdvanceDetailPortraitError, !err.isEmpty {
                Text(err)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(SemanticColors.dangerText)
            }
            if canUploadPortrait {
                HStack(spacing: 8) {
                    Button {
                        KeyboardDismissal.dismiss()
                        showDetailPortraitCamera = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "camera.fill")
                            Text("Chụp ảnh")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(theme.primary)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.salaryAdvanceDetailPortraitUploading)

                    PhotosPicker(selection: $detailPortraitPhotoItem, matching: .images) {
                        HStack(spacing: 5) {
                            if viewModel.salaryAdvanceDetailPortraitUploading {
                                ProgressView().scaleEffect(0.75)
                            } else {
                                Image(systemName: "arrow.up.circle.fill")
                            }
                            Text(viewModel.salaryAdvanceDetailPortraitUploading ? "Đang tải ảnh hồ sơ..." : "Tải ảnh chân dung NLĐ lên ngay")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white)
                        .foregroundColor(theme.primary)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(theme.primary, lineWidth: 1)
                        )
                    }
                    .disabled(viewModel.salaryAdvanceDetailPortraitUploading)
                    .accessibilityIdentifier("salary_advance_detail_upload_portrait_button")
                    .onChange(of: detailPortraitPhotoItem) { newItem in
                        guard let newItem else { return }
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self) {
                                let fmt = Self.detectImageMimeAndExtension(from: data)
                                _ = await viewModel.uploadSalaryAdvanceDetailWorkerPortrait(
                                    data: data,
                                    fileName: "chan-dung-nld-\(Int(Date().timeIntervalSince1970)).\(fmt.ext)",
                                    mimeType: fmt.mime
                                )
                            } else {
                                viewModel.salaryAdvanceDetailPortraitError = "Không thể đọc dữ liệu ảnh đã chọn. Vui lòng thử ảnh JPEG hoặc PNG khác."
                            }
                            detailPortraitPhotoItem = nil
                        }
                    }
                }
                Text("JPEG / PNG · tối đa 10 MB · lưu thẳng vào hồ sơ NLĐ")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.warningBg.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(SemanticColors.warningBorder, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func requestDetailCashEvidenceCard(
        detail: SalaryAdvanceRequestDetail,
        viewer: SalaryAdvanceViewerPresentation,
        theme: MiniBiThemePalette
    ) -> some View {
        let req = detail.request
        let evColors = evidenceStateTone(req.evidenceReviewState)
        let isBankTransfer = req.paymentMethod.uppercased() == SalaryAdvanceContract.paymentMethodBankTransfer
        let accountantBills = SalaryAdvanceContract.extractSingleDisbursementAccountantBills(detail)
        let qldaItems = SalaryAdvanceContract.extractQldaHandoverEvidenceItems(detail)
        let activeQldaItem: SalaryAdvanceEvidenceStageItem? = {
            guard !qldaItems.isEmpty else { return nil }
            if let sel = viewModel.salaryAdvanceSelectedEvidenceVersion,
               let matched = qldaItems.first(where: { $0.evidenceVersion == sel }) {
                return matched
            }
            return qldaItems.last
        }()
        let activeQldaIndex: Int = {
            guard let activeQldaItem,
                  let idx = qldaItems.firstIndex(where: { $0.evidenceVersion == activeQldaItem.evidenceVersion }) else {
                return qldaItems.count
            }
            return idx + 1
        }()

        if viewer.isPureQldaViewer {
            // Radically simplified Step 2 UI for low-tech QLDA viewers (BI PR #155)
            // Zero raw "Ảnh v1 / Ảnh v2" pills or "(v2 · 490.3 KB)" byte sizes.
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(isBankTransfer ? "Gửi ảnh chuyển tiền cho NLĐ" : "Gửi ảnh giao tiền mặt cho NLĐ")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                    Spacer()
                    Text(SalaryAdvanceContract.evidenceSimpleStatusLabel(req.evidenceReviewState))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(evColors.bg)
                        .foregroundColor(evColors.fg)
                        .clipShape(Capsule())
                }

                if !isBankTransfer, req.workerPortrait?.available != true {
                    detailMissingPortraitCard(req: req, viewer: viewer, theme: theme)
                }

                if req.allowedActions.canUploadEvidence {
                    if let progressText = viewModel.salaryAdvanceEvidenceUploadProgress, !progressText.isEmpty {
                        HStack(spacing: 6) {
                            ProgressView().scaleEffect(0.75)
                            Text(progressText)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.primary)
                        }
                    }

                    if let evErr = viewModel.salaryAdvanceEvidenceError, !evErr.isEmpty {
                        Text(evErr)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                    }

                    TextField(
                        "Ghi chú ngắn (không bắt buộc)...",
                        text: Binding(
                            get: { viewModel.salaryAdvanceEvidenceCaptionDraft },
                            set: { viewModel.updateSalaryAdvanceEvidenceCaptionDraft($0) }
                        )
                    )
                    .focused($focusedField, equals: .evidenceCaption)
                    .font(.subheadline)
                    .padding(10)
                    .background(Color(hex: 0xF8FAFC))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                    )
                    .id(FocusedField.evidenceCaption)

                    HStack(spacing: 10) {
                        Button {
                            KeyboardDismissal.dismiss()
                            showEvidenceCamera = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "camera.fill")
                                Text("Chụp ảnh")
                            }
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(theme.primary)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceEvidenceUploading)

                        PhotosPicker(
                            selection: $evidencePhotoItems,
                            maxSelectionCount: SalaryAdvanceContract.evidenceMaxPhotosPerBatch,
                            matching: .images
                        ) {
                            HStack(spacing: 6) {
                                if viewModel.salaryAdvanceEvidenceUploading {
                                    ProgressView().scaleEffect(0.8)
                                } else {
                                    Image(systemName: "photo.on.rectangle.angled")
                                }
                                Text("Chọn ảnh (nhiều ảnh)")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(Color(hex: 0xEBF3FB))
                            .foregroundColor(Color(hex: 0x1E6BB8))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .disabled(viewModel.salaryAdvanceEvidenceUploading)
                        .onChange(of: evidencePhotoItems) { newItems in
                            guard !newItems.isEmpty else { return }
                            let picked = Array(newItems.prefix(SalaryAdvanceContract.evidenceMaxPhotosPerBatch))
                            Task {
                                var payloads: [(data: Data, fileName: String)] = []
                                let stamp = Int(Date().timeIntervalSince1970)
                                for (idx, item) in picked.enumerated() {
                                    if let data = try? await item.loadTransferable(type: Data.self) {
                                        let fmt = Self.detectImageMimeAndExtension(from: data)
                                        payloads.append((data: data, fileName: "chung-tu-qlda-\(stamp)-\(idx + 1).\(fmt.ext)"))
                                    }
                                }
                                if !payloads.isEmpty {
                                    await viewModel.uploadSalaryAdvanceEvidenceBatch(payloads)
                                }
                                evidencePhotoItems = []
                            }
                        }
                    }
                }

                Divider()

                Text("Ảnh bạn đã gửi cho NLĐ (\(qldaItems.count) ảnh)")
                    .font(.caption.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)

                if qldaItems.isEmpty {
                    Text(
                        isBankTransfer
                            ? "Bạn chưa gửi ảnh chuyển tiền cho NLĐ. Hãy bấm «Chụp ảnh» hoặc «Chọn ảnh (nhiều ảnh)» ở trên để gửi."
                            : "Bạn chưa gửi ảnh giao tiền mặt cho NLĐ. Hãy bấm «Chụp ảnh» hoặc «Chọn ảnh (nhiều ảnh)» ở trên để gửi."
                    )
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xF8FAFC))
                    .cornerRadius(8)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        ForEach(Array(qldaItems.enumerated()), id: \.element.evidenceVersion) { idx, item in
                            VStack(alignment: .leading, spacing: 3) {
                                AuthenticatedRemoteImageView(
                                    path: item.previewUrl,
                                    maxHeight: 96,
                                    contentMode: .fill,
                                    previewTitle: "Ảnh bạn gửi cho NLĐ · Ảnh #\(idx + 1)"
                                )
                                .frame(height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                Text("Ảnh #\(idx + 1)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(SemanticColors.textPrimary)
                                if let note = item.captionNote, !note.isEmpty {
                                    Text(note)
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(Color.white)
            .cornerRadius(12)
        } else {
            // Accountant / Disburser / Admin / BoD Comparison & Review View (BI PR #155)
            // Strictly shows ONLY QLDA handover photos here; Disbursing Accountant bills live in top card.
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(
                        isBankTransfer
                            ? "Đối chiếu tài khoản thụ hưởng & ảnh QLDA chuyển tiền cho NLĐ"
                            : "Đối chiếu ảnh chân dung & ảnh QLDA giao tiền cho NLĐ"
                    )
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    Spacer()
                    Text(SalaryAdvanceContract.evidenceSimpleStatusLabel(req.evidenceReviewState))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(evColors.bg)
                        .foregroundColor(evColors.fg)
                        .clipShape(Capsule())
                }

                if !isBankTransfer {
                    if req.workerPortrait?.available == true {
                        Text("Ảnh chân dung hồ sơ NLĐ trong hệ thống:")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SemanticColors.textPrimary)

                        AuthenticatedRemoteImageView(
                            path: SalaryAdvanceContract.buildWorkerPortraitPreviewPath(
                                requestId: req.requestId,
                                expectedDocumentId: req.workerPortrait?.documentId
                            ),
                            maxHeight: 190,
                            contentMode: .fit,
                            previewTitle: "Ảnh chân dung hồ sơ NLĐ"
                        )
                    } else {
                        detailMissingPortraitCard(req: req, viewer: viewer, theme: theme)
                    }
                }

                if !qldaItems.isEmpty {
                    Divider()
                    Text("Ảnh QLDA gửi cho NLĐ (\(qldaItems.count) ảnh):")
                        .font(.caption.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(qldaItems.enumerated()), id: \.element.evidenceVersion) { idx, item in
                                let isSel = item.evidenceVersion == activeQldaItem?.evidenceVersion
                                Button {
                                    viewModel.selectSalaryAdvanceEvidenceVersion(item.evidenceVersion)
                                } label: {
                                    Text("Ảnh #\(idx + 1)")
                                        .font(.caption2.weight(isSel ? .bold : .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(isSel ? theme.primaryLight : Color(hex: 0xF8FAFC))
                                        .foregroundColor(isSel ? theme.primary : SemanticColors.textSecondary)
                                        .cornerRadius(6)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6)
                                                .stroke(isSel ? theme.primary : SemanticColors.borderSubtle, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if let activeQldaItem {
                        AuthenticatedRemoteImageView(
                            path: activeQldaItem.previewUrl,
                            maxHeight: 230,
                            contentMode: .fit,
                            previewTitle: "Ảnh QLDA gửi cho NLĐ · Ảnh #\(activeQldaIndex)"
                        )
                        Text("QLDA gửi cho NLĐ: \(activeQldaItem.uploadedByDisplayName) · \(SalaryAdvanceContract.formatDateTimeVi(activeQldaItem.uploadedAt))")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textSecondary)
                        if let note = activeQldaItem.captionNote, !note.isEmpty {
                            Text("Ghi chú ảnh: \(note)")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textPrimary)
                        }
                    }
                } else {
                    if isBankTransfer && !accountantBills.isEmpty {
                        Text("QLDA chưa gửi ảnh chuyển tiền cho NLĐ. Kế toán chi tiền đã đính kèm \(accountantBills.count) bill ở mục Chứng từ Kế toán chi tiền phía trên (nếu KT chuyển thẳng cho NLĐ thì đối chiếu trực tiếp bill đó).")
                            .font(.caption)
                            .foregroundColor(SemanticColors.infoText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.infoBg)
                            .cornerRadius(8)
                    } else {
                        Text(
                            isBankTransfer
                                ? "QLDA chưa gửi ảnh chuyển tiền cho NLĐ."
                                : "Chưa có ảnh QLDA giao tiền mặt cho NLĐ."
                        )
                        .font(.caption)
                        .foregroundColor(SemanticColors.textSecondary)
                    }
                }

                // Hide duplicate upload panel for Disbursing Accountant on already-disbursed requests (PR #155)
                if req.allowedActions.canUploadEvidence && !viewer.hideRedundantDisburserUploadForm {
                    Divider()
                    let uploadTitle = isBankTransfer
                        ? "Tải ảnh Bill / chứng từ chuyển khoản (tùy chọn · tối đa \(SalaryAdvanceContract.evidenceMaxPhotosPerBatch) ảnh)"
                        : "Tải ảnh giao tiền mặt (tối đa \(SalaryAdvanceContract.evidenceMaxPhotosPerBatch) ảnh/lần gửi)"
                    Text(uploadTitle)
                        .font(.caption.weight(.bold))
                        .foregroundColor(theme.primary)

                    if let progressText = viewModel.salaryAdvanceEvidenceUploadProgress, !progressText.isEmpty {
                        HStack(spacing: 6) {
                            ProgressView().scaleEffect(0.75)
                            Text(progressText)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.primary)
                        }
                        .padding(.vertical, 2)
                    }

                    if let evErr = viewModel.salaryAdvanceEvidenceError, !evErr.isEmpty {
                        Text(evErr)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                    }

                    TextField(
                        "Ghi chú kèm ảnh (tùy chọn)...",
                        text: Binding(
                            get: { viewModel.salaryAdvanceEvidenceCaptionDraft },
                            set: { viewModel.updateSalaryAdvanceEvidenceCaptionDraft($0) }
                        )
                    )
                    .focused($focusedField, equals: .evidenceCaption)
                    .font(.subheadline)
                    .padding(10)
                    .background(Color(hex: 0xF8FAFC))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                    )
                    .id(FocusedField.evidenceCaption)

                    HStack(spacing: 8) {
                        Button {
                            KeyboardDismissal.dismiss()
                            showEvidenceCamera = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "camera.fill")
                                Text("Chụp ảnh")
                            }
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(theme.primary)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceEvidenceUploading)

                        PhotosPicker(
                            selection: $evidencePhotoItems,
                            maxSelectionCount: SalaryAdvanceContract.evidenceMaxPhotosPerBatch,
                            matching: .images
                        ) {
                            HStack(spacing: 5) {
                                if viewModel.salaryAdvanceEvidenceUploading {
                                    ProgressView().scaleEffect(0.8)
                                } else {
                                    Image(systemName: "photo.on.rectangle.angled")
                                }
                                Text("Chọn ảnh (nhiều ảnh)")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(hex: 0xEBF3FB))
                            .foregroundColor(Color(hex: 0x1E6BB8))
                            .cornerRadius(8)
                        }
                        .disabled(viewModel.salaryAdvanceEvidenceUploading)
                        .onChange(of: evidencePhotoItems) { newItems in
                            guard !newItems.isEmpty else { return }
                            let picked = Array(newItems.prefix(SalaryAdvanceContract.evidenceMaxPhotosPerBatch))
                            Task {
                                var payloads: [(data: Data, fileName: String)] = []
                                let stamp = Int(Date().timeIntervalSince1970)
                                for (idx, item) in picked.enumerated() {
                                    if let data = try? await item.loadTransferable(type: Data.self) {
                                        let fmt = Self.detectImageMimeAndExtension(from: data)
                                        payloads.append((data: data, fileName: "chung-tu-\(stamp)-\(idx + 1).\(fmt.ext)"))
                                    }
                                }
                                if !payloads.isEmpty {
                                    await viewModel.uploadSalaryAdvanceEvidenceBatch(payloads)
                                }
                                evidencePhotoItems = []
                            }
                        }
                    }
                }

                if req.allowedActions.canReviewEvidence {
                    Divider()
                    Text("Đối chiếu chứng từ (Kế toán dự án)")
                        .font(.caption.weight(.bold))
                        .foregroundColor(theme.primary)

                    if !(req.allowedActions.canUploadEvidence && !viewer.hideRedundantDisburserUploadForm),
                       let evErr = viewModel.salaryAdvanceEvidenceError,
                       !evErr.isEmpty {
                        Text(evErr)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                    }

                    TextField(
                        "Ghi chú đối chiếu (tùy chọn, tối đa 1.000 ký tự)...",
                        text: Binding(
                            get: { evidenceReviewNoteDraft },
                            set: { evidenceReviewNoteDraft = String($0.prefix(1000)) }
                        ),
                        axis: .vertical
                    )
                    .lineLimit(2...4)
                    .focused($focusedField, equals: .evidenceReviewNote)
                    .font(.subheadline)
                    .padding(10)
                    .background(Color(hex: 0xF8FAFC))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                    )
                    .id(FocusedField.evidenceReviewNote)

                    HStack(spacing: 8) {
                        Button {
                            KeyboardDismissal.dismiss()
                            let noteToSend = evidenceReviewNoteDraft
                            Task {
                                let ok = await viewModel.submitSalaryAdvanceEvidenceReview(
                                    decision: "REVIEWED",
                                    note: noteToSend
                                )
                                if ok {
                                    evidenceReviewNoteDraft = ""
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if viewModel.salaryAdvanceEvidenceReviewSubmitting {
                                    ProgressView().tint(.white).scaleEffect(0.8)
                                } else {
                                    Image(systemName: "checkmark.seal.fill")
                                }
                                Text("Xác nhận đã đối chiếu")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(SemanticColors.successText)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceEvidenceReviewSubmitting || viewModel.salaryAdvanceEvidenceUploading)
                        .accessibilityIdentifier("salary_advance_evidence_review_approve_button")

                        Button {
                            KeyboardDismissal.dismiss()
                            let trimmedNote = evidenceReviewNoteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            Task {
                                let ok = await viewModel.submitSalaryAdvanceEvidenceReview(
                                    decision: "RETAKE_REQUIRED",
                                    note: trimmedNote.isEmpty ? nil : trimmedNote
                                )
                                if ok {
                                    evidenceReviewNoteDraft = ""
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                Text("Yêu cầu chụp lại")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(SemanticColors.warningBg)
                            .foregroundColor(SemanticColors.warningText)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(SemanticColors.warningBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.salaryAdvanceEvidenceReviewSubmitting || viewModel.salaryAdvanceEvidenceUploading)
                        .accessibilityIdentifier("salary_advance_evidence_review_retake_button")
                    }
                }
            }
            .padding(14)
            .background(Color.white)
            .cornerRadius(12)
        }
    }

    @ViewBuilder
    private func requestDetailEventsAndMessagesCard(detail: SalaryAdvanceRequestDetail, theme: MiniBiThemePalette) -> some View {
        let req = detail.request
        VStack(alignment: .leading, spacing: 10) {
            Text("Luồng trao đổi & Nhật ký xử lý (\(detail.events.count))")
                .font(.subheadline.weight(.bold))
                .foregroundColor(SemanticColors.textPrimary)

            if req.allowedActions.canPostMessage {
                VStack(alignment: .leading, spacing: 8) {
                    TextField(
                        "Nhập nội dung trao đổi với Kế toán dự án...",
                        text: Binding(
                            get: { viewModel.salaryAdvanceMessageDraft },
                            set: { viewModel.updateSalaryAdvanceMessageDraft($0) }
                        ),
                        axis: .vertical
                    )
                    .focused($focusedField, equals: .messageDraft)
                    .lineLimit(2...4)
                    .font(.subheadline)
                    .padding(10)
                    .background(Color(hex: 0xF8FAFC))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 1)
                    )
                    .id(FocusedField.messageDraft)

                    Button {
                        KeyboardDismissal.dismiss()
                        Task { await viewModel.postSalaryAdvanceMessage() }
                    } label: {
                        HStack(spacing: 6) {
                            if viewModel.salaryAdvanceMessageSubmitting {
                                ProgressView().tint(.white).scaleEffect(0.8)
                            }
                            Text(viewModel.salaryAdvanceMessageSubmitting ? "Đang gửi..." : "Gửi tin nhắn trao đổi")
                                .font(.caption.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(theme.primary)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.salaryAdvanceMessageSubmitting)
                }
                Divider()
            }

            if detail.events.isEmpty {
                Text("Chưa có sự kiện xử lý nào.")
                    .font(.caption)
                    .foregroundColor(SemanticColors.textSecondary)
            } else {
                ForEach(detail.events) { ev in
                    let isSuccessEv = SalaryAdvanceContract.eventTypeIsSuccessTone(ev.eventType)
                    let actorName = SalaryAdvanceContract.resolveActorDisplayName(
                        displayName: ev.actorDisplayName,
                        username: ev.actorUsername,
                        fallback: "Hệ thống"
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\(ev.eventSeq). \(SalaryAdvanceContract.eventTypeLabel(ev.eventType))")
                                .font(.caption.weight(.bold))
                                .foregroundColor(isSuccessEv ? SemanticColors.successText : SemanticColors.textPrimary)
                            Spacer()
                            Text(SalaryAdvanceContract.formatDateTimeVi(ev.createdAt))
                                .font(.caption2)
                                .foregroundColor(SemanticColors.textMuted)
                        }
                        Text("\(actorName) (\(SalaryAdvanceContract.actorRoleLabel(ev.actorRoleContext)))")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textSecondary)
                        if let msg = ev.messageText, !msg.isEmpty {
                            Text(msg)
                                .font(.caption)
                                .foregroundColor(SemanticColors.textPrimary)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white)
                                .cornerRadius(6)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xF8FAFC))
                    .cornerRadius(8)
                }
            }
        }
        .padding(14)
        .background(Color.white)
        .cornerRadius(12)
    }

    private func requestStateTone(_ state: String) -> (bg: Color, fg: Color) {
        switch state.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "APPROVED":
            return (SemanticColors.successBg, SemanticColors.successText)
        case "NEED_INFO":
            return (SemanticColors.warningBg, SemanticColors.warningText)
        case "REJECTED", "WITHDRAWN":
            return (SemanticColors.dangerBg, SemanticColors.dangerText)
        default:
            return (SemanticColors.infoBg, SemanticColors.infoText)
        }
    }

    private func evidenceStateTone(_ state: String) -> (bg: Color, fg: Color) {
        switch state.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "CONFIRMED":
            return (SemanticColors.successBg, SemanticColors.successText)
        case "NEEDS_REUPLOAD":
            return (SemanticColors.dangerBg, SemanticColors.dangerText)
        default:
            return (SemanticColors.warningBg, SemanticColors.warningText)
        }
    }
}

// MARK: - Salary Advance Worker History Sheet (PM Modal)

struct SalaryAdvanceWorkerHistorySheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var expandedEvidenceRequestIds: Set<String> = []

    private let periodModes: [(String, String)] = [
        (SalaryAdvanceContract.periodModeLast30Days, "30 ngày gần nhất"),
        (SalaryAdvanceContract.periodModeCurrentMonth, "Tháng này"),
        (SalaryAdvanceContract.periodModeMonth, "Chọn tháng"),
        (SalaryAdvanceContract.periodModeAll, "Toàn bộ"),
        (SalaryAdvanceContract.periodModeCustomRange, "Khoảng ngày"),
    ]

    var body: some View {
        let theme = viewModel.selectedTheme
        let worker = viewModel.selectedSalaryAdvanceWorker
        let resolvedName: String = {
            if let w = worker, !w.displayName.isEmpty { return w.displayName }
            if let r = viewModel.salaryAdvanceHistoryResponse, !r.workerDisplayName.isEmpty { return r.workerDisplayName }
            if let d = viewModel.salaryAdvanceActiveDetail, !d.request.workerDisplayName.isEmpty { return d.request.workerDisplayName }
            return ""
        }()
        let resolvedCode: String = {
            if let w = worker, !w.employeeCode.isEmpty { return w.employeeCode }
            if let r = viewModel.salaryAdvanceHistoryResponse, !r.workerEmployeeCode.isEmpty { return r.workerEmployeeCode }
            if let d = viewModel.salaryAdvanceActiveDetail, !d.request.workerEmployeeCode.isEmpty { return d.request.workerEmployeeCode }
            return ""
        }()

        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !resolvedName.isEmpty || !resolvedCode.isEmpty {
                            Text("NLĐ: \(resolvedName)\(resolvedCode.isEmpty ? "" : " (\(resolvedCode))")")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(SemanticColors.textPrimary)
                        }

                        // Period Filter Chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(periodModes, id: \.0) { mode, label in
                                    let selected = viewModel.salaryAdvanceHistoryPeriodMode == mode
                                    Button {
                                        KeyboardDismissal.dismiss()
                                        Task { await viewModel.selectSalaryAdvanceHistoryPeriodMode(mode) }
                                    } label: {
                                        Text(label)
                                            .font(.caption.weight(selected ? .bold : .medium))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(selected ? theme.primary : Color(hex: 0xF1F5F9))
                                            .foregroundColor(selected ? .white : SemanticColors.textPrimary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if viewModel.salaryAdvanceHistoryPeriodMode == SalaryAdvanceContract.periodModeMonth {
                            HStack(spacing: 8) {
                                TextField("YYYY-MM (VD: 2026-10)", text: $viewModel.salaryAdvanceHistoryMonth)
                                    .font(.caption)
                                    .padding(9)
                                    .background(Color.white)
                                    .cornerRadius(8)
                                Button("Áp dụng") {
                                    KeyboardDismissal.dismiss()
                                    Task {
                                        await viewModel.selectSalaryAdvanceHistoryPeriodMode(
                                            SalaryAdvanceContract.periodModeMonth,
                                            month: viewModel.salaryAdvanceHistoryMonth
                                        )
                                    }
                                }
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(theme.primary)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                            }
                        }

                        if viewModel.salaryAdvanceHistoryPeriodMode == SalaryAdvanceContract.periodModeCustomRange {
                            HStack(spacing: 8) {
                                TextField("Từ DD/MM/YYYY", text: $viewModel.salaryAdvanceHistoryFromDate)
                                    .font(.caption)
                                    .padding(9)
                                    .background(Color.white)
                                    .cornerRadius(8)
                                TextField("Đến DD/MM/YYYY", text: $viewModel.salaryAdvanceHistoryToDate)
                                    .font(.caption)
                                    .padding(9)
                                    .background(Color.white)
                                    .cornerRadius(8)
                                Button("Lọc") {
                                    KeyboardDismissal.dismiss()
                                    Task {
                                        await viewModel.applySalaryAdvanceHistoryCustomRange(
                                            fromDate: viewModel.salaryAdvanceHistoryFromDate,
                                            toDate: viewModel.salaryAdvanceHistoryToDate
                                        )
                                    }
                                }
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(theme.primary)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                            }
                        }

                        if let err = viewModel.salaryAdvanceHistoryError, !err.isEmpty {
                            Text(err)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SemanticColors.dangerText)
                        }

                        if let summary = viewModel.salaryAdvanceHistoryResponse {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Tổng số lần: \(summary.totalCount) lần")
                                        .font(.caption.weight(.bold))
                                    Spacer()
                                    Text("Tổng tiền: \(SalaryAdvanceContract.formatVndAmount(summary.totalAmountVnd))")
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(theme.primary)
                                }
                                Text(SalaryAdvanceContract.historyQualifyingRuleDescription(summary.qualifyingRule))
                                    .font(.caption2)
                                    .foregroundColor(SemanticColors.textMuted)
                            }
                            .padding(12)
                            .background(Color.white)
                            .cornerRadius(10)
                        }

                        if viewModel.salaryAdvanceHistoryLoading {
                            HStack {
                                Spacer()
                                ProgressView("Đang tải lịch sử ứng lương...")
                                    .padding(.vertical, 24)
                                Spacer()
                            }
                        } else if viewModel.salaryAdvanceHistoryItems.isEmpty {
                            Text("Chưa có lịch sử ứng lương trong kỳ đã chọn.")
                                .font(.caption)
                                .foregroundColor(SemanticColors.textSecondary)
                                .padding(.vertical, 20)
                        } else {
                            ForEach(viewModel.salaryAdvanceHistoryItems) { item in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(item.requestId.isEmpty ? "Đề nghị ứng" : item.requestId)
                                            .font(.caption.weight(.bold))
                                        Spacer()
                                        Text("\(SalaryAdvanceContract.requestStateShortLabel(item.requestState)) · \(SalaryAdvanceContract.evidenceReviewStateShortLabel(item.evidenceReviewState))")
                                            .font(.caption2.weight(.bold))
                                            .foregroundColor(theme.primary)
                                    }
                                    Text("Số tiền: \(SalaryAdvanceContract.formatVndAmount(item.requestedAmountVnd)) · \(SalaryAdvanceContract.paymentMethodLabel(item.paymentMethod))")
                                        .font(.caption.weight(.semibold))
                                    Text("Dự án: \(item.projectDisplayName) · Ngày gửi: \(WorkReportsContract.formatIsoDateTimeVi(item.createdAt))")
                                        .font(.caption2)
                                        .foregroundColor(SemanticColors.textSecondary)
                                    if let content = item.initialContent, !content.isEmpty {
                                        Text("Nội dung: \(content)")
                                            .font(.caption2)
                                            .foregroundColor(SemanticColors.textMuted)
                                    }
                                    if let evVer = item.currentEvidenceVersion, evVer >= 1, !item.requestId.isEmpty {
                                        let isExpanded = expandedEvidenceRequestIds.contains(item.requestId)
                                        Button {
                                            HapticsManager.selection()
                                            if isExpanded {
                                                expandedEvidenceRequestIds.remove(item.requestId)
                                            } else {
                                                expandedEvidenceRequestIds.insert(item.requestId)
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: isExpanded ? "eye.slash.fill" : "photo.fill")
                                                Text(isExpanded ? "Ẩn ảnh chứng từ (v\(evVer))" : "Xem ảnh chứng từ đối chiếu (v\(evVer))")
                                            }
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(theme.primaryLight)
                                            .foregroundColor(theme.primary)
                                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        }
                                        .buttonStyle(.plain)

                                        if isExpanded {
                                            AuthenticatedRemoteImageView(
                                                path: SalaryAdvanceContract.buildEvidencePhotoPreviewPath(
                                                    requestId: item.requestId,
                                                    evidenceVersion: evVer
                                                ),
                                                maxHeight: 220,
                                                contentMode: .fit,
                                                previewTitle: "Chứng từ đợt ứng trước (v\(evVer))"
                                            )
                                        }
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white)
                                .cornerRadius(10)
                            }

                            if viewModel.salaryAdvanceHistoryHasMore {
                                Button {
                                    Task { await viewModel.loadMoreSalaryAdvanceWorkerHistory() }
                                } label: {
                                    HStack {
                                        if viewModel.salaryAdvanceHistoryLoadingMore {
                                            ProgressView().scaleEffect(0.8)
                                        }
                                        Text("Tải thêm lịch sử")
                                            .font(.caption.weight(.bold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.white)
                                    .foregroundColor(theme.primary)
                                    .cornerRadius(8)
                                }
                                .buttonStyle(.plain)
                                .disabled(viewModel.salaryAdvanceHistoryLoadingMore)
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .background(theme.background)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Lịch sử ứng lương")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        viewModel.closeSalaryAdvanceWorkerHistory()
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - iOS Share Sheet Helper

public struct ActivityShareSheet: UIViewControllerRepresentable {
    public let activityItems: [Any]

    public init(activityItems: [Any]) {
        self.activityItems = activityItems
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
