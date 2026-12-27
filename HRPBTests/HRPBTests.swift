import XCTest
import UIKit
import CoreImage
import PDFKit
import UserNotifications
@testable import HRPBI

final class HRPBTests: XCTestCase {

    override func setUp() {
        super.setUp()
        DirectEntryService.resetCapabilityCache()
        HomeService.resetCapabilityCache()
        CrmService.resetCapabilityCache()
        MockURLProtocol.requestHandler = nil
        MockURLProtocol.resetRecordedUrls()
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        MockURLProtocol.resetRecordedUrls()
        DirectEntryService.resetCapabilityCache()
        HomeService.resetCapabilityCache()
        CrmService.resetCapabilityCache()
        super.tearDown()
    }

    // MARK: - 1. Environment Configuration & URL Normalization Tests

    struct RecordedMockRequest {
        let url: String
        let method: String
        let headers: [String: String]
        let bodyString: String
    }

    final class MockURLProtocol: URLProtocol {
        nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
        nonisolated(unsafe) static var pathDelaySec: [String: TimeInterval] = [:]
        private static let lock = NSLock()
        nonisolated(unsafe) private static var recordedUrlsStorage: [String] = []
        nonisolated(unsafe) private static var recordedRequestsStorage: [RecordedMockRequest] = []

        static func resetRecordedUrls() {
            lock.lock()
            recordedUrlsStorage.removeAll()
            recordedRequestsStorage.removeAll()
            pathDelaySec.removeAll()
            lock.unlock()
        }

        static func recordedUrls() -> [String] {
            lock.lock()
            defer { lock.unlock() }
            return recordedUrlsStorage
        }

        static func recordedRequests() -> [RecordedMockRequest] {
            lock.lock()
            defer { lock.unlock() }
            return recordedRequestsStorage
        }

        private static func readBodyData(from request: URLRequest) -> Data {
            if let data = request.httpBody {
                return data
            }
            guard let stream = request.httpBodyStream else {
                return Data()
            }
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            var result = Data()
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count > 0 {
                    result.append(buffer, count: count)
                } else {
                    break
                }
            }
            return result
        }

        override class func canInit(with request: URLRequest) -> Bool {
            true
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        override func startLoading() {
            let fullUrl = request.url?.absoluteString ?? ""
            let path = request.url?.path ?? ""
            let bodyData = Self.readBodyData(from: request)
            let bodyStr = String(data: bodyData, encoding: .utf8) ?? ""
            let rec = RecordedMockRequest(
                url: fullUrl,
                method: request.httpMethod ?? "GET",
                headers: request.allHTTPHeaderFields ?? [:],
                bodyString: bodyStr
            )
            Self.lock.lock()
            Self.recordedUrlsStorage.append(fullUrl)
            Self.recordedRequestsStorage.append(rec)
            let delay = Self.pathDelaySec.first(where: { fullUrl.contains($0.key) || path.contains($0.key) })?.value ?? 0
            Self.lock.unlock()

            let executeResponse = { [weak self] in
                guard let self else { return }
                guard let handler = Self.requestHandler else {
                    self.client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                    return
                }
                do {
                    var reqWithBody = self.request
                    if reqWithBody.httpBody == nil && !bodyData.isEmpty {
                        reqWithBody.httpBody = bodyData
                    }
                    let (response, data) = try handler(reqWithBody)
                    self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    self.client?.urlProtocol(self, didLoad: data)
                    self.client?.urlProtocolDidFinishLoading(self)
                } catch {
                    self.client?.urlProtocol(self, didFailWithError: error)
                }
            }

            if delay > 0 {
                DispatchQueue.global().asyncAfter(deadline: .now() + delay, execute: executeResponse)
            } else {
                executeResponse()
            }
        }

        override func stopLoading() {}
    }

    func makeMockHttpClient() -> BackendHttpClient {
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.authz.\(UUID().uuidString)")
        let cookieStore = KeychainCookieStore(keychain: keychain)
        return BackendHttpClient(
            baseUrl: "https://bi.hrpartner.vn",
            cookieStore: cookieStore,
            enforceHttps: true,
            protocolClasses: [MockURLProtocol.self]
        )
    }

    static func makeRecruitmentPostJson(
        briefId: String,
        projectName: String,
        creatorName: String,
        managerName: String,
        industrialParkId: String = "aaaaaaaa-1111-4222-8333-444444444402",
        industrialParkCode: String = "KCN_QUANG_CHAU",
        industrialParkName: String = "KCN Quang Châu",
        laborTypesJson: String = """
              {"labor_type_key": "THOI_VU", "display_name": "Thời vụ"},
              {"labor_type_key": "CHINH_THUC", "display_name": "Chính thức"}
        """
    ) -> String {
        """
        {
          "brief_id": "\(briefId)",
          "version": 3,
          "status": "PUBLISHED",
          "project": {
            "project_id": "PROJ_A",
            "display_name": "\(projectName)"
          },
          "industrial_park": {
            "industrial_park_id": "\(industrialParkId)",
            "industrial_park_code": "\(industrialParkCode)",
            "display_name": "\(industrialParkName)",
            "active": true
          },
          "province": {
            "province_id": "aaaaaaaa-1111-4222-8333-444444444403",
            "province_code": "BAC_GIANG",
            "display_name": "Bắc Giang"
          },
          "published_at": "2026-11-10T08:30:00.123456Z",
          "updated_at": "2026-11-10T08:30:00.123456Z",
          "withdrawn_at": null,
          "created_by_display_name": "\(creatorName)",
          "updated_by_display_name": "\(creatorName)",
          "withdrawn_by_display_name": null,
          "general": {
            "customer_name": "Công ty TNHH Luxshare ICT",
            "investment_origin": "Trung Quốc",
            "manufacturing_industry": "Sản xuất linh kiện điện tử",
            "job_description": "Lắp ráp và kiểm tra linh kiện",
            "environment_types": ["CLEAN_ROOM", "NORMAL_ROOM"],
            "work_postures": ["SITTING", "STANDING"],
            "shift_pattern": "TWO_SHIFTS",
            "shift_details": "Ca ngày 08:00-20:00, ca đêm 20:00-08:00",
            "manager_name": "\(managerName)",
            "manager_phone": "0988111222",
            "labor_types": [
        \(laborTypesJson)
            ],
            "supply_schedule_text": "Tuyển liên tục",
            "expected_headcount": 150
          },
          "candidate": {
            "age_min": 18,
            "age_max": 40,
            "gender_requirement": "ANY",
            "education_requirement": "SECONDARY",
            "experience_required": false,
            "experience_details": null,
            "accept_former_customer_workers": true,
            "entry_assessment_text": "Test bảng chữ cái",
            "other_requirements_text": "Sức khỏe tốt"
          },
          "compensation": {
            "base_salary_vnd": "8500000",
            "base_salary_conditions": "Làm đủ 26 công",
            "attendance_bonus_vnd": "500000",
            "attendance_bonus_conditions": "Không nghỉ buổi nào",
            "living_allowance_vnd": "300000",
            "living_allowance_conditions": "Hỗ trợ nhà ở",
            "seniority_allowance_vnd": null,
            "seniority_allowance_conditions": null,
            "eyesight_allowance_vnd": "200000",
            "eyesight_allowance_conditions": "Bộ phận kính hiển vi",
            "other_allowance_text": "Phụ cấp phòng sạch 300.000 đ",
            "average_income_min_vnd": "9500000",
            "average_income_max_vnd": "14500000",
            "salary_payment_schedule": "Ngày 15 hàng tháng",
            "salary_advance_available": true,
            "salary_advance_amount_vnd": "1000000",
            "salary_advance_schedule": "Thứ 6 hàng tuần",
            "weekly_salary_available": false,
            "weekly_salary_payment_schedule": null,
            "day_shift_8h_vnd": "280000",
            "day_shift_11h_vnd": "410000",
            "night_shift_8h_vnd": "340000",
            "night_shift_11h_vnd": "490000",
            "sunday_day_11h_vnd": "580000",
            "sunday_night_11h_vnd": "660000",
            "holiday_day_11h_vnd": "850000",
            "holiday_night_11h_vnd": "950000",
            "ppe_provided": true,
            "ppe_details": "Cấp phát áo tĩnh điện và giày",
            "other_benefits": "Thưởng lễ tết đầy đủ"
          },
          "documents": {
            "require_original_cccd_and_copy": true,
            "require_certified_resume": false,
            "require_health_certificate_within_6_months": true,
            "require_photo_3x4": true,
            "require_degree_or_certificate": false,
            "require_social_insurance_book": false,
            "require_other_documents": true,
            "other_documents_text": "Mang bút bi xanh khi phỏng vấn"
          },
          "allowed_actions": {
            "can_edit": true,
            "can_withdraw": true
          }
        }
        """
    }

    // MARK: - Helper

    func waitForRecordedUrl(containing substring: String, timeoutNanoseconds: UInt64 = 2_000_000_000) async throws {
        let pollInterval: UInt64 = 5_000_000
        var elapsed: UInt64 = 0
        while !MockURLProtocol.recordedUrls().contains(where: { $0.contains(substring) }) {
            if elapsed >= timeoutNanoseconds {
                XCTFail("Timed out waiting for request containing '\(substring)'; recorded: \(MockURLProtocol.recordedUrls())")
                return
            }
            try await Task.sleep(nanoseconds: pollInterval)
            elapsed += pollInterval
        }
    }

    func makeSolidTestJpeg(color: UIColor, size: CGSize) throws -> Data {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        return try XCTUnwrap(img.jpegData(compressionQuality: 0.85))
    }

    // MARK: - 14. Round 1 Emergency Hotfix Regression Tests (Must Fix 0, 1, 3)

    static func makeJsonResponse(_ req: URLRequest, statusCode: Int, json: String) -> (HTTPURLResponse, Data) {
        let url = req.url ?? URL(string: "https://bi.hrpartner.vn")!
        let resp = HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (resp, Data(json.utf8))
    }

    @MainActor
    func makeIsolatedAppContext(
        scopePrefix: String,
        useMockPublicJobsService: Bool = false,
        baseUrl: String? = nil
    ) -> (
        client: BackendHttpClient,
        repository: MiniBiRepository,
        publicJobsService: PublicJobsPortalService,
        viewModel: MiniBiViewModel,
        reminderManager: TaskReminderManager,
        testDefaults: UserDefaults,
        cleanup: () -> Void
    ) {
        let client = baseUrl.map { makeMockHttpClientForHost($0) } ?? makeMockHttpClient()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.\(scopePrefix).\(UUID().uuidString)")
        let suiteName = "com.aistudio.minibi.\(scopePrefix).\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)
        let testDefaults = isolatedDefaults ?? .standard
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(scopePrefix)_outbox_\(UUID().uuidString)", isDirectory: true)

        let repository = MiniBiRepository(httpClient: client, keychain: keychain)
        let anchorManager = AttendanceTimeAnchorManager(httpClient: client, keychain: keychain)
        let outboxService = AttendanceOutboxService(
            httpClient: client,
            timeAnchorManager: anchorManager,
            customStorageDirectory: tempDir
        )
        let reminderManager = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "\(scopePrefix)_reminders_\(UUID().uuidString)",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false
        )
        let publicJobsService = useMockPublicJobsService
            ? PublicJobsPortalService(defaults: testDefaults, protocolClasses: [MockURLProtocol.self])
            : .shared
        let viewModel = MiniBiViewModel(
            repository: repository,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            attendanceOutboxService: outboxService,
            timeAnchorManager: anchorManager,
            notificationService: NotificationService(httpClient: client),
            leaveService: LeaveService(httpClient: client),
            attendanceExplanationService: AttendanceExplanationService(httpClient: client),
            salaryAdvanceService: SalaryAdvanceService(httpClient: client),
            recruitmentPostService: RecruitmentPostService(httpClient: client),
            taskReminderManager: reminderManager,
            draftStoreDefaults: testDefaults,
            publicJobsService: publicJobsService,
            partnerFinanceService: PartnerFinanceService(httpClient: client)
        )
        // Re-apply explicit test baseUrl after MiniBiViewModel.init (which resets httpClient to resolvedEnv.defaultBaseUrl)
        if let baseUrl {
            _ = client.setBaseUrl(baseUrl)
        }
        let cleanup = {
            try? FileManager.default.removeItem(at: tempDir)
            isolatedDefaults?.removePersistentDomain(forName: suiteName)
        }
        return (client, repository, publicJobsService, viewModel, reminderManager, testDefaults, cleanup)
    }

    @MainActor
    func makeIsolatedPartnerTestContext(baseUrl: String? = nil) -> (
        client: BackendHttpClient,
        repository: MiniBiRepository,
        viewModel: MiniBiViewModel,
        reminderManager: TaskReminderManager,
        cleanup: () -> Void
    ) {
        let ctx = makeIsolatedAppContext(scopePrefix: "partner.shell", useMockPublicJobsService: false, baseUrl: baseUrl)
        return (ctx.client, ctx.repository, ctx.viewModel, ctx.reminderManager, ctx.cleanup)
    }

    static func makePublicJobJson(
        id: String,
        briefId: String,
        publicSlug: String,
        customerName: String,
        provinceCode: String = "BAC_GIANG",
        provinceName: String = "Bắc Giang",
        industrialParkCode: String = "KCN_QUANG_CHAU",
        industrialParkName: String = "KCN Quang Châu",
        salaryAdvanceAvailable: Bool = true
    ) -> String {
        let advanceAmountJson = salaryAdvanceAvailable ? #""1000000""# : "null"
        let advanceScheduleJson = salaryAdvanceAvailable ? #""Thứ 6 hàng tuần""# : "null"
        return """
        {
          "id": "\(id)",
          "brief_id": "\(briefId)",
          "public_slug": "\(publicSlug)",
          "version": 2,
          "published_at": "2026-11-29T08:00:00Z",
          "updated_at": "2026-11-30T09:15:00Z",
          "location": {
            "province_code": "\(provinceCode)",
            "province_name": "\(provinceName)",
            "industrial_park_code": "\(industrialParkCode)",
            "industrial_park_name": "\(industrialParkName)"
          },
          "general": {
            "customer_name": "\(customerName)",
            "investment_origin": "Trung Quốc",
            "manufacturing_industry": "Linh kiện điện tử",
            "job_description": "Lắp ráp và kiểm tra sản phẩm trên dây chuyền",
            "environment_types": ["CLEAN_ROOM"],
            "work_postures": ["SITTING", "STANDING"],
            "shift_pattern": "TWO_SHIFTS",
            "shift_details": "Ca ngày 08:00-20:00, ca đêm 20:00-08:00",
            "labor_types": [
              {"labor_type_key": "THOI_VU", "display_name": "Thời vụ"},
              {"labor_type_key": "CHINH_THUC", "display_name": "Chính thức"}
            ],
            "supply_schedule_text": "Phỏng vấn đi làm ngay",
            "expected_headcount": 120
          },
          "candidate": {
            "age_min": 18,
            "age_max": 42,
            "gender_requirement": "ANY",
            "gender_label": "Nam/Nữ",
            "education_requirement": "SECONDARY",
            "experience_required": false,
            "experience_details": null,
            "accept_former_customer_workers": true,
            "entry_assessment_text": "Đọc viết cơ bản",
            "other_requirements_text": "Sức khỏe tốt"
          },
          "compensation": {
            "base_salary_vnd": "7500000",
            "base_salary_conditions": "Đủ 26 công",
            "attendance_bonus_vnd": "500000",
            "attendance_bonus_conditions": null,
            "living_allowance_vnd": "300000",
            "living_allowance_conditions": null,
            "seniority_allowance_vnd": null,
            "seniority_allowance_conditions": null,
            "eyesight_allowance_vnd": null,
            "eyesight_allowance_conditions": null,
            "other_allowance_text": "Phụ cấp phòng sạch 300.000 đ",
            "average_income_min_vnd": "9000000",
            "average_income_max_vnd": "14000000",
            "salary_payment_schedule": "Ngày 15 hàng tháng",
            "salary_advance_available": \(salaryAdvanceAvailable ? "true" : "false"),
            "salary_advance_amount_vnd": \(advanceAmountJson),
            "salary_advance_schedule": \(advanceScheduleJson),
            "weekly_salary_available": false,
            "weekly_salary_payment_schedule": null,
            "day_shift_8h_vnd": "280000",
            "day_shift_11h_vnd": "410000",
            "night_shift_8h_vnd": "340000",
            "night_shift_11h_vnd": "490000",
            "sunday_day_11h_vnd": null,
            "sunday_night_11h_vnd": null,
            "holiday_day_11h_vnd": null,
            "holiday_night_11h_vnd": null,
            "ppe_provided": true,
            "ppe_details": "Cấp đồng phục và giày bảo hộ",
            "other_benefits": "Hỗ trợ ăn ca"
          },
          "documents": {
            "require_original_cccd_and_copy": true,
            "require_certified_resume": false,
            "require_health_certificate_within_6_months": true,
            "require_photo_3x4": true,
            "require_degree_or_certificate": false,
            "require_social_insurance_book": false,
            "require_other_documents": true,
            "other_documents_text": "Mang bút bi xanh"
          }
        }
        """
    }

    static func parseJsonDictionary(_ raw: String) -> [String: Any]? {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            return nil
        }
        return obj
    }

    static func headerValue(_ headers: [String: String], name: String) -> String? {
        headers.first(where: { $0.key.caseInsensitiveCompare(name) == .orderedSame })?.value
    }

    func makeMockHttpClientForHost(_ baseUrl: String) -> BackendHttpClient {
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.phase4.\(UUID().uuidString)")
        let cookieStore = KeychainCookieStore(keychain: keychain)
        return BackendHttpClient(
            baseUrl: baseUrl,
            cookieStore: cookieStore,
            enforceHttps: true,
            protocolClasses: [MockURLProtocol.self]
        )
    }

    static func recordedUrls(forBaseUrl baseUrl: String) -> [String] {
        MockURLProtocol.recordedUrls().filter { $0.hasPrefix(baseUrl) }
    }

    static func recordedRequests(forBaseUrl baseUrl: String) -> [RecordedMockRequest] {
        MockURLProtocol.recordedRequests().filter { $0.url.hasPrefix(baseUrl) }
    }

    final class MockPushNotificationBridge: PushSystemBridge, @unchecked Sendable {
        struct PostedLocalNotification {
            let identifier: String
            let title: String
            let body: String
            let categoryIdentifier: String?
            let threadIdentifier: String?
            let userInfo: [AnyHashable: Any]
        }

        private let lock = NSLock()
        weak var registeredDelegate: UNUserNotificationCenterDelegate?
        var existingCategories: Set<UNNotificationCategory> = []
        var registeredCategories: Set<UNNotificationCategory> = []
        var requestAuthCallCount: Int = 0
        var badgeHistory: [Int] = []
        var removedConversationIds: [String] = []
        var postedLocalNotifications: [PostedLocalNotification] = []
        var artificialDelayNanoseconds: UInt64 = 0
        var badgeSetCompletedCount: Int = 0
        var removeCompletedCount: Int = 0
        var postLocalCompletedCount: Int = 0

        func setNotificationDelegate(_ delegate: UNUserNotificationCenterDelegate) {
            lock.lock()
            registeredDelegate = delegate
            lock.unlock()
        }

        func registerMergedNotificationCategories(_ categories: Set<UNNotificationCategory>) {
            lock.lock()
            var merged = PushNotificationContract.mergedNotificationCategories(existing: existingCategories)
            for item in categories {
                merged.insert(item)
            }
            registeredCategories = merged
            lock.unlock()
        }

        func requestAuthorizationAndRegisterForRemoteNotifications() {
            lock.lock()
            requestAuthCallCount += 1
            lock.unlock()
        }

        func setAppIconBadgeCount(_ count: Int) async {
            lock.lock()
            let delay = artificialDelayNanoseconds
            lock.unlock()
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            lock.lock()
            badgeHistory.append(max(0, count))
            badgeSetCompletedCount += 1
            lock.unlock()
        }

        func removeDeliveredNotifications(forConversationId conversationId: String) async {
            lock.lock()
            let delay = artificialDelayNanoseconds
            lock.unlock()
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            lock.lock()
            removedConversationIds.append(conversationId.lowercased())
            removeCompletedCount += 1
            lock.unlock()
        }

        func postLocalNotification(
            identifier: String,
            title: String,
            body: String,
            categoryIdentifier: String?,
            threadIdentifier: String?,
            userInfo: [AnyHashable: Any]
        ) async {
            lock.lock()
            let delay = artificialDelayNanoseconds
            lock.unlock()
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            lock.lock()
            postedLocalNotifications.append(
                PostedLocalNotification(
                    identifier: identifier,
                    title: title,
                    body: body,
                    categoryIdentifier: categoryIdentifier,
                    threadIdentifier: threadIdentifier,
                    userInfo: userInfo
                )
            )
            postLocalCompletedCount += 1
            lock.unlock()
        }
    }

    static func readTestRequestJson(_ request: URLRequest) -> [String: Any]? {
        var bodyData = request.httpBody ?? Data()
        if bodyData.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            let bufSize = 4096
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufSize)
            defer { buffer.deallocate() }
            while stream.hasBytesAvailable {
                let read = stream.read(buffer, maxLength: bufSize)
                if read <= 0 { break }
                bodyData.append(buffer, count: read)
            }
        }
        guard !bodyData.isEmpty else { return nil }
        return (try? JSONSerialization.jsonObject(with: bodyData)) as? [String: Any]
    }

    static func makeTinyJpegData() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16))
        let img = renderer.image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        return img.jpegData(compressionQuality: 0.8) ?? Data()
    }

}
