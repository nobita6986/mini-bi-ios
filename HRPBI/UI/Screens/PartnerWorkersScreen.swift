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

    var statusLabel: String {
        switch employmentStatus {
        case "ON": return "Đang làm"
        case "OFF": return "Đã nghỉ"
        default: return "Chưa xác nhận"
        }
    }

    var statusColor: Color {
        switch employmentStatus {
        case "ON": return .green
        case "OFF": return SemanticColors.dangerText
        default: return .orange
        }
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
        List {
            // ── Filters ────────────────────────────────────────
            Section {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(SemanticColors.textMuted)
                    TextField("Tìm theo tên hoặc mã NV", text: $searchQuery)
                        .onSubmit { Task { await reload() } }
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
                                    Text(worker.statusLabel)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(worker.statusColor)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(worker.statusColor.opacity(0.12))
                                        .clipShape(Capsule())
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
                                    Text("Vào làm: \(worker.firstWorkDate)")
                                        .font(.caption2).foregroundColor(SemanticColors.textMuted)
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
        .navigationTitle("Danh sách NLĐ")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchQuery, prompt: "Tìm NLĐ")
        .onSubmit(of: .search) { Task { await reload() } }
        .task { await reload() }
        .refreshable { await reload() }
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
