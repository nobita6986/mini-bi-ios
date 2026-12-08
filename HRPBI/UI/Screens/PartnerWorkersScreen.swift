import SwiftUI

// MARK: - Partner Workers Screen (Vendor only)
// GET /api/partner/workers?page=1&page_size=20&search=&project_id=

private struct PartnerWorkerItem: Identifiable {
    let id: String       // entry_id
    let fullName: String
    let employeeCode: String
    let projectId: String
    let projectName: String
    let firstWorkDate: String
    let employmentStatus: String  // "ON" | "OFF" | "UNCONFIRMED"

    var displayName: String {
        fullName.isEmpty ? employeeCode : fullName
    }

    var statusStyle: HrpStatusBadgeStyle {
        HrpWorkerStatusStyle.employment(employmentStatus)
    }
}

private struct PartnerProject: Identifiable, Hashable {
    let id: String
    let name: String
}

struct PartnerWorkersScreen: View {
    @ObservedObject var viewModel: MiniBiViewModel

    @State private var workers: [PartnerWorkerItem] = []
    @State private var availableProjects: [PartnerProject] = []
    @State private var searchQuery = ""
    @State private var selectedProjectId = ""
    @State private var page = 1
    @State private var totalCount = 0
    @State private var hasMore = false
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String? = nil

    private let pageSize = 20

    var body: some View {
        let theme = viewModel.selectedTheme
        VStack(spacing: 0) {
            // Compact header/count strip below fixed HRPartner Top Bar
            HStack(spacing: 8) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(theme.primary)

                Text("Danh sách NLĐ")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(SemanticColors.textPrimary)
                    .lineLimit(1)

                if !isLoading || totalCount > 0 {
                    Text("\(totalCount)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(totalCount > 0 ? theme.primaryLight : SemanticColors.surfaceMuted)
                        .foregroundColor(totalCount > 0 ? theme.primary : SemanticColors.textMuted)
                        .clipShape(Capsule())
                        .accessibilityIdentifier("partner_workers_count_badge")
                }

                Spacer()

                if isLoading && !workers.isEmpty {
                    ProgressView()
                        .scaleEffect(0.75)
                        .tint(theme.primary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white)

            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.65))
                .frame(height: 0.5)

            List {
                // ── Filters ────────────────────────────────────────
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(SemanticColors.textMuted)
                        TextField("Tìm theo tên hoặc mã NV", text: $searchQuery)
                            .submitLabel(.search)
                            .onSubmit { Task { await reload() } }
                        if !searchQuery.isEmpty {
                            Button {
                                HapticsManager.selection()
                                searchQuery = ""
                                Task { await reload() }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(SemanticColors.textMuted)
                                    .frame(minWidth: 32, minHeight: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Xóa tìm kiếm")
                            .accessibilityIdentifier("partner_workers_clear_search_button")
                        }
                    }
                    if !availableProjects.isEmpty {
                        Picker("Dự án", selection: $selectedProjectId) {
                            Text("Tất cả dự án").tag("")
                            ForEach(availableProjects) { proj in
                                Text(proj.name).tag(proj.id)
                            }
                        }
                        .onChange(of: selectedProjectId) { _ in Task { await reload() } }
                    }
                }

                // ── Results ────────────────────────────────────────
                if isLoading && workers.isEmpty {
                    Section { HStack { Spacer(); ProgressView(); Spacer() } }
                } else if let err = errorMessage {
                    Section {
                        Text(err).foregroundColor(SemanticColors.dangerText).font(.caption)
                        Button("Thử lại") { Task { await reload() } }
                    }
                } else {
                    if !workers.isEmpty {
                        Section("NLĐ (\(totalCount))") {
                            ForEach(workers) { worker in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(worker.displayName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(SemanticColors.textPrimary)
                                        Spacer()
                                        let badge = worker.statusStyle
                                        Text(badge.label)
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(badge.textColor)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(badge.backgroundColor)
                                            .clipShape(Capsule())
                                            .overlay(
                                                Capsule()
                                                    .stroke(badge.borderColor, lineWidth: 0.75)
                                            )
                                    }
                                    HStack(spacing: 8) {
                                        if !worker.employeeCode.isEmpty {
                                            Text(worker.employeeCode).font(.caption).foregroundColor(SemanticColors.textMuted)
                                        }
                                        if !worker.projectName.isEmpty {
                                            Text("·").foregroundColor(SemanticColors.textMuted)
                                            Text(worker.projectName).font(.caption).foregroundColor(SemanticColors.textMuted)
                                        }
                                    }
                                    if !worker.firstWorkDate.isEmpty {
                                        Text("Vào làm: \(HrpDateFormatting.isoToDisplay(worker.firstWorkDate, placeholder: "—"))")
                                            .font(.caption2)
                                            .monospacedDigit()
                                            .foregroundColor(SemanticColors.textMuted)
                                    }
                                }
                                .padding(.vertical, 2)
                            }

                            if hasMore {
                                Button {
                                    Task { await loadMore() }
                                } label: {
                                    HStack {
                                        Spacer()
                                        if isLoadingMore {
                                            ProgressView()
                                        } else {
                                            Text("Tải thêm...").foregroundColor(theme.primary).font(.subheadline)
                                        }
                                        Spacer()
                                    }
                                }
                                .disabled(isLoadingMore)
                            }
                        }
                    } else if !isLoading {
                        Section {
                            Text("Không tìm thấy NLĐ nào").foregroundColor(SemanticColors.textMuted)
                        }
                    }
                }
            }
            .refreshable { await reload() }
        }
        .navigationBarHidden(true)
        .task { await reload() }
    }

    // MARK: - Load
    private func reload() async {
        page = 1
        workers = []
        hasMore = false
        isLoading = true
        errorMessage = nil
        await fetchWorkers(page: 1)
        isLoading = false
    }

    private func loadMore() async {
        guard hasMore, !isLoadingMore else { return }
        isLoadingMore = true
        let nextPage = page + 1
        await fetchWorkers(page: nextPage)
        isLoadingMore = false
    }

    private func fetchWorkers(page targetPage: Int) async {
        var path = "/api/partner/workers?page=\(targetPage)&page_size=\(pageSize)"
        let trimmedSearch = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSearch.isEmpty {
            path += "&search=\(trimmedSearch.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmedSearch)"
        }
        if !selectedProjectId.isEmpty {
            path += "&project_id=\(selectedProjectId)"
        }
        let response = await viewModel.repository.httpClient.request(method: "GET", path: path)
        guard response.isSuccess, let root = response.jsonObject,
              let workerObj = root["workers"] as? [String: Any] else {
            if response.statusCode != 404 {
                errorMessage = response.errorMessage ?? "Lỗi tải danh sách NLĐ"
            }
            return
        }
        let items = (workerObj["items"] as? [[String: Any]] ?? []).map { d -> PartnerWorkerItem in
            PartnerWorkerItem(
                id: d["entry_id"] as? String ?? UUID().uuidString,
                fullName: d["full_name"] as? String ?? "",
                employeeCode: d["employee_code"] as? String ?? "",
                projectId: d["project_id"] as? String ?? "",
                projectName: d["project_name"] as? String ?? "",
                firstWorkDate: d["first_work_date"] as? String ?? "",
                employmentStatus: d["employment_status"] as? String ?? ""
            )
        }
        // Parse available_projects from first load
        if targetPage == 1 {
            let projs = (workerObj["available_projects"] as? [[String: Any]] ?? []).map {
                PartnerProject(id: $0["project_id"] as? String ?? "", name: $0["project_name"] as? String ?? "")
            }
            if !projs.isEmpty { availableProjects = projs }
        }
        totalCount = workerObj["total"] as? Int ?? 0
        let loadedPage = workerObj["page"] as? Int ?? targetPage
        let loadedSize = items.count
        if targetPage == 1 {
            workers = items
        } else {
            workers.append(contentsOf: items)
        }
        page = loadedPage
        hasMore = (workers.count < totalCount) && loadedSize == pageSize
    }
}
