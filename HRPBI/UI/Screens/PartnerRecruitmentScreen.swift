import SwiftUI

// MARK: - Partner Recruitment Screen (Vendor only)
// GET /api/partner/recruitment/summary?from_date=YYYY-MM-DD&to_date=YYYY-MM-DD&group_by=month

private struct RecruitmentSummary {
    let vendorId: String
    let vendorName: String
    let totalWorkers: Int
    let onCount: Int
    let offCount: Int
    let unconfirmedCount: Int
    let byProject: [ProjectBucket]
    let byPeriod: [PeriodBucket]
    let availableProjects: [AvailableProject]

    struct ProjectBucket: Identifiable {
        let id: String
        let name: String
        let total: Int
        let on: Int
        let off: Int
        let unconfirmed: Int
    }

    struct PeriodBucket: Identifiable {
        let id: String  // period_key
        let total: Int
        let on: Int
        let off: Int
        let unconfirmed: Int
    }

    struct AvailableProject: Identifiable, Hashable {
        let id: String
        let name: String
        let workerCount: Int
    }
}

struct PartnerRecruitmentScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel

    @State private var summary: RecruitmentSummary? = nil
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var selectedProjectId: String = ""
    @State private var fromDate: Date = Calendar.current.date(byAdding: .month, value: -3, to: Date()) ?? Date()
    @State private var toDate: Date = Date()

    var body: some View {
        let theme = viewModel.selectedTheme
        VStack(spacing: 0) {
            // Compact section title strip below fixed HRPartner Top Bar
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(theme.primary)

                Text("Tuyển dụng theo dự án")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                if let s = summary {
                    Text("\(s.totalWorkers) NLĐ")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(theme.primaryLight)
                        .foregroundColor(theme.primary)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white)

            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.65))
                .frame(height: 0.5)

            List {
                // ── Date range filter ──────────────────────────────
                Section("Lọc thời gian") {
                    DatePicker("Từ ngày", selection: $fromDate, displayedComponents: .date)
                        .onChange(of: fromDate) { _ in Task { await loadSummary() } }
                    DatePicker("Đến ngày", selection: $toDate, displayedComponents: .date)
                        .onChange(of: toDate) { _ in Task { await loadSummary() } }
                }

                if isLoading {
                    Section { HStack { Spacer(); ProgressView(); Spacer() } }
                } else if let err = errorMessage {
                    Section {
                        Text(err).foregroundColor(SemanticColors.dangerText).font(.caption)
                        Button("Thử lại") { Task { await loadSummary() } }
                    }
                } else if let s = summary {
                    // Project filter
                    if !s.availableProjects.isEmpty {
                        Section("Lọc dự án") {
                            Picker("Dự án", selection: $selectedProjectId) {
                                Text("Tất cả").tag("")
                                ForEach(s.availableProjects) { proj in
                                    Text("\(proj.name) (\(proj.workerCount))").tag(proj.id)
                                }
                            }
                            .onChange(of: selectedProjectId) { _ in Task { await loadSummary() } }
                        }
                    }

                    // Overview totals
                    Section("Tổng quan") {
                        HStack {
                            statBlock("Tổng NLĐ", value: s.totalWorkers, color: .primary)
                            Spacer()
                            statBlock("Đang làm", value: s.onCount, color: .green)
                            Spacer()
                            statBlock("Đã nghỉ", value: s.offCount, color: SemanticColors.dangerText)
                            Spacer()
                            statBlock("Chưa xác nhận", value: s.unconfirmedCount, color: .orange)
                        }
                        .padding(.vertical, 4)
                    }

                    // By project
                    if !s.byProject.isEmpty {
                        Section("Theo dự án") {
                            ForEach(s.byProject) { bucket in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(bucket.name).font(.subheadline.weight(.semibold))
                                    HStack(spacing: 12) {
                                        Label("\(bucket.total)", systemImage: "person.3")
                                        Label("\(bucket.on)", systemImage: "checkmark.circle")
                                            .foregroundColor(.green)
                                        Label("\(bucket.off)", systemImage: "xmark.circle")
                                            .foregroundColor(SemanticColors.dangerText)
                                        Label("\(bucket.unconfirmed)", systemImage: "questionmark.circle")
                                            .foregroundColor(.orange)
                                    }
                                    .font(.caption)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    // By period
                    if !s.byPeriod.isEmpty {
                        Section("Theo tháng") {
                            ForEach(s.byPeriod) { bucket in
                                HStack {
                                    Text(bucket.id).font(.subheadline)
                                    Spacer()
                                    Text("\(bucket.total) NLĐ").font(.caption.weight(.semibold))
                                    Text("·").foregroundColor(SemanticColors.textMuted)
                                    Text("\(bucket.on)✓").foregroundColor(.green).font(.caption)
                                }
                            }
                        }
                    }
                }
            }
            .refreshable { await loadSummary() }
        }
        .navigationBarHidden(true)
        .task { await loadSummary() }
    }

    @ViewBuilder
    private func statBlock(_ label: String, value: Int, color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.title3.weight(.bold))
                .foregroundColor(color)
            Text(label)
                .font(.caption2)
                .foregroundColor(SemanticColors.textMuted)
                .multilineTextAlignment(.center)
        }
    }

    private func loadSummary() async {
        isLoading = true
        errorMessage = nil
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withFullDate]
        var path = "/api/partner/recruitment/summary?from_date=\(fmt.string(from: fromDate))&to_date=\(fmt.string(from: toDate))&group_by=month"
        if !selectedProjectId.isEmpty {
            path += "&project_id=\(selectedProjectId)"
        }
        let response = await viewModel.repository.httpClient.request(method: "GET", path: path)
        isLoading = false
        guard response.isSuccess, let root = response.jsonObject,
              let s = root["summary"] as? [String: Any] else {
            if response.statusCode == 404 {
                summary = nil; return
            }
            errorMessage = response.errorMessage ?? "Lỗi tải dữ liệu"
            return
        }
        let byProject: [RecruitmentSummary.ProjectBucket] = (s["by_project"] as? [[String: Any]] ?? []).map {
            RecruitmentSummary.ProjectBucket(
                id: $0["project_id"] as? String ?? UUID().uuidString,
                name: $0["project_name"] as? String ?? "",
                total: $0["total_workers"] as? Int ?? 0,
                on: $0["on_count"] as? Int ?? 0,
                off: $0["off_count"] as? Int ?? 0,
                unconfirmed: $0["unconfirmed_count"] as? Int ?? 0
            )
        }
        let byPeriod: [RecruitmentSummary.PeriodBucket] = (s["by_period"] as? [[String: Any]] ?? []).map {
            RecruitmentSummary.PeriodBucket(
                id: $0["period_key"] as? String ?? "",
                total: $0["total_workers"] as? Int ?? 0,
                on: $0["on_count"] as? Int ?? 0,
                off: $0["off_count"] as? Int ?? 0,
                unconfirmed: $0["unconfirmed_count"] as? Int ?? 0
            )
        }
        let availableProjects: [RecruitmentSummary.AvailableProject] = (s["available_projects"] as? [[String: Any]] ?? []).map {
            RecruitmentSummary.AvailableProject(
                id: $0["project_id"] as? String ?? UUID().uuidString,
                name: $0["project_name"] as? String ?? "",
                workerCount: $0["worker_count"] as? Int ?? 0
            )
        }
        summary = RecruitmentSummary(
            vendorId: s["vendor_id"] as? String ?? "",
            vendorName: s["vendor_name"] as? String ?? "",
            totalWorkers: s["total_workers"] as? Int ?? 0,
            onCount: s["on_count"] as? Int ?? 0,
            offCount: s["off_count"] as? Int ?? 0,
            unconfirmedCount: s["unconfirmed_count"] as? Int ?? 0,
            byProject: byProject,
            byPeriod: byPeriod,
            availableProjects: availableProjects
        )
    }
}
