import SwiftUI

// MARK: - My Assets & Handover Notifications Sheet ("Tài sản của tôi & Thông báo bàn giao" — PR #142 / Migration #386)

private enum MyAssetsSubTab: String, Identifiable, Hashable, CaseIterable {
    case holdings
    case notifications
    var id: String { rawValue }
}

public struct MyAssetsSheet: View {
    @ObservedObject var viewModel: MiniBiViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showHistoricalHoldings: Bool = false

    public init(viewModel: MiniBiViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let theme = viewModel.selectedTheme
        let holdingsData = viewModel.myAssetsHoldingsData
        let unackCount = holdingsData?.summary.unacknowledgedCount
            ?? viewModel.homeSummary?.myAssetsSummary?.unacknowledgedCount
            ?? 0
        let unreadNotifsCount = viewModel.myAssetsNotificationsUnreadCount

        let tabBinding = Binding<MyAssetsSubTab>(
            get: { viewModel.myAssetsSelectedTab == "NOTIFICATIONS" ? .notifications : .holdings },
            set: { next in
                viewModel.myAssetsSelectedTab = next == .notifications ? "NOTIFICATIONS" : "HOLDINGS"
            }
        )

        NavigationStack {
            VStack(spacing: 0) {
                HrpUnderlineTabs(
                    items: MyAssetsSubTab.allCases,
                    selection: tabBinding,
                    title: { tab in
                        switch tab {
                        case .holdings:
                            let activeCount = holdingsData?.summary.activeCount ?? 0
                            return activeCount > 0 ? "Đang giữ (\(activeCount))" : "Tài sản đang giữ"
                        case .notifications:
                            return "Thông báo bàn giao"
                        }
                    },
                    badgeCount: { tab in
                        switch tab {
                        case .holdings:
                            return unackCount > 0 ? unackCount : nil
                        case .notifications:
                            return unreadNotifsCount > 0 ? unreadNotifsCount : nil
                        }
                    },
                    accentColor: theme.primary,
                    scrollable: false,
                    accessibilityIdPrefix: "my_assets_subtab"
                )

                if tabBinding.wrappedValue == .notifications {
                    notificationsTab(theme: theme)
                } else {
                    holdingsTab(theme: theme, data: holdingsData)
                }
            }
            .background(SemanticColors.canvasCalm)
            .navigationTitle("Tài sản của tôi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        HapticsManager.lightImpact()
                        Task { await viewModel.refreshMyAssetsAll() }
                    } label: {
                        if viewModel.myAssetsLoading {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(viewModel.myAssetsLoading)
                }
            }
        }
    }

    // MARK: - Tab 1: Active & Historical Holdings

    @ViewBuilder
    private func holdingsTab(theme: MiniBiThemePalette, data: AssetPersonHoldingsData?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let err = viewModel.myAssetsError, !err.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(SemanticColors.dangerText)
                        Text(err)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.dangerText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.dangerBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if viewModel.myAssetsLoading && data == nil {
                    HStack {
                        Spacer()
                        ProgressView("Đang tải danh sách tài sản của tôi...")
                            .padding(.vertical, 32)
                        Spacer()
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                } else if let data {
                    summaryStripCard(summary: data.summary, theme: theme)

                    let sortedActive = data.activeHoldings.sorted { lhs, rhs in
                        if lhs.isAcknowledged != rhs.isAcknowledged {
                            return !lhs.isAcknowledged
                        }
                        return lhs.assignedAt > rhs.assignedAt
                    }

                    if sortedActive.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "desktopcomputer")
                                .font(.system(size: 28))
                                .foregroundColor(SemanticColors.textMuted)
                            Text("Hiện chưa có tài sản nào đang bàn giao cho bạn.")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(SemanticColors.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .stroke(SemanticColors.cardHairline, lineWidth: 0.75)
                        )
                    } else {
                        ForEach(sortedActive) { holding in
                            holdingCard(holding: holding, isHistorical: false, theme: theme)
                        }
                    }

                    if !data.historicalHoldings.isEmpty {
                        DisclosureGroup(isExpanded: $showHistoricalHoldings) {
                            VStack(spacing: 10) {
                                ForEach(data.historicalHoldings) { item in
                                    holdingCard(holding: item, isHistorical: true, theme: theme)
                                }
                            }
                            .padding(.top, 10)
                        } label: {
                            Text("Lịch sử tài sản đã hoàn trả / thu hồi (\(data.historicalHoldings.count))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SemanticColors.textPrimary)
                        }
                        .padding(14)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .stroke(SemanticColors.cardHairline, lineWidth: 0.75)
                        )
                    }
                } else {
                    Text("Không có dữ liệu tài sản.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 32)
                }
            }
            .padding(14)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.refreshMyAssetsAll()
            }
        }
    }

    @ViewBuilder
    private func summaryStripCard(summary: AssetPersonHoldingsSummary, theme: MiniBiThemePalette) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Đang giữ")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
                Text("\(summary.activeCount)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundColor(SemanticColors.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text("Chờ ký nhận")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
                Text("\(summary.unacknowledgedCount)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundColor(summary.unacknowledgedCount > 0 ? SemanticColors.warningText : SemanticColors.successText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 3) {
                Text("Giá trị ước tính")
                    .font(.caption2)
                    .foregroundColor(SemanticColors.textMuted)
                Text(AssetHoldingsContract.formatEstimatedVnd(summary.totalEstimatedValueVnd))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundColor(theme.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(14)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                .stroke(SemanticColors.cardHairline, lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private func holdingCard(
        holding: AssetPersonHoldingItem,
        isHistorical: Bool,
        theme: MiniBiThemePalette
    ) -> some View {
        let needsAck = !isHistorical && !holding.isAcknowledged
        let isAcknowledging = viewModel.myAssetsAcknowledgingHoldingIds.contains(holding.holdingId)
        let isHighlighted = (viewModel.myAssetsHighlightedHoldingId == holding.holdingId)
            || (viewModel.myAssetsHighlightedAssetId == holding.assetId)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: holding.assetClass.uppercased() == "INTANGIBLE" ? "key.icloud.fill" : "laptopcomputer.and.iphone")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(needsAck ? SemanticColors.warningText : theme.primary)
                    .frame(width: 30, height: 30)
                    .background(needsAck ? SemanticColors.warningBg : theme.primaryLight)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(holding.displayName.isEmpty ? holding.assetCode : holding.displayName)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        if !holding.assetCode.isEmpty {
                            Text(holding.assetCode)
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundColor(theme.primary)
                        }
                        Text("· \(holding.assetClassLabelVi)")
                            .font(.caption2)
                            .foregroundColor(SemanticColors.textSecondary)
                    }
                }

                Spacer(minLength: 4)

                if isHistorical {
                    Text("Đã hoàn trả")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(SemanticColors.chipIdleBg)
                        .foregroundColor(SemanticColors.textSecondary)
                        .clipShape(Capsule())
                } else if needsAck {
                    Text("Chờ ký nhận")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(SemanticColors.warningBg)
                        .foregroundColor(SemanticColors.warningText)
                        .clipShape(Capsule())
                } else {
                    Text("Đã ký nhận")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(SemanticColors.successBg)
                        .foregroundColor(SemanticColors.successText)
                        .clipShape(Capsule())
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                assetMetaRow("Số lượng bàn giao", holding.formattedQuantity)
                if let wh = holding.warehouseName {
                    assetMetaRow("Kho / Đơn vị", wh)
                }
                if let serial = holding.serialOrImei {
                    assetMetaRow("Serial / IMEI", serial)
                }
                if let phone = holding.simPhoneNumber {
                    let simText = holding.simCarrier.map { "\(phone) (\($0))" } ?? phone
                    assetMetaRow("Số SIM", simText)
                }
                if let acc = holding.accountIdentifier {
                    assetMetaRow("Tài khoản / Định danh", acc)
                }
                if let seat = holding.seatOrSubIdentifier {
                    assetMetaRow("Seat / Gói thuê bao", seat)
                }
                if let unitVal = holding.unitEstimatedValueVnd, unitVal > 0 {
                    assetMetaRow("Đơn giá ước tính", AssetHoldingsContract.formatEstimatedVnd(unitVal))
                }
                if !holding.assignedAt.isEmpty {
                    let assignedTime = HrpDateFormatting.isoToDisplayDateTime(holding.assignedAt)
                    let byText = holding.assignedByDisplayName.map { " · bởi \($0)" } ?? ""
                    assetMetaRow("Thời điểm bàn giao", "\(assignedTime)\(byText)")
                }
                if let ackAt = holding.acknowledgedAt, !ackAt.isEmpty {
                    assetMetaRow("Đã xác nhận lúc", HrpDateFormatting.isoToDisplayDateTime(ackAt))
                }
                if let note = holding.handoverNote {
                    assetMetaRow("Ghi chú bàn giao", note)
                }
            }

            if needsAck {
                Button {
                    HapticsManager.success()
                    Task {
                        _ = await viewModel.acknowledgeAssetHolding(holding)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isAcknowledging {
                            ProgressView().tint(.white).scaleEffect(0.85)
                        } else {
                            Image(systemName: "checkmark.seal.fill")
                        }
                        Text(isAcknowledging ? "Đang xác nhận..." : "Xác nhận đã nhận bàn giao")
                            .font(.subheadline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(theme.primary)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(isAcknowledging)
                .accessibilityIdentifier("acknowledge_asset_holding_\(holding.holdingId)")
            }
        }
        .padding(14)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                .stroke(
                    needsAck
                        ? SemanticColors.warningBorder
                        : (isHighlighted ? theme.primary : SemanticColors.cardHairline),
                    lineWidth: (needsAck || isHighlighted) ? 1.3 : 0.75
                )
        )
    }

    @ViewBuilder
    private func assetMetaRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundColor(SemanticColors.textMuted)
            Spacer(minLength: 8)
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundColor(SemanticColors.textPrimary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    // MARK: - Tab 2: Asset Handover Notifications

    @ViewBuilder
    private func notificationsTab(theme: MiniBiThemePalette) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if viewModel.myAssetsNotificationsUnreadCount > 0 {
                    HStack {
                        Text("\(viewModel.myAssetsNotificationsUnreadCount) thông báo chưa đọc")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SemanticColors.textSecondary)
                        Spacer()
                        Button {
                            HapticsManager.selection()
                            Task { await viewModel.markAllAssetNotificationsRead() }
                        } label: {
                            Text("Đánh dấu đã đọc tất cả")
                                .font(.caption.weight(.bold))
                                .foregroundColor(theme.primary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 4)
                }

                if viewModel.myAssetsNotificationsLoading && viewModel.myAssetsNotifications.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Đang tải thông báo bàn giao...")
                            .padding(.vertical, 28)
                        Spacer()
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                } else if viewModel.myAssetsNotifications.isEmpty {
                    Text("Chưa có thông báo bàn giao tài sản nào.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(24)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                } else {
                    ForEach(viewModel.myAssetsNotifications) { item in
                        Button {
                            HapticsManager.selection()
                            Task {
                                if !item.isRead {
                                    await viewModel.markAssetNotificationRead(item.notificationId)
                                }
                                if item.holdingId != nil || item.assetId != nil {
                                    viewModel.myAssetsHighlightedHoldingId = item.holdingId
                                    viewModel.myAssetsHighlightedAssetId = item.assetId
                                    viewModel.myAssetsSelectedTab = "HOLDINGS"
                                }
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Circle()
                                    .fill(item.isRead ? Color.clear : theme.primary)
                                    .frame(width: 8, height: 8)
                                    .padding(.top, 6)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(item.title)
                                            .font(.subheadline.weight(item.isRead ? .medium : .bold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                            .multilineTextAlignment(.leading)
                                        Spacer()
                                        if let code = item.assetCode, !code.isEmpty {
                                            Text(code)
                                                .font(.caption2.weight(.bold).monospacedDigit())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(theme.primaryLight)
                                                .foregroundColor(theme.primary)
                                                .clipShape(Capsule())
                                        }
                                    }

                                    if !item.body.isEmpty {
                                        Text(item.body)
                                            .font(.caption)
                                            .foregroundColor(SemanticColors.textSecondary)
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }

                                    if !item.createdAt.isEmpty {
                                        Text(HrpDateFormatting.isoToDisplayDateTime(item.createdAt))
                                            .font(.caption2)
                                            .foregroundColor(SemanticColors.textMuted)
                                    }
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(item.isRead ? Color.white : SemanticColors.chipSelectedBg.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                    .stroke(item.isRead ? SemanticColors.cardHairline : theme.primary.opacity(0.35), lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
        }
        .refreshable {
            await viewModel.performRefreshable {
                await viewModel.refreshMyAssetsAll()
            }
        }
    }
}
