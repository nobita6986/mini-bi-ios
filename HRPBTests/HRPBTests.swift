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

    func testEnvironmentVariantsAndNormalization() throws {
        XCTAssertEqual(
            BackendHttpClient.normalizeBaseUrl("https://bi.hrpartner.vn/", enforceHttps: true),
            "https://bi.hrpartner.vn"
        )
        XCTAssertEqual(
            BackendHttpClient.normalizeBaseUrl("https://bi.hrpvietnam.com/api", enforceHttps: false),
            "https://bi.hrpvietnam.com"
        )
        let stagingEnv = AppEnvironmentConfig.forVariant(.staging)
        XCTAssertEqual(stagingEnv.defaultBaseUrl, "https://bi.hrpvietnam.com")
        XCTAssertEqual(stagingEnv.variant, .staging)
        // Release enforces HTTPS
        XCTAssertNil(
            BackendHttpClient.normalizeBaseUrl("http://bi.hrpartner.vn", enforceHttps: true)
        )
        XCTAssertEqual(
            BackendHttpClient.extractOrigin(from: URL(string: "https://bi.hrpartner.vn/api/workers?page=1")!),
            "https://bi.hrpartner.vn"
        )
    }

    func testKeychainCookieStoreAndSavedLoginAccounts() throws {
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.test.\(UUID().uuidString)")
        let repo = MiniBiRepository(keychain: keychain)

        repo.saveLoginAccount(identifier: "nv001", password: "secret1", displayName: "Nguyễn Văn A", role: "Quản lý")
        repo.saveLoginAccount(identifier: "nv002", password: "secret2", displayName: "Trần Thị B", role: "Tuyển dụng")

        let accounts = repo.getSavedLoginAccounts()
        XCTAssertEqual(accounts.count, 2)
        XCTAssertEqual(accounts.first?.identifier, "nv002")

        repo.removeSavedLoginAccount(identifier: "nv001")
        XCTAssertEqual(repo.getSavedLoginAccounts().count, 1)
        XCTAssertEqual(repo.getSavedLoginAccounts().first?.identifier, "nv002")
    }

    // MARK: - 2. Vietnamese CCCD QR Decoder Tests

    func testCccdQrDecoder2021And2024Formats() throws {
        // 7-segment 2021 CCCD QR
        let raw2021 = "034098001234|123456789|Nguyễn Văn An|15081998|Nam|Thái Bình, Việt Nam|20102021"
        let parsed2021 = try XCTUnwrap(CccdQrDecoder.parse(raw2021))
        XCTAssertEqual(parsed2021.soCccd, "034098001234")
        XCTAssertEqual(parsed2021.soCmndCu, "123456789")
        XCTAssertEqual(parsed2021.hoTen, "Nguyễn Văn An")
        XCTAssertEqual(parsed2021.ngaySinh, "15/08/1998")
        XCTAssertEqual(parsed2021.gioiTinh, "Nam")
        XCTAssertEqual(parsed2021.queQuan, "Thái Bình, Việt Nam")
        XCTAssertEqual(parsed2021.ngayCap, "20/10/2021")

        // 11-segment 2024+ Căn cước QR with trailing empty segments
        let raw2024 = "001200012345||Lê Thị Hoa|02092000|Nữ|Cầu Giấy, Hà Nội|15072024||||"
        let parsed2024 = try XCTUnwrap(CccdQrDecoder.parse(raw2024))
        XCTAssertEqual(parsed2024.soCccd, "001200012345")
        XCTAssertEqual(parsed2024.hoTen, "Lê Thị Hoa")
        XCTAssertEqual(parsed2024.ngaySinh, "02/09/2000")
        XCTAssertEqual(parsed2024.gioiTinh, "Nữ")
        XCTAssertEqual(parsed2024.queQuan, "Cầu Giấy, Hà Nội")
        XCTAssertEqual(parsed2024.ngayCap, "15/07/2024")

        // Apply to NewWorkerEntryDraft
        let draft = NewWorkerEntryDraft()
        let updated = CccdQrDecoder.applyToDraft(draft, qrData: parsed2024)
        XCTAssertEqual(updated.soCccd, "001200012345")
        XCTAssertEqual(updated.hoTen, "Lê Thị Hoa")
        XCTAssertEqual(updated.ngaySinh, "02/09/2000")
        XCTAssertEqual(updated.gioiTinh, "Nữ")
        XCTAssertEqual(updated.queQuan, "Cầu Giấy, Hà Nội")
        XCTAssertEqual(updated.ngayCap, "15/07/2024")
    }

    // MARK: - 3. Multi-Image-to-PDF Contract Merger Tests (`UIGraphicsPDFRenderer`)

    func testPdfContractMergerSingleAndMultipleImages() throws {
        let img1Data = try makeSolidTestJpeg(color: .systemBlue, size: CGSize(width: 1800, height: 2400))
        let img2Data = try makeSolidTestJpeg(color: .systemGreen, size: CGSize(width: 1200, height: 1600))
        let img3Data = try makeSolidTestJpeg(color: .systemOrange, size: CGSize(width: 900, height: 1200))

        let att1 = LocalAttachmentItem(fileName: "page1.jpg", mimeType: "image/jpeg", data: img1Data)
        let att2 = LocalAttachmentItem(fileName: "page2.jpg", mimeType: "image/jpeg", data: img2Data)
        let att3 = LocalAttachmentItem(fileName: "page3.jpg", mimeType: "image/jpeg", data: img3Data)

        // Case A: Single image -> sent as single JPEG without merging into PDF
        let singlePayload = try PdfContractMerger.prepareContractUploadPayload(attachments: [att1])
        XCTAssertFalse(singlePayload.wasMergedFromMultipleImages)
        XCTAssertEqual(singlePayload.pageCount, 1)
        XCTAssertEqual(singlePayload.mimeType, "image/jpeg")
        XCTAssertLessThanOrEqual(singlePayload.data.count, PdfContractMerger.maxUploadSizeBytes)

        // Case B: 3 images -> automatically merged into 1 single PDF <= 10 MB with 3 pages
        let mergedPayload = try PdfContractMerger.prepareContractUploadPayload(
            attachments: [att1, att2, att3],
            timestampMs: 1730000000000
        )
        XCTAssertTrue(mergedPayload.wasMergedFromMultipleImages)
        XCTAssertEqual(mergedPayload.fileName, "hop-dong-1730000000000.pdf")
        XCTAssertEqual(mergedPayload.mimeType, "application/pdf")
        XCTAssertEqual(mergedPayload.pageCount, 3)
        XCTAssertLessThanOrEqual(mergedPayload.data.count, PdfContractMerger.maxUploadSizeBytes)

        let pdfHeader = String(data: mergedPayload.data.prefix(5), encoding: .ascii)
        XCTAssertEqual(pdfHeader, "%PDF-")

        let pdfDoc = try XCTUnwrap(PDFDocument(data: mergedPayload.data))
        XCTAssertEqual(pdfDoc.pageCount, 3)
    }

    // MARK: - 4. Preserve `newWorkerDraftRows` Across Menu/Tab Switches Tests

    @MainActor
    func testNewWorkerDraftRowsPreservedAcrossTabNavigation() throws {
        let vm = MiniBiViewModel()

        // Navigate to "Cấp mới" and enter partial data + contract attachments
        vm.navigateTo(.newEntry)
        let firstRowId = try XCTUnwrap(vm.newWorkerDraftRows.first?.rowId)
        vm.updateNewWorkerDraftRow(rowId: firstRowId) { draft in
            draft.hoTen = "Phạm Văn Hoàng"
            draft.soCccd = "034099008877"
            draft.duAn = "Samsung Bắc Ninh"
            draft.sdt = "0988776655"
        }

        let dummyContract = LocalAttachmentItem(
            fileName: "hopdong1.jpg",
            mimeType: "image/jpeg",
            data: Data([0xFF, 0xD8, 0xFF, 0xD9])
        )
        vm.addAttachmentToDraftRow(
            rowId: firstRowId,
            docType: DirectEntryContract.docTypeSafetyCard,
            attachment: dummyContract
        )

        // Add a second draft row via QR scan
        vm.addNewWorkerDraftRow()
        let secondRowId = vm.newWorkerDraftRows[1].rowId
        let scanned = vm.applyScannedCccdQr(
            rowId: secondRowId,
            rawQr: "036095001122||Đặng Thị Mai|10121995|Nữ|Nam Định|01012022"
        )
        XCTAssertTrue(scanned)

        // Switch across all other menus (`Tổng quan`, `Nhân sự`, `Chấm công`, `Báo cáo CV`) and back to `Cấp mới`
        vm.navigateTo(.dashboard)
        vm.navigateTo(.workers)
        vm.navigateTo(.attendance)
        vm.navigateTo(.workReports)
        vm.navigateTo(.newEntry)

        // Verify 100% of draft data and attachments remain intact
        XCTAssertEqual(vm.newWorkerDraftRows.count, 2)
        XCTAssertEqual(vm.newWorkerDraftRows[0].hoTen, "Phạm Văn Hoàng")
        XCTAssertEqual(vm.newWorkerDraftRows[0].soCccd, "034099008877")
        XCTAssertEqual(vm.newWorkerDraftRows[0].duAn, "Samsung Bắc Ninh")
        XCTAssertEqual(vm.newWorkerDraftRows[0].contractFiles.count, 1)
        XCTAssertEqual(vm.newWorkerDraftRows[1].hoTen, "Đặng Thị Mai")
        XCTAssertEqual(vm.newWorkerDraftRows[1].soCccd, "036095001122")
        // Second row also inherited project from first row
        XCTAssertEqual(vm.newWorkerDraftRows[1].duAn, "Samsung Bắc Ninh")
    }

    // MARK: - 5. Work Reports `is_overdue` Classification & `WORK_REPORT_DEADLINE_PASSED` Tests

    @MainActor
    func testWorkReportsOverdueClassificationAndRejectedNotLockedByDeviceClock() throws {
        // 1. NOT_STARTED + is_overdue = true -> "Quá hạn · Chưa nộp", moved to History, read-only
        let overdueNotStarted = WorkReportsAndReportingService.parseObligationItem([
            "obligation_id": 101,
            "template_name": "Báo cáo tuần tuyển dụng",
            "period_type": "WEEKLY",
            "period_key": "2026-W42",
            "due_at": "2026-10-18T17:00:00Z",
            "submission_state": "NOT_STARTED",
            "is_overdue": true
        ])
        XCTAssertTrue(overdueNotStarted.isOverdue)
        XCTAssertEqual(WorkReportsContract.obligationBadgeDisplayLabel(overdueNotStarted), "Quá hạn · Chưa nộp")
        XCTAssertFalse(WorkReportsContract.isActionableObligation(overdueNotStarted))
        XCTAssertTrue(WorkReportsContract.isHistoryObligation(overdueNotStarted))
        XCTAssertFalse(WorkReportsContract.isEditableObligation(overdueNotStarted))

        // 2. DRAFT + is_overdue = true -> "Quá hạn · Bản nháp chưa nộp", moved to History, read-only
        let overdueDraft = WorkReportsAndReportingService.parseObligationItem([
            "obligation_id": 102,
            "template_name": "Báo cáo ngày nhân sự",
            "period_type": "DAILY",
            "period_key": "2026-10-20",
            "due_at": "2026-10-20T17:00:00Z",
            "submission_state": "DRAFT",
            "is_overdue": true
        ])
        XCTAssertTrue(overdueDraft.isOverdue)
        XCTAssertEqual(WorkReportsContract.obligationBadgeDisplayLabel(overdueDraft), "Quá hạn · Bản nháp chưa nộp")
        XCTAssertFalse(WorkReportsContract.isActionableObligation(overdueDraft))
        XCTAssertTrue(WorkReportsContract.isHistoryObligation(overdueDraft))
        XCTAssertFalse(WorkReportsContract.isEditableObligation(overdueDraft))

        // 3. REJECTED with past `due_at` but server `is_overdue = false` -> MUST remain editable in "Cần nộp"!
        let rejectedPastDue = WorkReportsAndReportingService.parseObligationItem([
            "obligation_id": 103,
            "template_name": "Báo cáo tháng vận hành",
            "period_type": "MONTHLY",
            "period_key": "2020-01",
            "due_at": "2020-01-31T17:00:00Z",
            "submission_state": "REJECTED",
            "is_overdue": false
        ])
        XCTAssertFalse(rejectedPastDue.isOverdue)
        XCTAssertTrue(WorkReportsContract.isActionableObligation(rejectedPastDue))
        XCTAssertFalse(WorkReportsContract.isHistoryObligation(rejectedPastDue))
        XCTAssertTrue(WorkReportsContract.isEditableObligation(rejectedPastDue))

        // 4. Backward compatibility: server payload without `is_overdue` defaults to `false`
        let legacyDraft = WorkReportsAndReportingService.parseObligationItem([
            "obligation_id": 104,
            "template_name": "Báo cáo cũ",
            "submission_state": "DRAFT"
        ])
        XCTAssertFalse(legacyDraft.isOverdue)
        XCTAssertTrue(WorkReportsContract.isActionableObligation(legacyDraft))

        // 5. CANCELLED obligation (from a revoked assignment) with `is_overdue = false` and `NOT_STARTED`
        //    MUST NOT appear in `actionableObligations` or `historyObligations` and MUST NOT be editable
        let cancelledNotStarted = WorkReportsAndReportingService.parseObligationItem([
            "obligation_id": 105,
            "template_name": "Báo cáo công việc hằng ngày",
            "period_type": "DAILY",
            "period_key": "2026-11-05",
            "due_at": "2026-11-05T10:00:00Z",
            "obligation_status": "CANCELLED",
            "submission_state": "NOT_STARTED",
            "is_overdue": false
        ])
        XCTAssertEqual(cancelledNotStarted.obligationStatus, "CANCELLED")
        XCTAssertFalse(WorkReportsContract.isActionableObligation(cancelledNotStarted))
        XCTAssertFalse(WorkReportsContract.isHistoryObligation(cancelledNotStarted))
        XCTAssertFalse(WorkReportsContract.isEditableObligation(cancelledNotStarted))
        XCTAssertNotNil(BackendHttpClient.codeMessagesVi["WORK_REPORT_ACCESS_DENIED"])

        // 6. Verify ViewModel partitioning between `actionableObligations` and `historyObligations`
        let vm = MiniBiViewModel()
        vm.workReportObligations = [overdueNotStarted, overdueDraft, rejectedPastDue, legacyDraft, cancelledNotStarted]
        XCTAssertEqual(vm.actionableObligations.map(\.id), [103, 104])
        XCTAssertEqual(vm.historyObligations.map(\.id), [101, 102])
    }

    func testWorkReportDeadlinePassed409VsVersionConflict409() throws {
        // HTTP 409 with `code = "WORK_REPORT_DEADLINE_PASSED"`
        let deadlineResponse = BackendHttpResponse(
            statusCode: 409,
            headers: [:],
            rawData: Data(),
            rawBody: "{\"code\":\"WORK_REPORT_DEADLINE_PASSED\",\"message\":\"Deadline passed\"}",
            jsonObject: ["code": "WORK_REPORT_DEADLINE_PASSED", "message": "Deadline passed"],
            errorCode: "WORK_REPORT_DEADLINE_PASSED",
            errorMessage: "Deadline passed"
        )
        let deadlineResult: MiniBiApiResult<WorkReportObligationItem> =
            WorkReportsAndReportingService.handleWorkReportConflictResponse(deadlineResponse)

        if case .failure(let message, let httpStatus, let errorCode, _) = deadlineResult {
            XCTAssertEqual(httpStatus, 409)
            XCTAssertEqual(errorCode, "WORK_REPORT_DEADLINE_PASSED")
            XCTAssertEqual(message, "Đã quá hạn nộp báo cáo.")
        } else {
            XCTFail("Expected failure for WORK_REPORT_DEADLINE_PASSED")
        }

        // HTTP 409 with version conflict (`WORK_REPORT_VERSION_CONFLICT`)
        let versionConflictResponse = BackendHttpResponse(
            statusCode: 409,
            headers: [:],
            rawData: Data(),
            rawBody: "{\"code\":\"WORK_REPORT_VERSION_CONFLICT\",\"message\":\"Xung đột phiên bản\"}",
            jsonObject: ["code": "WORK_REPORT_VERSION_CONFLICT", "message": "Xung đột phiên bản"],
            errorCode: "WORK_REPORT_VERSION_CONFLICT",
            errorMessage: "Xung đột phiên bản"
        )
        let conflictResult: MiniBiApiResult<WorkReportObligationItem> =
            WorkReportsAndReportingService.handleWorkReportConflictResponse(versionConflictResponse)

        if case .failure(let message, let httpStatus, let errorCode, _) = conflictResult {
            XCTAssertEqual(httpStatus, 409)
            XCTAssertEqual(errorCode, "WORK_REPORT_VERSION_CONFLICT")
            XCTAssertNotEqual(message, "Đã quá hạn nộp báo cáo.")
        } else {
            XCTFail("Expected failure for WORK_REPORT_VERSION_CONFLICT")
        }
    }

    // MARK: - 6. Attendance Time Anchor Monotonic Clock Tests

    func testAttendanceTimeAnchorMonotonicEvaluation() throws {
        final class MockClock: MonotonicClockProviding {
            var uptimeMs: Int64 = 100_000
            var epochMs: Int64 = 1_760_000_000_000
            var bootId: String = "boot-test-1"

            func elapsedRealtimeMs() -> Int64 { uptimeMs }
            func currentEpochMs() -> Int64 { epochMs }
            func bootSessionId() -> String { bootId }
        }

        let mockClock = MockClock()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.anchor.\(UUID().uuidString)")
        let manager = AttendanceTimeAnchorManager(keychain: keychain, clock: mockClock)

        // Initially missing
        XCTAssertEqual(manager.evaluateAnchor().status, .missing)

        // Seed valid anchor
        let anchor = ServerTimeAnchor(
            serverEpochMsAtSync: 1_760_000_000_000,
            serverNowIso: "2025-10-09T08:53:20.000Z",
            syncedElapsedRealtimeMs: 100_000,
            syncedDeviceEpochMs: 1_760_000_000_000,
            timeToken: "tok-123",
            expiresAtEpochMs: 1_760_000_000_000 + 3_600_000,
            bootSessionId: "boot-test-1"
        )
        manager.seedAnchorForTesting(anchor)

        // Advance monotonic clock by 30 seconds, even if user tampered with device wall clock (+5 hours)
        mockClock.uptimeMs = 130_000
        mockClock.epochMs = 1_760_000_000_000 + (5 * 3_600_000)

        let captured = manager.resolveCaptureTime()
        XCTAssertEqual(captured.timeSource, AttendanceTimeContract.sourceServerAnchored)
        XCTAssertEqual(captured.capturedEpochMs, 1_760_000_030_000)
        XCTAssertEqual(captured.elapsedSinceAnchorMs, 30_000)

        // Simulate device reboot -> must detect reboot and fall back to DEVICE_CLOCK_UNVERIFIED
        mockClock.bootId = "boot-test-2"
        XCTAssertEqual(manager.evaluateAnchor().status, .rebootDetected)
        XCTAssertEqual(manager.resolveCaptureTime().timeSource, AttendanceTimeContract.sourceDeviceClockUnverified)

        // Verify canonical `/api/attendance/time` payload with `server_time` key is parsed without HTTP Date header
        mockClock.bootId = "boot-test-3"
        let canonicalParsed = try XCTUnwrap(
            manager.parseServerTimeResponse(
                root: [
                    "ok": true,
                    "server_time": "2026-11-02T14:40:00.000+07:00",
                    "expires_at": "2026-11-03T02:40:00.000+07:00",
                    "time_token": "tok-canonical-time"
                ],
                rawBody: "",
                headers: [:],
                syncedElapsedMs: 200_000,
                deviceNowMs: 1_760_000_000_000
            )
        )
        XCTAssertEqual(canonicalParsed.serverNowIso, "2026-11-02T14:40:00.000+07:00")
        XCTAssertEqual(canonicalParsed.timeToken, "tok-canonical-time")
        XCTAssertTrue(AttendanceTimeAnchorManager.formatEpochMillisInHcmIso(canonicalParsed.serverEpochMsAtSync).hasSuffix("+07:00"))
    }

    func testBuildFullProfilePayloadVendorAndEmptyDisplayNameContract() throws {
        var draft = NewWorkerEntryDraft()
        draft.projectId = "proj-minh-duc"
        draft.duAn = "Công Ty Tnhh In Điện Tử Minh Đức"
        draft.providerType = "vendor"
        draft.recruiterId = "11111111-2222-4333-8444-555555555555"
        draft.nguoiTuyen = "VD Trí Star"
        draft.laborTypeKey = "TEMPORARY"
        draft.nganhNghe = "Thời vụ"
        draft.ngayVaoLam = "02/11/2026"
        draft.trangThai = "Đang làm"
        draft.soCccd = "010207004199"
        draft.hoTen = "" // left blank intentionally when 12-digit CCCD is provided

        let payload = DirectEntryService.shared.buildFullProfileEntryPayload(draft)
        XCTAssertEqual(payload["project_id"] as? String, "proj-minh-duc")
        XCTAssertEqual(payload["provider_type"] as? String, "vendor")
        XCTAssertEqual(payload["recruiter_id"] as? String, "11111111-2222-4333-8444-555555555555")
        XCTAssertNil(payload["vendor_id"])
        XCTAssertEqual(payload["display_name"] as? String, "")
        XCTAssertFalse(payload["display_name"] is NSNull)
        XCTAssertEqual(payload["first_work_date"] as? String, "2026-11-02")
    }

    func testAttendanceOutboxPreservesLocalPhotoAndResolvesServerPhotoUrl() throws {
        let localItem = AttendanceOutboxItem(
            localId: "local-uuid-1",
            userKey: "nv001",
            idempotencyKey: "local-uuid-1",
            clientCapturedAt: "2026-11-02T14:40:00.000+07:00",
            timeSource: AttendanceTimeContract.sourceServerAnchored,
            lat: 21.0285,
            lng: 105.8542,
            photoLocalPath: "/tmp/local-uuid-1.jpg",
            photoSha256: "abc123",
            photoSizeBytes: 1024,
            status: AttendanceContract.statusSynced,
            createdAtEpochMs: 1_762_069_200_000
        )
        let serverHistoryItem = AttendanceOutboxItem(
            localId: "srv-checkin-uuid-99",
            userKey: "nv001",
            idempotencyKey: "local-uuid-1",
            clientCapturedAt: "2026-11-02T14:40:00.000+07:00",
            timeSource: AttendanceTimeContract.sourceServerAnchored,
            lat: 21.0285,
            lng: 105.8542,
            photoSha256: "abc123",
            photoSizeBytes: 1024,
            status: AttendanceContract.statusSynced,
            serverCheckinId: "checkin-uuid-99",
            createdAtEpochMs: 1_762_069_200_000
        )

        let deduped = AttendanceOutboxService.deduplicateItems([serverHistoryItem, localItem])
        XCTAssertEqual(deduped.count, 1)
        XCTAssertEqual(deduped[0].photoLocalPath, "/tmp/local-uuid-1.jpg")
        XCTAssertEqual(deduped[0].serverCheckinId, "checkin-uuid-99")
        XCTAssertEqual(
            AttendanceOutboxService.resolveRemotePhotoPath(for: deduped[0]),
            "/api/attendance/checkins/checkin-uuid-99/photo"
        )
    }

    // MARK: - 7. Leave Request ("Xin nghỉ") & Leave Approval ("Duyệt nghỉ") Contract Tests

    @MainActor
    func testLeaveTabVisibilityByAuthority() throws {
        // 1. Regular employee (non-approver) -> sees Check-in, Explanation, and Leave Request (with Explanation immediately before Leave Request), NEVER approval tabs
        let employeeAuth = LeaveAuthorityProjection(
            appUserId: "11111111-2222-4333-8444-555555555555",
            isSharedNonEmployee: false,
            canSubmitRequest: true,
            canApproveRequests: false
        )
        let empTabs = LeaveContract.resolveVisibleAttendanceTabs(authority: employeeAuth, errorCode: nil)
        XCTAssertEqual(empTabs, [.checkIn, .explanation, .leaveRequest])
        XCTAssertEqual(empTabs.map(\.label), ["Chấm công", "Giải trình", "Nghỉ phép"])

        // 2. Approver (Team Leader / Department Head / Admin / BoD) -> sees all 5 tabs in exact order
        let approverAuth = LeaveAuthorityProjection(
            appUserId: "99999999-2222-4333-8444-555555555555",
            isSharedNonEmployee: false,
            isTeamLeader: true,
            canSubmitRequest: true,
            canApproveRequests: true
        )
        let approverTabs = LeaveContract.resolveVisibleAttendanceTabs(authority: approverAuth, errorCode: nil)
        XCTAssertEqual(
            approverTabs,
            [.checkIn, .explanation, .leaveRequest, .explanationApproval, .leaveApproval]
        )
        XCTAssertEqual(
            approverTabs.map(\.label),
            ["Chấm công", "Giải trình", "Nghỉ phép", "Duyệt giải trình", "Duyệt nghỉ"]
        )

        // 3. Shared non-employee account -> sees only Check-in
        let sharedAuth = LeaveAuthorityProjection(
            appUserId: "77777777-2222-4333-8444-555555555555",
            isSharedNonEmployee: true,
            canSubmitRequest: false,
            canApproveRequests: false
        )
        XCTAssertEqual(
            LeaveContract.resolveVisibleAttendanceTabs(authority: sharedAuth, errorCode: nil),
            [.checkIn]
        )
        XCTAssertEqual(
            LeaveContract.resolveVisibleAttendanceTabs(authority: nil, errorCode: "LEAVE_SHARED_ACCOUNT_FORBIDDEN"),
            [.checkIn]
        )
        XCTAssertEqual(
            LeaveContract.resolveVisibleAttendanceTabs(
                authority: nil,
                errorCode: nil,
                explanationErrorCode: "ATTENDANCE_EXPLANATION_ACCESS_DENIED"
            ),
            [.checkIn]
        )

        // 4. ViewModel defaults to `.checkIn` and prevents selecting `.leaveApproval` or `.explanationApproval` when not authorized
        let vm = MiniBiViewModel()
        XCTAssertEqual(vm.activeAttendanceTab, .checkIn)
        vm.selectAttendanceTab(.leaveApproval)
        XCTAssertEqual(vm.activeAttendanceTab, .checkIn)
        vm.selectAttendanceTab(.explanationApproval)
        XCTAssertEqual(vm.activeAttendanceTab, .checkIn)
    }

    func testLeaveSummaryAndApprovalInboxParsingAndUnitFormatting() throws {
        let userId = "11111111-2222-4333-8444-555555555555"
        let requestId = "aaaa1111-2222-4333-8444-555555555555"
        let meJson: [String: Any] = [
            "ok": true,
            "data": [
                "as_of_date": "2026-10-27",
                "leave_year": 2026,
                "account": [
                    "app_user_id": userId,
                    "display_name": "Nhân sự Thực Địa",
                    "login_id": "ns01",
                    "personnel_code": "NV-001",
                    "recruiter_id": "rec-01",
                    "account_enabled": true
                ],
                "authority": [
                    "app_user_id": userId,
                    "is_shared_non_employee": false,
                    "is_full_admin": false,
                    "is_bod": false,
                    "is_hr_operator": false,
                    "is_hr_report_viewer": false,
                    "is_team_leader": false,
                    "is_department_approver": false,
                    "can_submit_request": true,
                    "can_approve_requests": false,
                    "can_view_monthly_report": false,
                    "can_manage_config": false
                ],
                "routing": [
                    "route_kind": "TEAM_LEADER",
                    "unit_kind": "RECRUITMENT",
                    "primary_approver_app_user_id": "99999999-2222-4333-8444-555555555555",
                    "team_id": "team-uuid-1",
                    "team_code": "TEAM_NORTH",
                    "team_name": "Team Miền Bắc",
                    "profile_configured": true
                ],
                "policy": [
                    "annual_base_units": 24,
                    "monthly_accrual_units": 2,
                    "default_seniority_years": 5,
                    "default_seniority_step_units": 2,
                    "carry_over_expiry_month": 3,
                    "carry_over_expiry_day": 31,
                    "carry_over_expires_after_date": "2026-03-31",
                    "row_version": 2
                ],
                "balance": [
                    "leave_year": 2026,
                    "as_of_date": "2026-10-27",
                    "has_profile": true,
                    "profile_configured": true,
                    "employment_status": "OFFICIAL",
                    "unit_kind": "RECRUITMENT",
                    "work_start_date": "2025-01-01",
                    "official_effective_date": "2025-03-01",
                    "next_seniority_effective_date": "2030-01-01",
                    "next_seniority_units": 2,
                    "total_granted_units": 20,
                    "carry_over_granted_units": 2,
                    "carry_over_available_units": 0,
                    "monthly_accrued_units": 18,
                    "seniority_granted_units": 0,
                    "opening_or_adjustment_units": 0,
                    "available_units": 14,
                    "reserved_units": 2,
                    "consumed_units": 4,
                    "expired_units": 0,
                    "pending_paid_units": 3,
                    "pending_unpaid_units": 0,
                    "approved_unpaid_units": 0,
                    "lots": [
                        [
                            "lot_id": "lot-10",
                            "leave_year": 2026,
                            "lot_kind": "MONTHLY_ACCRUAL",
                            "accrual_month": 10,
                            "granted_units": 2,
                            "reserved_units": 0,
                            "consumed_units": 0,
                            "expired_units": 0,
                            "available_units": 2,
                            "usable_from_date": "2026-10-01"
                        ]
                    ]
                ],
                "requests": [
                    [
                        "request_id": requestId,
                        "app_user_id": userId,
                        "status": "PENDING",
                        "pay_treatment": "PAID_LEAVE",
                        "employment_status_snapshot": "OFFICIAL",
                        "unit_kind_snapshot": "RECRUITMENT",
                        "profile_configured_at_submit": true,
                        "requested_units": 3,
                        "reason": "Việc gia đình",
                        "route_kind": "TEAM_LEADER",
                        "routed_team_name": "Team Miền Bắc",
                        "submitted_at": "2026-10-27T01:00:00Z",
                        "row_version": 3,
                        "days": [
                            [
                                "request_day_id": "day-1",
                                "leave_date": "2026-10-28",
                                "session_code": "FULL",
                                "half_day_units": 2,
                                "is_active": true
                            ],
                            [
                                "request_day_id": "day-2",
                                "leave_date": "2026-10-29",
                                "session_code": "AM",
                                "half_day_units": 1,
                                "is_active": true
                            ]
                        ],
                        "allocations": []
                    ]
                ],
                "ledger_entries": []
            ]
        ]

        let parsedResult = LeaveContract.parseMyLeaveSummary(meJson)
        guard case .success(let summary, _) = parsedResult else {
            XCTFail("Expected parseMyLeaveSummary to succeed")
            return
        }
        XCTAssertEqual(summary.leaveYear, 2026)
        XCTAssertEqual(summary.balance.availableUnits, 14)
        XCTAssertEqual(LeaveContract.formatHalfDayUnits(summary.balance.availableUnits), "7 ngày")
        XCTAssertEqual(LeaveContract.formatHalfDayUnits(3), "1,5 ngày")
        XCTAssertEqual(LeaveContract.formatIsoDateVi("2026-10-28"), "28/10/2026")
        XCTAssertEqual(summary.balance.lots.first?.accrualMonth, 10)
        XCTAssertEqual(LeaveContract.leaveLotKindLabel("MONTHLY_ACCRUAL", accrualMonth: 10), "Phép định kỳ tháng 10")
        XCTAssertEqual(summary.requests.count, 1)
        let firstReq = try XCTUnwrap(summary.requests.first)
        XCTAssertTrue(LeaveContract.canWithdrawOwnLeaveRequest(actorAppUserId: userId, request: firstReq))
        XCTAssertFalse(LeaveContract.canWithdrawOwnLeaveRequest(actorAppUserId: "other-user", request: firstReq))

        // Parse approval inbox
        let inboxJson: [String: Any] = [
            "ok": true,
            "data": [
                "as_of_date": "2026-10-27",
                "status_filter": "PENDING",
                "total": 1,
                "limit": 50,
                "offset": 0,
                "items": summary.requests.map { req in
                    [
                        "request_id": req.requestId,
                        "app_user_id": req.appUserId,
                        "status": req.status,
                        "pay_treatment": req.payTreatment,
                        "requested_units": req.requestedUnits,
                        "reason": req.reason,
                        "row_version": req.rowVersion
                    ]
                }
            ]
        ]
        guard case .success(let inbox, _) = LeaveContract.parseApprovalInbox(inboxJson) else {
            XCTFail("Expected parseApprovalInbox to succeed")
            return
        }
        XCTAssertEqual(inbox.total, 1)
        XCTAssertEqual(inbox.items.first?.requestId, requestId)
        XCTAssertEqual(inbox.items.first?.rowVersion, 3)
    }

    func testLeavePayloadBuildersAndValidationRules() throws {
        // 1. Create request payload (`FULL`, `AM`, `PM`, with `leave_type`)
        let days = [
            LeaveDraftDayInput(leaveDate: "2026-11-02", sessionCode: "FULL", leaveType: "ANNUAL"),
            LeaveDraftDayInput(leaveDate: "2026-11-03", sessionCode: "PM", leaveType: "SICK")
        ]
        XCTAssertNil(LeaveContract.validateCreateDraftInput(days: days, reason: ""))
        let createPayload = LeaveContract.buildCreateLeaveRequestPayload(
            days: days,
            reason: "  Khám sức khỏe  ",
            idempotencyKey: "leave-create-key-1"
        )
        XCTAssertEqual(createPayload["reason"] as? String, "Khám sức khỏe")
        XCTAssertEqual(createPayload["idempotency_key"] as? String, "leave-create-key-1")
        let payloadDays = try XCTUnwrap(createPayload["days"] as? [[String: String]])
        XCTAssertEqual(payloadDays.count, 2)
        XCTAssertEqual(payloadDays[0]["leave_date"], "2026-11-02")
        XCTAssertEqual(payloadDays[0]["session_code"], "FULL")
        XCTAssertEqual(payloadDays[0]["leave_type"], "ANNUAL")
        XCTAssertEqual(payloadDays[1]["leave_date"], "2026-11-03")
        XCTAssertEqual(payloadDays[1]["session_code"], "PM")
        XCTAssertEqual(payloadDays[1]["leave_type"], "SICK")

        // Same date with same leave_type is rejected, but AM + PM with different leave_type is allowed
        let dupSameTypeDays = [
            LeaveDraftDayInput(leaveDate: "2026-11-02", sessionCode: "AM", leaveType: "ANNUAL"),
            LeaveDraftDayInput(leaveDate: "2026-11-02", sessionCode: "PM", leaveType: "ANNUAL")
        ]
        XCTAssertNotNil(LeaveContract.validateCreateDraftInput(days: dupSameTypeDays, reason: ""))

        let splitDiffTypeDays = [
            LeaveDraftDayInput(leaveDate: "2026-11-02", sessionCode: "AM", leaveType: "ANNUAL"),
            LeaveDraftDayInput(leaveDate: "2026-11-02", sessionCode: "PM", leaveType: "UNPAID")
        ]
        XCTAssertNil(LeaveContract.validateCreateDraftInput(days: splitDiffTypeDays, reason: "", leaveYear: 2026, availableUnits: 1))

        let autoSplit = LeaveContract.autoAllocateDraftDaysByBalance(
            days: [LeaveDraftDayInput(leaveDate: "2026-11-05", sessionCode: "FULL", leaveType: "ANNUAL")],
            availableUnits: 1
        )
        XCTAssertEqual(autoSplit.count, 2)
        XCTAssertEqual(autoSplit[0].sessionCode, "AM")
        XCTAssertEqual(autoSplit[0].leaveType, "ANNUAL")
        XCTAssertEqual(autoSplit[1].sessionCode, "PM")
        XCTAssertEqual(autoSplit[1].leaveType, "UNPAID")

        // Date range generator (inclusive range + optional skipSundays + reversed range rejection)
        XCTAssertEqual(LeaveContract.nextIsoDateAfter("2026-11-01"), "2026-11-02")
        let rangeResult = LeaveContract.generateDraftDaysFromRange(
            startDateIso: "2026-10-30", // Friday
            endDateIso: "2026-11-02",   // Monday (includes Sunday 2026-11-01)
            leaveType: "ANNUAL",
            skipSundays: true
        )
        XCTAssertNil(rangeResult.errorMessage)
        XCTAssertEqual(rangeResult.days.map(\.leaveDate), ["2026-10-30", "2026-10-31", "2026-11-02"])

        let reversedRange = LeaveContract.generateDraftDaysFromRange(
            startDateIso: "2026-11-05",
            endDateIso: "2026-11-02"
        )
        XCTAssertNotNil(reversedRange.errorMessage)
        XCTAssertTrue(reversedRange.days.isEmpty)

        // 2. Withdraw payload
        let withdrawPayload = LeaveContract.buildWithdrawLeaveRequestPayload(
            expectedRowVersion: 3,
            reason: "Đã thu xếp công việc",
            idempotencyKey: "leave-withdraw-key-1"
        )
        XCTAssertEqual(withdrawPayload["expected_row_version"] as? Int, 3)
        XCTAssertEqual(withdrawPayload["reason"] as? String, "Đã thu xếp công việc")
        XCTAssertEqual(withdrawPayload["idempotency_key"] as? String, "leave-withdraw-key-1")

        // 3. Approver decision validation & payload (`APPROVE`, `REJECT`, `CANCEL_APPROVED`)
        let pendingReq = LeaveRequestProjection(
            requestId: "bbbb1111-2222-4333-8444-555555555555",
            appUserId: "11111111-2222-4333-8444-555555555555",
            status: "PENDING",
            rowVersion: 2
        )
        let approverId = "99999999-2222-4333-8444-555555555555"

        // Self-approval blocked
        let selfCheck = LeaveContract.validateApproverDecisionInput(
            actorAppUserId: pendingReq.appUserId,
            request: pendingReq,
            decision: "APPROVE",
            reason: ""
        )
        XCTAssertFalse(selfCheck.isValid)

        // REJECT allows optional empty reason, but blocks >2000 chars
        let rejectEmpty = LeaveContract.validateApproverDecisionInput(
            actorAppUserId: approverId,
            request: pendingReq,
            decision: "REJECT",
            reason: "   "
        )
        XCTAssertTrue(rejectEmpty.isValid)

        let rejectTooLong = LeaveContract.validateApproverDecisionInput(
            actorAppUserId: approverId,
            request: pendingReq,
            decision: "REJECT",
            reason: String(repeating: "x", count: 2001)
        )
        XCTAssertFalse(rejectTooLong.isValid)
        XCTAssertEqual(rejectTooLong.errorMessage, "Lý do xử lý không được vượt quá 2000 ký tự.")

        let rejectValid = LeaveContract.validateApproverDecisionInput(
            actorAppUserId: approverId,
            request: pendingReq,
            decision: "REJECT",
            reason: "Thiếu nhân sự trực ca"
        )
        XCTAssertTrue(rejectValid.isValid)

        // CANCEL_APPROVED requires APPROVED status and allows optional reason
        let approvedReq = LeaveRequestProjection(
            requestId: "bbbb1111-2222-4333-8444-555555555555",
            appUserId: "11111111-2222-4333-8444-555555555555",
            status: "APPROVED",
            rowVersion: 4
        )
        let cancelEmpty = LeaveContract.validateApproverDecisionInput(
            actorAppUserId: approverId,
            request: approvedReq,
            decision: "CANCEL_APPROVED",
            reason: ""
        )
        XCTAssertTrue(cancelEmpty.isValid)

        let cancelValid = LeaveContract.validateApproverDecisionInput(
            actorAppUserId: approverId,
            request: approvedReq,
            decision: "CANCEL_APPROVED",
            reason: "Nhân sự đi làm lại"
        )
        XCTAssertTrue(cancelValid.isValid)

        let decisionPayload = LeaveContract.buildDecideLeaveRequestPayload(
            decision: "CANCEL_APPROVED",
            expectedRowVersion: 4,
            reason: "Nhân sự đi làm lại",
            idempotencyKey: "leave-decision-key-1"
        )
        XCTAssertEqual(decisionPayload["decision"] as? String, "CANCEL_APPROVED")
        XCTAssertEqual(decisionPayload["expected_row_version"] as? Int, 4)
        XCTAssertEqual(decisionPayload["reason"] as? String, "Nhân sự đi làm lại")
        XCTAssertEqual(decisionPayload["idempotency_key"] as? String, "leave-decision-key-1")

        // Error code mapping
        XCTAssertEqual(
            LeaveContract.errorMessageForCode("LEAVE_INSUFFICIENT_BALANCE"),
            "Số dư Phép năm khả dụng không đủ cho các ngày đăng ký loại Phép năm. Vui lòng chuyển phần ngày vượt sang Nghỉ không lương hoặc loại nghỉ phù hợp."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["LEAVE_ROW_VERSION_CONFLICT"],
            "Dữ liệu vừa được cập nhật bởi thao tác khác. Hệ thống đã làm mới, vui lòng kiểm tra và thử lại."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["AUTH_INVALID_CREDENTIALS"],
            "Sai thông tin đăng nhập. Vui lòng kiểm tra lại tài khoản và mật khẩu."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["AUTH_REQUEST_INVALID"],
            "Vui lòng nhập đầy đủ tài khoản (email) và mật khẩu hợp lệ."
        )
    }

    func testAuthActorParsingAndWorkerDirectoryRowParsing() throws {
        let actorJson: [String: Any] = [
            "app_user_id": "11111111-2222-4333-8444-555555555555",
            "display_name": "Phạm Thị Sâm",
            "capabilities": ["entry_create", "entry_submit", "entry_read"],
            "scopes": [
                ["kind": "team", "project_id": NSNull(), "team_id": "team-1"]
            ]
        ]
        let parsedUser = MiniBiRepository.parseUser(
            actorJson,
            fallbackRoot: ["ok": true, "actor": actorJson],
            fallbackIdentifier: "sampt.td@hrpartner.vn"
        )
        XCTAssertEqual(parsedUser.id, "11111111-2222-4333-8444-555555555555")
        XCTAssertEqual(parsedUser.fullName, "Phạm Thị Sâm")
        XCTAssertEqual(parsedUser.role, "TEAM_LEADER")
        XCTAssertEqual(parsedUser.roleLabel, "Quản lý nhóm")
        // Missing allowed_worker_tabs in /api/auth/session fails closed to []
        XCTAssertEqual(parsedUser.allowedWorkerScopes, [])

        // Merging canonical /api/direct-entry/session with matching app_user_id populates allowedWorkerTabs
        let mergedTabs = MiniBiRepository.parseDirectEntrySessionAllowedWorkerTabs(
            from: [
                "ok": true,
                "actor": [
                    "app_user_id": "11111111-2222-4333-8444-555555555555",
                    "allowed_worker_tabs": ["team", "managed", "recruited"]
                ]
            ],
            expectedAppUserId: parsedUser.id
        )
        XCTAssertEqual(mergedTabs, ["team", "managed", "recruited"])

        let workerRowJson: [String: Any] = [
            "entry_id": "aaaa1111-2222-4333-8444-555555555555",
            "employee_code": "hrp-2026-000123",
            "display_name": "Nguyễn Văn Công",
            "project_id": "LUXSHARE-BG",
            "project_display": "Luxshare Bắc Giang",
            "first_work_date": "2026-10-01",
            "labor_type": "SEASONAL",
            "labor_type_display": "Thời vụ",
            "employment_status": "ON",
            "recruiter_id": "11111111-2222-4333-8444-555555555555",
            "recruiter_display": "Phạm Thị Sâm",
            "payment": [
                "state": "provided",
                "account_number": "190366778899",
                "bank_id": "TECHCOMBANK",
                "account_holder_name": "NGUYEN VAN CONG",
                "version": 1
            ]
        ]
        let parsedWorker = MiniBiRepository.parseWorkerItem(workerRowJson)
        XCTAssertEqual(parsedWorker.maNld, "aaaa1111-2222-4333-8444-555555555555")
        XCTAssertEqual(parsedWorker.employeeCode, "hrp-2026-000123")
        XCTAssertEqual(parsedWorker.displayEmployeeCode, "hrp-2026-000123")
        XCTAssertEqual(parsedWorker.hoTen, "Nguyễn Văn Công")
        XCTAssertEqual(parsedWorker.duAn, "Luxshare Bắc Giang")
        XCTAssertEqual(parsedWorker.nguoiTuyen, "Phạm Thị Sâm")
        XCTAssertEqual(parsedWorker.trangThai, "Đang làm việc")
        XCTAssertEqual(parsedWorker.soTaiKhoan, "190366778899")
        XCTAssertEqual(parsedWorker.nganHang, "TECHCOMBANK")

        // When worker row has UUID entry_id and no employee_code, displayEmployeeCode must be empty (never show UUID)
        let uuidOnlyWorker = MiniBiRepository.parseWorkerItem([
            "entry_id": "23850c6b-7e11-4db3-b97d-63c4b7ff64d9",
            "display_name": "Lý Minh Khôi",
            "employment_status": "ON"
        ])
        XCTAssertEqual(uuidOnlyWorker.maNld, "23850c6b-7e11-4db3-b97d-63c4b7ff64d9")
        XCTAssertEqual(uuidOnlyWorker.displayEmployeeCode, "")

        // Production schema_json parsing (top-level `sections` + `fields` with `field_key`, `section_key`, `options`)
        let prodSchema: [String: Any] = [
            "sections": [
                ["section_key": "general", "label": "Thông tin chung", "sort_order": 1]
            ],
            "fields": [
                [
                    "field_key": "interview_count",
                    "section_key": "general",
                    "label": "Số lượng phỏng vấn",
                    "field_type": "number",
                    "required": true,
                    "sort_order": 1
                ],
                [
                    "field_key": "shift_type",
                    "section_key": "general",
                    "label": "Ca làm việc",
                    "field_type": "single_select",
                    "required": true,
                    "sort_order": 2,
                    "options": [
                        ["option_key": "DAY", "label": "Ca ngày"],
                        ["option_key": "NIGHT", "label": "Ca đêm"]
                    ]
                ],
                [
                    "field_key": "has_issue",
                    "section_key": "general",
                    "label": "Có phát sinh sự cố",
                    "field_type": "boolean",
                    "required": false,
                    "sort_order": 3
                ]
            ]
        ]
        let parsedSections = WorkReportsContract.parseDynamicSections(prodSchema)
        XCTAssertEqual(parsedSections.count, 1)
        XCTAssertEqual(parsedSections[0].title, "Thông tin chung")
        XCTAssertEqual(parsedSections[0].fields.map(\.id), ["interview_count", "shift_type", "has_issue"])
        XCTAssertEqual(parsedSections[0].fields[1].options.map(\.value), ["DAY", "NIGHT"])
        XCTAssertEqual(parsedSections[0].fields[1].options.map(\.label), ["Ca ngày", "Ca đêm"])

        // Empty schema must NOT fabricate fake fields
        XCTAssertTrue(WorkReportsContract.parseDynamicSections(nil).isEmpty)

        // Typed payload builder converts string values according to field types
        let typedPayload = WorkReportsContract.buildTypedPayloadJson(
            formPayload: [
                "interview_count": "15",
                "shift_type": "DAY",
                "has_issue": "true"
            ],
            sections: parsedSections
        )
        XCTAssertEqual((typedPayload["interview_count"] as? NSNumber)?.intValue, 15)
        XCTAssertEqual(typedPayload["shift_type"] as? String, "DAY")
        XCTAssertEqual(typedPayload["has_issue"] as? Bool, true)

        // Daily work-report detail envelope parsing + boolean "Không" (false) validation & mutation body contract
        let detailEnvelope: [String: Any] = [
            "ok": true,
            "data": [
                "obligation": [
                    "obligation_id": "3a420bf0-1111-4222-8333-444455556666",
                    "template_id": "tpl-daily-1",
                    "period_type": "DAILY",
                    "period_key": "2026-10-29",
                    "due_at": "2026-10-29T16:59:59Z",
                    "submission_state": "NOT_STARTED",
                    "submission_version": NSNull(),
                    "version": 1,
                    "is_overdue": false
                ],
                "template": [
                    "template_code": "DAILY_RECRUITER",
                    "display_name": "Báo cáo công việc hằng ngày",
                    "schema_json": [
                        "sections": [
                            ["section_key": "s1", "label": "7h30-9h30", "sort_order": 1]
                        ],
                        "fields": [
                            [
                                "field_key": "guide_contract",
                                "section_key": "s1",
                                "label": "Hướng dẫn người lao động ký cam kết và hợp đồng lao động.",
                                "field_type": "boolean",
                                "required": true,
                                "sort_order": 1
                            ],
                            [
                                "field_key": "support_interview",
                                "section_key": "s1",
                                "label": "Hỗ trợ người lao động trong quá trình phỏng vấn tại hiện trường.",
                                "field_type": "boolean",
                                "required": true,
                                "sort_order": 2
                            ]
                        ]
                    ]
                ],
                "submission": NSNull(),
                "revisions": []
            ]
        ]
        let dataObj = try XCTUnwrap(detailEnvelope["data"] as? [String: Any])
        let obObj = try XCTUnwrap(dataObj["obligation"] as? [String: Any])
        let parsedDetail = WorkReportsAndReportingService.parseObligationItem(obObj, fallbackRoot: dataObj)
        XCTAssertEqual(parsedDetail.obligationIdUuid, "3a420bf0-1111-4222-8333-444455556666")
        XCTAssertEqual(parsedDetail.templateName, "Báo cáo công việc hằng ngày")
        XCTAssertEqual(parsedDetail.periodKey, "2026-10-29")
        XCTAssertEqual(parsedDetail.dueAt, "2026-10-29T16:59:59Z")
        // NOT_STARTED obligation must keep submissionVersion == nil even when obligation.version == 1
        XCTAssertNil(parsedDetail.submissionVersion)
        // Untouched boolean toggles default to "false" ("Không")
        XCTAssertEqual(parsedDetail.formPayload["guide_contract"], "false")
        XCTAssertEqual(parsedDetail.formPayload["support_interview"], "false")
        // Required boolean toggles left at "Không" ("false") must pass submit validation!
        XCTAssertNil(
            WorkReportsContract.validateFormPayloadForSubmit(
                formPayload: parsedDetail.formPayload,
                sections: parsedDetail.sections
            )
        )
        let boolPayloadJson = WorkReportsContract.buildTypedPayloadJson(
            formPayload: ["guide_contract": "false", "support_interview": "true"],
            sections: parsedDetail.sections
        )
        XCTAssertEqual(boolPayloadJson["guide_contract"] as? Bool, false)
        XCTAssertEqual(boolPayloadJson["support_interview"] as? Bool, true)
        let mutationBody = WorkReportsContract.buildSubmissionMutationBody(
            payloadJson: boolPayloadJson,
            expectedVersion: parsedDetail.submissionVersion,
            idempotencyKey: "idem-123"
        )
        XCTAssertEqual(Set(mutationBody.keys), Set(["payload_json", "expected_version", "idempotency_key"]))
        XCTAssertTrue(mutationBody["expected_version"] is NSNull)

        // AttendanceOutboxService deduplication collapses duplicate server history items into 1 entry
        let dupItems: [AttendanceOutboxItem] = (0..<15).map { _ in
            AttendanceOutboxItem(
                localId: "srv-1761708312000",
                userKey: "khanhhv.td",
                idempotencyKey: "srv-1761708312000",
                clientCapturedAt: "2026-10-29T03:25:12.000Z",
                timeSource: AttendanceTimeContract.sourceServerAnchored,
                lat: 21.31381,
                lng: 105.68087,
                photoSha256: "abc",
                photoSizeBytes: 1024,
                status: AttendanceContract.statusSynced,
                attemptCount: 1,
                serverCheckinId: "checkin-uuid-1",
                createdAtEpochMs: 1761708312000
            )
        }
        let deduplicated = AttendanceOutboxService.deduplicateItems(dupItems)
        XCTAssertEqual(deduplicated.count, 1)
        XCTAssertEqual(deduplicated.first?.serverCheckinId, "checkin-uuid-1")

        // Workforce-deep query item contract: all-time requires `mode=deep&range=all`, date-filtered uses `from` & `to`
        let allTimeQuery = WorkReportsAndReportingService.buildWorkforceDeepQueryItems(startDate: "", endDate: "")
        XCTAssertEqual(allTimeQuery, [
            URLQueryItem(name: "mode", value: "deep"),
            URLQueryItem(name: "range", value: "all")
        ])

        let periodQuery = WorkReportsAndReportingService.buildWorkforceDeepQueryItems(
            startDate: "2026-10-01",
            endDate: "2026-10-27"
        )
        XCTAssertEqual(periodQuery, [
            URLQueryItem(name: "mode", value: "deep"),
            URLQueryItem(name: "from", value: "2026-10-01"),
            URLQueryItem(name: "to", value: "2026-10-27")
        ])

        // Navigation menu order: Tổng quan - Báo cáo - Công & Phép - NLĐ - Tuyển dụng (Cấp mới moved inside NLĐ)
        XCTAssertEqual(
            MiniBiNavDestination.mainMenuDestinations,
            [.dashboard, .workReports, .attendance, .workers, .recruitment]
        )
        XCTAssertEqual(
            MiniBiNavDestination.mainMenuDestinations.map(\.titleVi),
            ["Tổng quan", "Báo cáo", "Công & Phép", "NLĐ", "Tuyển dụng"]
        )
        XCTAssertEqual(MiniBiNavDestination.crm.titleVi, "CRM")
        XCTAssertFalse(MiniBiNavDestination.mainMenuDestinations.contains(.newEntry))
        XCTAssertTrue(MiniBiNavDestination.allCases.contains(.newEntry))
        XCTAssertEqual(MiniBiNavDestination.recruitment.screenTitleVi, "Tin tuyển dụng")

        // DirectEntry worker-profile/1.2 row payload contract
        var draftRow = NewWorkerEntryDraft()
        draftRow.hoTen = "Nguyễn Văn A"
        draftRow.soCccd = "034098001234"
        draftRow.ngaySinh = "15/08/1998"
        draftRow.gioiTinh = "Nam"
        draftRow.queQuan = "Thái Bình"
        draftRow.ngayCap = "20/10/2021"
        draftRow.sdt = "0987654321"
        draftRow.duAn = "Luxshare Bắc Giang"
        draftRow.nganhNghe = "Thời vụ"
        draftRow.nguoiTuyen = "Phạm Thị Sâm"
        draftRow.ngayVaoLam = "27/10/2026"
        draftRow.trangThai = "Đang làm"
        draftRow.nganHang = "MB Bank"
        draftRow.soTaiKhoan = "123456789"
        draftRow.ghiChu = "Ghi chú test"
        draftRow.projectId = "LUXSHARE-BG"
        draftRow.recruiterId = "11111111-2222-4333-8444-555555555555"
        draftRow.laborTypeKey = "TEMPORARY"
        draftRow.bankAccountHolder = "NGUYEN VAN A"

        let builtRow = DirectEntryService.shared.buildFullProfileEntryPayload(draftRow)
        XCTAssertEqual(builtRow["project_id"] as? String, "LUXSHARE-BG")
        XCTAssertEqual(builtRow["first_work_date"] as? String, "2026-10-27")
        XCTAssertEqual(builtRow["provider_type"] as? String, "hrp")
        XCTAssertEqual(builtRow["recruiter_id"] as? String, "11111111-2222-4333-8444-555555555555")
        XCTAssertEqual(builtRow["labor_type"] as? String, "TEMPORARY")
        XCTAssertEqual(builtRow["display_name"] as? String, "Nguyễn Văn A")
        let workerDict = try XCTUnwrap(builtRow["worker"] as? [String: Any])
        XCTAssertEqual((workerDict["gender"] as? [String: Any])?["value"] as? String, "MALE")
        XCTAssertEqual((workerDict["national_id"] as? [String: Any])?["value"] as? String, "034098001234")
        XCTAssertEqual((workerDict["date_of_birth"] as? [String: Any])?["value"] as? String, "15/08/1998")
        XCTAssertEqual((workerDict["national_id_issued_place"] as? [String: Any])?["state"] as? String, "omitted")
        let employmentDict = try XCTUnwrap(builtRow["employment"] as? [String: Any])
        XCTAssertEqual(employmentDict["initial_status"] as? String, "ON")
        let paymentDict = try XCTUnwrap(builtRow["payment"] as? [String: Any])
        XCTAssertEqual(paymentDict["bank_name"] as? String, "MB Bank")
        XCTAssertEqual(paymentDict["account_number"] as? String, "123456789")
        XCTAssertEqual(paymentDict["account_holder_name"] as? String, "NGUYEN VAN A")
    }

    // MARK: - 8. Direct Edit Worker Profile ("Sửa trực tiếp hồ sơ NLĐ") Contract Tests

    func testDirectEditValidationPatchAndLegacyEmployeeCodePreservation() throws {
        let detailJson: [String: Any] = [
            "entry": [
                "entry_id": "entry-uuid-123",
                "version": 3,
                "employee_code": "hrp-2026-001456", // Legacy YYYY format on server
                "display_name": "Nguyễn Văn An",
                "project_id": "proj-uuid-1",
                "project_display": "Công Ty TNHH Techl Vina",
                "first_work_date": "2026-10-30",
                "labor_type": "SEASONAL",
                "labor_type_display": "Thời vụ",
                "recruiter_id": "rec-uuid-1",
                "recruiter_display": "Đỗ Tuấn Anh 1",
                "employment_status": "ON",
                "allowed_actions": [
                    "view": true,
                    "propose_change": true,
                    "direct_edit": true
                ],
                "worker": [
                    "gender": ["state": "provided", "value": "MALE"],
                    "date_of_birth": ["state": "provided", "value": "1995-08-15"],
                    "national_id": ["state": "provided", "value": "034095001234"],
                    "national_id_issued_date": ["state": "omitted"],
                    "national_id_issued_place": ["state": "omitted"],
                    "address": ["state": "provided", "value": "Bắc Ninh"],
                    "phone_number": ["state": "provided", "value": "0988776655"]
                ],
                "payment": [
                    "state": "omitted"
                ],
                "documents": [
                    ["doc_type": "WORKER_PORTRAIT", "has_file": true]
                ]
            ]
        ]

        let baseline = DirectEntryService.parseWorkerEntryDetail(detailJson)
        XCTAssertEqual(baseline.entryIdUuid, "entry-uuid-123")
        XCTAssertEqual(baseline.entryVersion, 3)
        XCTAssertEqual(baseline.maNld, "hrp-2026-001456")
        XCTAssertTrue(baseline.canDirectEdit)
        XCTAssertEqual(baseline.ngaySinh, "15/08/1995")
        XCTAssertEqual(baseline.ngayVaoLam, "30/10/2026")

        // When user only adds bank info without touching legacy employee_code `hrp-2026-001456`:
        // 1. Validation MUST pass (do not block unchanged legacy employee_code!)
        // 2. Patch MUST NOT include `employee_code`, only `payment`
        var form = DirectEntryService.buildDirectEditFormInput(from: baseline)
        form.chuTaiKhoan = "NGUYEN VAN AN"
        form.soTaiKhoan = "1903667788"
        form.nganHang = "Techcombank"
        form.isCustomBank = false

        let validationErrors = DirectEntryService.validateDirectEditFormFields(baseline: baseline, input: form)
        XCTAssertTrue(validationErrors.isEmpty, "Unexpected validation errors: \(validationErrors)")

        let patch = DirectEntryService.buildDirectEditPatch(baseline: baseline, input: form)
        XCTAssertNil(patch["employee_code"])
        let paymentPatch = try XCTUnwrap(patch["payment"] as? [String: Any])
        XCTAssertEqual(paymentPatch["state"] as? String, "provided")
        XCTAssertEqual(paymentPatch["bank_name"] as? String, "Techcombank")
        XCTAssertEqual(paymentPatch["account_number"] as? String, "1903667788")
        XCTAssertEqual(paymentPatch["account_holder_name"] as? String, "NGUYEN VAN AN")

        // When user modifies employee_code to an invalid format -> validation catches `employee_code`
        var badCodeForm = form
        badCodeForm.maNld = "hrp-26-999999"
        let badCodeErrors = DirectEntryService.validateDirectEditFormFields(baseline: baseline, input: badCodeForm)
        XCTAssertNotNil(badCodeErrors["employee_code"])

        // Canonical YYYY format `hrp-2026-000123` is valid under Phase 4 regex `^hrp-\d{4}-\d{6}$`
        var yyyyCodeForm = form
        yyyyCodeForm.maNld = "hrp-2026-000123"
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: baseline, input: yyyyCodeForm).isEmpty)

        // Valid new employee_code `hrp-1026-001456` passes validation and is included in patch
        var validCodeForm = form
        validCodeForm.maNld = "hrp-1026-001456"
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: baseline, input: validCodeForm).isEmpty)
        let validCodePatch = DirectEntryService.buildDirectEditPatch(baseline: baseline, input: validCodeForm)
        XCTAssertEqual(validCodePatch["employee_code"] as? String, "hrp-1026-001456")

        // VietQR Bank Catalog search & initial resolution
        XCTAssertGreaterThanOrEqual(VietQrBankCatalog.banks.count, 55)
        let resolvedKnown = VietQrBankCatalog.resolveForInitialValue(bankId: nil, bankName: "Techcombank")
        XCTAssertEqual(resolvedKnown.bankId, "TCB")
        XCTAssertEqual(resolvedKnown.bankName, "Techcombank")

        let resolvedCustom = VietQrBankCatalog.resolveForInitialValue(bankId: nil, bankName: "Ngân hàng Nông Thôn X")
        XCTAssertNil(resolvedCustom.bankId)
        XCTAssertEqual(resolvedCustom.bankName, "Ngân hàng Nông Thôn X")
    }

    // MARK: - 9. Salary Advance ("Ứng lương" for QLDA) Contract Tests

    func testSalaryAdvanceContractAuthorityFilteringEligibilityAndPayload() throws {
        // 1. QLDA Entry button visibility
        let pmContext = SalaryAdvanceContract.parseContextResponse([
            "data": [
                "app_user_id": "pm-1",
                "display_name": "QLDA Bắc Giang",
                "is_project_manager": true,
                "managed_projects": [
                    [
                        "project_id": "proj-1",
                        "display_name": "Luxshare Bắc Giang",
                        "active": true,
                        "has_active_accountant": true
                    ]
                ]
            ]
        ])
        XCTAssertTrue(SalaryAdvanceContract.canShowPmSalaryAdvanceEntry(pmContext))

        let nonPmContext = SalaryAdvanceContract.parseContextResponse([
            "data": [
                "app_user_id": "rec-1",
                "is_project_manager": false,
                "managed_projects": []
            ]
        ])
        XCTAssertFalse(SalaryAdvanceContract.canShowPmSalaryAdvanceEntry(nonPmContext))

        // 2. Worker filtering & eligibility reasons
        let workersPage = SalaryAdvanceContract.parseProjectWorkersPage([
            "data": [
                "project_id": "proj-1",
                "workers": [
                    [
                        "worker_entry_id": "w-eligible",
                        "employee_code": "hrp-1026-000001",
                        "display_name": "Nguyễn Hợp Lệ",
                        "employment_status": "ON",
                        "provider_type": "hrp",
                        "recruiter_display_name": "Phạm Thị Sâm",
                        "first_work_date": "2026-10-01",
                        "has_portrait": true,
                        "is_eligible": true,
                        "ineligible_reasons": [],
                        "bank_transfer_eligible": true,
                        "advance_30d_summary": ["total_count": 1, "total_amount_vnd": "1500000"]
                    ],
                    [
                        "worker_entry_id": "w-ineligible-hrp",
                        "employee_code": "hrp-1026-000002",
                        "display_name": "Trần Trùng CCCD",
                        "employment_status": "ON",
                        "provider_type": "hrp",
                        "has_portrait": false,
                        "is_eligible": false,
                        "ineligible_reasons": ["WORKER_DUPLICATE_CCCD", "WORKER_PORTRAIT_MISSING"],
                        "bank_transfer_eligible": false,
                        "bank_ineligible_reason": "BANK_ACCOUNT_NOT_SELF_OWNED"
                    ],
                    [
                        "worker_entry_id": "w-off",
                        "employee_code": "hrp-1026-000003",
                        "display_name": "Lê Đã Nghỉ",
                        "employment_status": "OFF",
                        "provider_type": "hrp"
                    ],
                    [
                        "worker_entry_id": "w-vendor",
                        "employee_code": "hrp-1026-000004",
                        "display_name": "Phạm Vendor Tuyển",
                        "employment_status": "ON",
                        "provider_type": "vendor"
                    ]
                ],
                "next_cursor": "cursor-2",
                "has_more": true
            ]
        ])

        let selectable = SalaryAdvanceContract.filterSelectableProjectWorkers(workersPage.workers)
        // OFF and VENDOR workers must be hidden; HRP workers (both eligible and ineligible) are retained
        XCTAssertEqual(selectable.map(\.workerEntryId), ["w-eligible", "w-ineligible-hrp"])

        let ineligibleDesc = SalaryAdvanceContract.describeWorkerEligibility(selectable[1])
        XCTAssertFalse(ineligibleDesc.isEligible)
        let ineligibleReasonText = try XCTUnwrap(ineligibleDesc.blockingMessage)
        XCTAssertTrue(ineligibleReasonText.contains("trùng CCCD"))
        XCTAssertTrue(ineligibleReasonText.contains("ảnh chân dung"))

        let bankDesc = SalaryAdvanceContract.describeWorkerBankTransferEligibility(selectable[1])
        XCTAssertFalse(bankDesc.canUseBankTransfer)
        let bankReasonText = try XCTUnwrap(bankDesc.blockingMessage)
        XCTAssertTrue(bankReasonText.contains("chính chủ"))

        // 3. Create request payload & History parsing
        XCTAssertEqual(SalaryAdvanceContract.normalizePositiveVndInput("2.500.000"), "2500000")
        XCTAssertNil(SalaryAdvanceContract.normalizePositiveVndInput("0"))

        let reqPayload = try SalaryAdvanceContract.buildCreateRequestPayload(
            projectId: "proj-1",
            workerEntryId: "w-eligible",
            requestedAmountRaw: "2000000",
            paymentMethod: "BANK_TRANSFER",
            initialContent: "  Ứng lương tuần 1  ",
            idempotencyKey: "idem-sa-123456"
        )
        XCTAssertEqual(reqPayload["project_id"] as? String, "proj-1")
        XCTAssertEqual(reqPayload["worker_entry_id"] as? String, "w-eligible")
        XCTAssertEqual(reqPayload["requested_amount_vnd"] as? String, "2000000")
        XCTAssertEqual(reqPayload["payment_method"] as? String, "BANK_TRANSFER")
        XCTAssertEqual(reqPayload["initial_content"] as? String, "Ứng lương tuần 1")
        XCTAssertEqual(reqPayload["idempotency_key"] as? String, "idem-sa-123456")

        let historyResp = SalaryAdvanceContract.parseWorkerHistoryResponse([
            "data": [
                "worker_entry_id": "w-eligible",
                "worker_employee_code": "hrp-1026-000001",
                "worker_display_name": "Nguyễn Hợp Lệ",
                "period_mode": "LAST_30_DAYS",
                "total_count": 2,
                "total_amount_vnd": "3500000",
                "items": [
                    [
                        "request_id": "SA-202610-0001",
                        "created_at": "2026-10-30T03:00:00Z",
                        "requested_amount_vnd": "1500000",
                        "payment_method": "CASH",
                        "request_state": "OPEN",
                        "project_display_name": "Luxshare Bắc Giang",
                        "initial_content": "Ứng tiền ăn ở"
                    ]
                ],
                "next_cursor": "hist-cursor-2",
                "has_more": true
            ]
        ])
        XCTAssertEqual(historyResp.totalCount, 2)
        XCTAssertEqual(historyResp.totalAmountVnd, "3500000")
        XCTAssertEqual(historyResp.items.first?.requestId, "SA-202610-0001")
        XCTAssertTrue(historyResp.hasMore)

        // 4. Portrait in `entry.worker_portrait.current` (outside `entry.documents`) must populate `WORKER_PORTRAIT` in `detail.documents`
        let prodEntryWithPortraitCurrent: [String: Any] = [
            "entry": [
                "entry_id": "entry-uuid-portrait-1",
                "version": 4,
                "employee_code": "hrp-2026-002072",
                "project_id": "proj-dkt",
                "recruiter_id": "09a6060b-3c44-4a1e-8b5c-fab2dd1ccb13",
                "worker_details": [
                    "display_name": "Nguyễn Duy Minh Anh",
                    "national_id": ["state": "provided", "value": "026208007813"]
                ],
                "worker_portrait": [
                    "current": [
                        "document_id": "doc-portrait-uuid-99",
                        "version": 2,
                        "upload_status": "READY"
                    ]
                ],
                "documents": [
                    [
                        "document_id": "doc-front-uuid-1",
                        "document_type": "CCCD_FRONT",
                        "upload_status": "READY",
                        "version": 1
                    ],
                    [
                        "document_id": "doc-back-uuid-2",
                        "document_type": "CCCD_BACK",
                        "upload_status": "READY",
                        "version": 1
                    ]
                ]
            ]
        ]
        let parsedWithPortrait = DirectEntryService.parseWorkerEntryDetail(prodEntryWithPortraitCurrent)
        XCTAssertEqual(parsedWithPortrait.hoTen, "Nguyễn Duy Minh Anh")
        XCTAssertEqual(
            parsedWithPortrait.portraitPreviewPath,
            "/api/direct-entry/entries/entry-uuid-portrait-1/documents/doc-portrait-uuid-99/preview"
        )
        let portraitDoc = parsedWithPortrait.documents.first(where: { $0.docType == "WORKER_PORTRAIT" })
        XCTAssertNotNil(portraitDoc)
        XCTAssertEqual(portraitDoc?.hasFile, true)
        XCTAssertEqual(
            portraitDoc?.previewPath,
            "/api/direct-entry/entries/entry-uuid-portrait-1/documents/doc-portrait-uuid-99/preview"
        )

        // 5. Accent-insensitive worker search & Request Detail / Attention evaluation
        XCTAssertTrue(
            SalaryAdvanceContract.matchesWorkerSearchQuery(
                worker: selectable[0],
                query: "nguyen hop le",
                eligibilityFilter: "ELIGIBLE"
            )
        )
        XCTAssertFalse(
            SalaryAdvanceContract.matchesWorkerSearchQuery(
                worker: selectable[0],
                query: "nguyen hop le",
                eligibilityFilter: "INELIGIBLE"
            )
        )
    }

    // MARK: - 9. Attendance Explanation ("Giải trình chấm công") & Time Source Display Label Contract Tests

    func testAttendanceExplanationAndTimeSourceContract() throws {
        // 1. Time source display label in Vietnamese ("Máy chủ BI" instead of raw "SERVER_ANCHORED")
        XCTAssertEqual(AttendanceTimeContract.timeSourceDisplayLabel("SERVER_ANCHORED"), "Máy chủ BI")
        XCTAssertEqual(AttendanceTimeContract.timeSourceDisplayLabel("server_anchored"), "Máy chủ BI")
        XCTAssertEqual(AttendanceTimeContract.timeSourceDisplayLabel(""), "Máy chủ BI")
        XCTAssertEqual(AttendanceTimeContract.timeSourceDisplayLabel("DEVICE_CLOCK_UNVERIFIED"), "Giờ thiết bị")

        // 2. Dynamic slots (3 slots and 6 slots — never hardcoded to 4 or 5) & overview parsing
        let empId = "11111111-2222-4333-8444-555555555555"
        let leaderId = "99999999-2222-4333-8444-555555555555"
        let slot2Checkins: [[String: Any]] = [
            [
                "checkin_id": "chk-2",
                "sequence_in_day": 2,
                "captured_at": "2026-11-03T04:25:00Z",
                "captured_at_local": "2026-11-03 11:25:00",
                "time_local": "11:25",
                "time_verified": true,
                "assigned_slot_code": "SLOT_2",
                "delta_minutes": 25,
                "over_grace_minutes": 10,
                "deviation_status": "LATE",
                "distance_target_kind": "PROJECT",
                "distance_status": "IN_RANGE",
                "distance_meters": 42
            ]
        ]
        let slot6Explanation: [String: Any] = [
            "explanation_id": "exp-slot-6",
            "status": "PENDING",
            "original_slot_status": "MISSING",
            "reason": "Đi hỗ trợ ứng viên tại nhà máy",
            "submitted_at": "2026-11-03T10:30:00Z",
            "submitted_at_local": "03/11/2026 17:30",
            "decision_note": "",
            "row_version": 1
        ]
        var sixSlotsJson: [[String: Any]] = []
        for idx in 1...6 {
            let origStatus: String = idx == 2 ? "OUT_OF_GRACE" : (idx == 6 ? "MISSING" : "ON_TIME")
            let effStatus: String = idx == 2 ? "OUT_OF_GRACE" : (idx == 6 ? "EXPLAINED_PENDING" : "ON_TIME")
            var slotDict: [String: Any] = [
                "slot_code": "SLOT_\(idx)",
                "slot_index": idx,
                "slot_label": "Mốc #\(idx)",
                "session_code": idx <= 3 ? "AM" : "PM",
                "target_time": String(format: "%02d:00", 7 + idx * 2),
                "grace_before_minutes": 15,
                "grace_after_minutes": 15,
                "is_leave_covered": false,
                "original_slot_status": origStatus,
                "slot_status": effStatus,
                "eligible_for_explanation": idx == 2,
                "checkins": idx == 2 ? slot2Checkins : []
            ]
            if idx == 6 {
                slotDict["explanation"] = slot6Explanation
            }
            sixSlotsJson.append(slotDict)
        }

        let overviewItemJson: [String: Any] = [
            "explanation_id": "exp-slot-6",
            "app_user_id": empId,
            "requester": [
                "app_user_id": empId,
                "display_name": "Nhân viên Thực Địa",
                "login_id": "nv01",
                "personnel_code": "NV-01"
            ],
            "business_date": "2026-11-03",
            "slot_code": "SLOT_6",
            "slot_label": "Mốc #6",
            "session_code": "PM",
            "target_time": "19:00",
            "grace_before_minutes": 15,
            "grace_after_minutes": 15,
            "original_slot_status": "MISSING",
            "status": "PENDING",
            "reason": "Đi hỗ trợ ứng viên tại nhà máy",
            "route_kind": "TEAM_LEADER",
            "unit_kind_snapshot": "RECRUITMENT",
            "routed_team": [
                "team_id": "team-1",
                "team_code": "TD_BAC",
                "team_name": "Tuyển dụng Miền Bắc"
            ],
            "submitted_at": "2026-11-03T10:30:00Z",
            "submitted_at_local": "03/11/2026 17:30",
            "row_version": 1,
            "can_decide": false,
            "actual_checkins": [Any](),
            "events": [
                [
                    "event_id": "ev-1",
                    "event_type": "SUBMITTED",
                    "actor_app_user_id": empId,
                    "actor_display_name": "Nhân viên Thực Địa",
                    "to_status": "PENDING",
                    "note": "Đi hỗ trợ ứng viên tại nhà máy",
                    "created_at_local": "03/11/2026 17:30"
                ]
            ]
        ]
        let overviewDataJson: [String: Any] = [
            "viewer": [
                "app_user_id": empId,
                "can_submit_explanation": true,
                "can_approve_explanations": false,
                "is_shared_non_employee": false,
                "is_full_admin": false,
                "is_bod": false
            ],
            "routing": [
                "route_kind": "TEAM_LEADER",
                "unit_kind": "RECRUITMENT",
                "primary_approver": [
                    "app_user_id": leaderId,
                    "display_name": "Trưởng nhóm Tuyển dụng",
                    "login_id": "leader01",
                    "personnel_code": "TL-01",
                    "account_enabled": true
                ],
                "team_id": "team-1",
                "team_code": "TD_BAC",
                "team_name": "Tuyển dụng Miền Bắc",
                "profile_configured": true
            ],
            "today_local": "2026-11-03",
            "selected_date": "2026-11-03",
            "day_evaluation": [
                "business_date": "2026-11-03",
                "policy_profile_id_used": "77777777-3333-4444-8555-666666666666",
                "policy_profile_code_used": "KHOI_TD_MB",
                "policy_profile_name_used": "Khối Tuyển dụng Miền Bắc",
                "policy_is_default_used": false,
                "policy_version_used": 3,
                "slots": sixSlotsJson
            ],
            "pagination": [
                "limit": 50,
                "offset": 0,
                "total_rows": 1
            ],
            "items": [overviewItemJson]
        ]
        let overviewJson: [String: Any] = [
            "ok": true,
            "data": overviewDataJson
        ]

        guard case .success(let overview, _) = AttendanceExplanationContract.parseMyExplanationsOverview(overviewJson) else {
            XCTFail("Expected parseMyExplanationsOverview to succeed")
            return
        }
        XCTAssertEqual(overview.dayEvaluation.slots.count, 6)
        XCTAssertEqual(overview.dayEvaluation.policyProfileIdUsed, "77777777-3333-4444-8555-666666666666")
        XCTAssertEqual(overview.dayEvaluation.policyProfileCodeUsed, "KHOI_TD_MB")
        XCTAssertEqual(overview.dayEvaluation.policyProfileNameUsed, "Khối Tuyển dụng Miền Bắc")
        XCTAssertFalse(overview.dayEvaluation.policyIsDefaultUsed)
        XCTAssertEqual(overview.dayEvaluation.policyVersionUsed, 3)
        XCTAssertEqual(overview.dayEvaluation.resolvedProfileBadgeLabel(), "Khung giờ: Khối Tuyển dụng Miền Bắc v3 (6 mốc)")
        XCTAssertEqual(overview.routing.primaryApprover?.resolvedDisplayName(), "Trưởng nhóm Tuyển dụng")
        XCTAssertTrue(overview.dayEvaluation.slots[1].eligibleForExplanation)
        XCTAssertFalse(overview.dayEvaluation.slots[0].eligibleForExplanation)
        XCTAssertEqual(overview.dayEvaluation.slots[5].explanation?.explanationId, "exp-slot-6")
        XCTAssertEqual(
            AttendanceExplanationContract.formatDeviationBadge(overview.dayEvaluation.slots[1].checkins[0]),
            "Muộn 10p"
        )

        // 3. Submit input validation
        XCTAssertNil(
            AttendanceExplanationContract.validateSubmitInput(
                businessDate: "2026-11-03",
                slotCode: "SLOT_2",
                reason: "Kẹt xe đường cao tốc",
                todayLocal: "2026-11-03"
            )
        )
        XCTAssertEqual(
            AttendanceExplanationContract.validateSubmitInput(
                businessDate: "2026-11-04",
                slotCode: "SLOT_2",
                reason: "Kẹt xe đường cao tốc",
                todayLocal: "2026-11-03"
            ),
            AttendanceExplanationContract.errorMessagesVi["ATTENDANCE_EXPLANATION_DATE_FUTURE"]
        )
        XCTAssertEqual(
            AttendanceExplanationContract.validateSubmitInput(
                businessDate: "2026-11-03",
                slotCode: "SLOT_99",
                reason: "Kẹt xe đường cao tốc",
                todayLocal: "2026-11-03"
            ),
            AttendanceExplanationContract.errorMessagesVi["ATTENDANCE_EXPLANATION_SLOT_INVALID"]
        )
        XCTAssertEqual(
            AttendanceExplanationContract.validateSubmitInput(
                businessDate: "2026-11-03",
                slotCode: "SLOT_2",
                reason: "ab",
                todayLocal: "2026-11-03"
            ),
            AttendanceExplanationContract.errorMessagesVi["ATTENDANCE_EXPLANATION_REASON_INVALID"]
        )

        // 4. Approval inbox parsing & decision validation (authority, self-approval forbidden, conflict detection)
        let inboxJson: [String: Any] = [
            "ok": true,
            "data": [
                "viewer": [
                    "app_user_id": leaderId,
                    "can_approve_explanations": true,
                    "is_full_admin": false,
                    "is_bod": false
                ],
                "pagination": [
                    "limit": 50,
                    "offset": 0,
                    "total_rows": 1,
                    "pending_count": 1
                ],
                "items": [
                    [
                        "explanation_id": "exp-slot-6",
                        "app_user_id": empId,
                        "requester": [
                            "app_user_id": empId,
                            "display_name": "Nhân viên Thực Địa",
                            "login_id": "nv01",
                            "personnel_code": "NV-01"
                        ],
                        "business_date": "2026-11-03",
                        "slot_code": "SLOT_6",
                        "slot_label": "Mốc #6",
                        "session_code": "PM",
                        "target_time": "19:00",
                        "grace_before_minutes": 15,
                        "grace_after_minutes": 15,
                        "original_slot_status": "MISSING",
                        "status": "PENDING",
                        "reason": "Đi hỗ trợ ứng viên tại nhà máy",
                        "row_version": 2,
                        "can_decide": true
                    ]
                ]
            ]
        ]

        guard case .success(let inbox, _) = AttendanceExplanationContract.parseApprovalInbox(inboxJson) else {
            XCTFail("Expected parseApprovalInbox to succeed")
            return
        }
        XCTAssertTrue(inbox.viewer.canApproveExplanations)
        XCTAssertEqual(inbox.pagination.pendingCount, 1)
        let inboxItem = try XCTUnwrap(inbox.items.first)
        XCTAssertTrue(inboxItem.canDecide)
        XCTAssertEqual(inboxItem.rowVersion, 2)

        // Self-approval forbidden
        XCTAssertEqual(
            AttendanceExplanationContract.validateDecisionInput(
                actorAppUserId: empId,
                item: inboxItem,
                decision: "APPROVE",
                decisionNote: "Tự duyệt"
            ),
            AttendanceExplanationContract.errorMessagesVi["ATTENDANCE_EXPLANATION_SELF_APPROVAL_FORBIDDEN"]
        )
        // Authorized leader can approve/reject
        XCTAssertNil(
            AttendanceExplanationContract.validateDecisionInput(
                actorAppUserId: leaderId,
                item: inboxItem,
                decision: "APPROVE",
                decisionNote: "Xác nhận đi dự án hợp lệ"
            )
        )
        XCTAssertNil(
            AttendanceExplanationContract.validateDecisionInput(
                actorAppUserId: leaderId,
                item: inboxItem,
                decision: "REJECT",
                decisionNote: nil
            )
        )

        // Conflict detection & BackendHttpClient error dictionary
        XCTAssertTrue(AttendanceExplanationContract.isConflictError(httpStatus: 409, errorCode: "ATTENDANCE_EXPLANATION_VERSION_CONFLICT"))
        XCTAssertTrue(AttendanceExplanationContract.isConflictError(httpStatus: 400, errorCode: "ATTENDANCE_EXPLANATION_ALREADY_SUBMITTED"))
        XCTAssertFalse(AttendanceExplanationContract.isConflictError(httpStatus: 403, errorCode: "ATTENDANCE_EXPLANATION_DECIDE_DENIED"))
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["ATTENDANCE_EXPLANATION_VERSION_CONFLICT"],
            "Giải trình đã được cập nhật bởi phiên làm việc khác. Dữ liệu đã được tải lại."
        )
    }

    func testAttendanceBeautyFilterPresetsAndPersistence() throws {
        let suiteName = "com.aistudio.minibi.tests.beauty.\(UUID().uuidString)"
        let customDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { customDefaults.removePersistentDomain(forName: suiteName) }

        // Default preset when none saved is .natural ("Tự nhiên")
        XCTAssertEqual(AttendanceBeautyFilter.loadSavedPreset(defaults: customDefaults), .natural)
        XCTAssertEqual(AttendanceBeautyPreset.allCases.count, 6)
        XCTAssertEqual(AttendanceBeautyPreset.original.labelVi, "Gốc")
        XCTAssertEqual(AttendanceBeautyPreset.natural.labelVi, "Tự nhiên")
        XCTAssertEqual(AttendanceBeautyPreset.brightSmooth.labelVi, "Sáng mịn")
        XCTAssertEqual(AttendanceBeautyPreset.rosy.labelVi, "Hồng hào")
        XCTAssertEqual(AttendanceBeautyPreset.clearGlow.labelVi, "Trong trẻo")
        XCTAssertEqual(AttendanceBeautyPreset.backlightHdr.labelVi, "Ngược sáng")

        AttendanceBeautyFilter.savePreset(.brightSmooth, defaults: customDefaults)
        XCTAssertEqual(AttendanceBeautyFilter.loadSavedPreset(defaults: customDefaults), .brightSmooth)

        // Default intensity when none saved is 0.80 (80%)
        XCTAssertEqual(AttendanceBeautyFilter.loadSavedIntensity(defaults: customDefaults), 0.80, accuracy: 0.001)
        AttendanceBeautyFilter.saveIntensity(0.65, defaults: customDefaults)
        XCTAssertEqual(AttendanceBeautyFilter.loadSavedIntensity(defaults: customDefaults), 0.65, accuracy: 0.001)

        let rawJpeg = try makeSolidTestJpeg(
            color: UIColor(red: 0.72, green: 0.56, blue: 0.48, alpha: 1.0),
            size: CGSize(width: 240, height: 320)
        )

        let originalOutput = AttendanceBeautyFilter.apply(to: rawJpeg, preset: .original, intensity: 1.0, maxDimensionPx: 1600)
        let zeroIntensityOutput = AttendanceBeautyFilter.apply(to: rawJpeg, preset: .brightSmooth, intensity: 0.0, maxDimensionPx: 1600)
        let naturalOutput = AttendanceBeautyFilter.apply(to: rawJpeg, preset: .natural, intensity: 0.85, maxDimensionPx: 1600)
        let brightSmoothOutput = AttendanceBeautyFilter.apply(to: rawJpeg, preset: .brightSmooth, intensity: 0.85, maxDimensionPx: 1600)
        let rosyOutput = AttendanceBeautyFilter.apply(to: rawJpeg, preset: .rosy, intensity: 0.85, maxDimensionPx: 1600)
        let clearGlowOutput = AttendanceBeautyFilter.apply(to: rawJpeg, preset: .clearGlow, intensity: 0.85, maxDimensionPx: 1600)
        let backlightHdrOutput = AttendanceBeautyFilter.apply(to: rawJpeg, preset: .backlightHdr, intensity: 0.85, maxDimensionPx: 1600)

        for output in [originalOutput, zeroIntensityOutput, naturalOutput, brightSmoothOutput, rosyOutput, clearGlowOutput, backlightHdrOutput] {
            XCTAssertFalse(output.isEmpty)
            let img = try XCTUnwrap(UIImage(data: output))
            XCTAssertEqual(img.size.width, 240, accuracy: 1.0)
            XCTAssertEqual(img.size.height, 320, accuracy: 1.0)
        }

        // Beautified presets should transform the mid-tone skin color compared to original, while 0% intensity matches original
        let originalSha = AttendanceContract.computeSha256Hex(originalOutput)
        let zeroIntensitySha = AttendanceContract.computeSha256Hex(zeroIntensityOutput)
        let naturalSha = AttendanceContract.computeSha256Hex(naturalOutput)
        let brightSmoothSha = AttendanceContract.computeSha256Hex(brightSmoothOutput)
        let rosySha = AttendanceContract.computeSha256Hex(rosyOutput)
        let clearGlowSha = AttendanceContract.computeSha256Hex(clearGlowOutput)
        let backlightHdrSha = AttendanceContract.computeSha256Hex(backlightHdrOutput)

        XCTAssertEqual(originalSha, zeroIntensitySha)
        XCTAssertNotEqual(originalSha, naturalSha)
        XCTAssertNotEqual(originalSha, brightSmoothSha)
        XCTAssertNotEqual(originalSha, rosySha)
        XCTAssertNotEqual(originalSha, clearGlowSha)
        XCTAssertNotEqual(originalSha, backlightHdrSha)

        // Verify live camera CIImage pipeline with cached face bounding boxes
        let inputCI = try XCTUnwrap(CIImage(data: rawJpeg))
        let liveOutputCI = AttendanceBeautyFilter.applyToCIImage(
            inputCI,
            preset: .clearGlow,
            intensity: 0.80,
            detectFaceLandmarks: false,
            cachedFaceBoundingBoxes: [CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)]
        )
        XCTAssertEqual(liveOutputCI.extent.width, inputCI.extent.width, accuracy: 1.0)
        XCTAssertEqual(liveOutputCI.extent.height, inputCI.extent.height, accuracy: 1.0)
    }

    @MainActor
    func testAttendanceOutboxRecoversStaleUploadingAndPendingCount() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("hrpbi_outbox_recovery_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let stuckUploadingItem = AttendanceOutboxItem(
            localId: "stuck-uploading-1",
            userKey: "thuynb.td",
            idempotencyKey: "stuck-uploading-1",
            clientCapturedAt: "2026-11-06T01:07:07.000Z",
            timeSource: AttendanceTimeContract.sourceServerAnchored,
            lat: 21.32016,
            lng: 105.67860,
            accuracyM: 26.9,
            photoSha256: "abc123",
            photoSizeBytes: 1024,
            status: AttendanceContract.statusUploading,
            createdAtEpochMs: 1_762_391_227_000
        )
        let retryableItem = AttendanceOutboxItem(
            localId: "retryable-2",
            userKey: "thuynb.td",
            idempotencyKey: "retryable-2",
            clientCapturedAt: "2026-11-06T01:10:00.000Z",
            timeSource: AttendanceTimeContract.sourceServerAnchored,
            lat: 21.32016,
            lng: 105.67860,
            accuracyM: 18.0,
            photoSha256: "def456",
            photoSizeBytes: 1024,
            status: AttendanceContract.statusFailedRetryable,
            createdAtEpochMs: 1_762_391_400_000
        )

        let outboxUrl = tempDir.appendingPathComponent("attendance_outbox_v1.json")
        let encoded = try JSONEncoder().encode([stuckUploadingItem, retryableItem])
        try encoded.write(to: outboxUrl, options: .atomic)

        let service = AttendanceOutboxService(customStorageDirectory: tempDir)
        let loaded = service.listItemsForUser(userKey: "thuynb.td")
        XCTAssertEqual(loaded.count, 2)
        // Stuck UPLOADING item must be recovered to FAILED_RETRYABLE so flushRetryableOutbox picks it up
        XCTAssertTrue(loaded.allSatisfy { $0.status == AttendanceContract.statusFailedRetryable })
        XCTAssertEqual(service.pendingCountForUser(userKey: "thuynb.td"), 2)

        let vm = MiniBiViewModel(attendanceOutboxService: service)
        vm.attendanceOutboxItems = loaded
        XCTAssertEqual(vm.attendancePendingCount, 2)
    }

    // MARK: - 10. Fail-Closed Worker Tabs & Authorization Regression Tests

    private struct RecordedMockRequest {
        let url: String
        let method: String
        let headers: [String: String]
        let bodyString: String
    }

    private final class MockURLProtocol: URLProtocol {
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

    private func makeMockHttpClient() -> BackendHttpClient {
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.authz.\(UUID().uuidString)")
        let cookieStore = KeychainCookieStore(keychain: keychain)
        return BackendHttpClient(
            baseUrl: "https://bi.hrpartner.vn",
            cookieStore: cookieStore,
            enforceHttps: true,
            protocolClasses: [MockURLProtocol.self]
        )
    }

    @MainActor
    func testRegression1_AllowedWorkerTabsEmptyFiresZeroWorkerCatalogOrSalaryRequests() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let body: String
            if path == "/api/auth/session" {
                body = """
                {"ok":true,"actor":{"app_user_id":"22222222-3333-4444-8555-666666666666","display_name":"Phạm Thành Luân","capabilities":["entry_read"],"scopes":[{"kind":"own","reference":"self"}]}}
                """
            } else if path == "/api/direct-entry/session" {
                body = """
                {"ok":true,"actor":{"app_user_id":"22222222-3333-4444-8555-666666666666","allowed_worker_tabs":[]}}
                """
            } else {
                body = """
                {"ok":true,"data":[]}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo1.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let meRes = await repo.fetchCurrentUser()
        guard case .success(let user, _) = meRes else {
            XCTFail("Expected fetchCurrentUser to succeed")
            return
        }
        XCTAssertEqual(user.safeAllowedWorkerTabs, [])

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        vm.onAuthenticatedSessionEstablished(user: user)
        XCTAssertTrue(vm.visibleWorkerTabs.isEmpty)
        XCTAssertEqual(vm.selectedWorkerScope, "")

        // Navigating to .workers or calling loadWorkers / loadSalaryAdvanceContext must be blocked and fire zero requests
        vm.navigateTo(.workers)
        XCTAssertEqual(vm.currentDestination, .attendance)
        await vm.loadWorkers(resetPage: true)
        await vm.loadSalaryAdvanceContext()

        let urls = MockURLProtocol.recordedUrls()
        XCTAssertTrue(urls.contains(where: { $0.contains("/api/direct-entry/session") }))
        XCTAssertFalse(urls.contains(where: { $0.contains("/api/direct-entry/workers") }))
        XCTAssertFalse(urls.contains(where: { $0.contains("/api/direct-entry/catalog") }))
        XCTAssertFalse(urls.contains(where: { $0.contains("/api/salary-advance/context") }))
    }

    @MainActor
    func testRegression2_AllowedWorkerTabsOnlyRecruitedCallsOnlyRecruited() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let body = """
            {"ok":true,"scope":"recruited","items":[],"summary":{"total_workers":4}}
            """
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo2.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        let recruitedUser = MiniBiUser(
            id: "33333333-4444-4555-8666-777777777777",
            username: "recruiter01",
            fullName: "Tuyển Dụng Recruited",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.currentUser = recruitedUser
        vm.isAuthenticated = true
        vm.selectedWorkerScope = vm.visibleWorkerTabs.first?.key ?? ""

        XCTAssertEqual(vm.visibleWorkerTabs.map(\.key), ["recruited"])
        XCTAssertEqual(vm.selectedWorkerScope, "recruited")

        MockURLProtocol.resetRecordedUrls()
        await vm.loadWorkers(resetPage: true)
        await vm.loadSalaryAdvanceContext()

        let urls = MockURLProtocol.recordedUrls()
        let workerUrls = urls.filter { $0.contains("/api/direct-entry/workers") }
        XCTAssertEqual(workerUrls.count, 1)
        XCTAssertTrue(workerUrls[0].contains("scope=recruited"))
        XCTAssertFalse(urls.contains(where: { $0.contains("/api/direct-entry/catalog") }))
        XCTAssertFalse(urls.contains(where: { $0.contains("/api/salary-advance/context") }))
    }

    func testRegression3_MissingOrMalformedAllowedWorkerTabsFailsClosedToEmpty() throws {
        let userId = "11111111-2222-4333-8444-555555555555"

        // Missing or NSNull -> []
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs(nil), [])
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs(NSNull()), [])

        // Wrong type (String, Dict, Number) -> []
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs("managed"), [])
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs(["managed": true]), [])
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs(123), [])

        // Non-string element or duplicate element -> []; unknown scope -> skipped while preserving canonical entries
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs(["managed", 123]), [])
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs(["managed", "unknown_scope"]), ["managed"])
        XCTAssertEqual(MiniBiRepository.parseAllowedWorkerTabs(["recruited", "recruited"]), [])

        // Valid canonical list -> preserved in order
        XCTAssertEqual(
            MiniBiRepository.parseAllowedWorkerTabs(["managed", "recruited", "team"]),
            ["managed", "recruited", "team"]
        )

        // Mismatched app_user_id in /api/direct-entry/session -> []
        XCTAssertEqual(
            MiniBiRepository.parseDirectEntrySessionAllowedWorkerTabs(
                from: [
                    "ok": true,
                    "actor": [
                        "app_user_id": "99999999-2222-4333-8444-555555555555",
                        "allowed_worker_tabs": ["managed", "recruited"]
                    ]
                ],
                expectedAppUserId: userId
            ),
            []
        )

        // Legacy `allowed_worker_scopes` field on user object is ignored -> fails closed to []
        let legacyActor = MiniBiRepository.parseUser([
            "app_user_id": userId,
            "display_name": "Legacy Actor",
            "allowed_worker_scopes": ["all", "team", "managed", "recruited"],
            "scopes": [["kind": "all"]]
        ])
        XCTAssertEqual(legacyActor.safeAllowedWorkerTabs, [])
    }

    @MainActor
    func testRegression4_Http403DoesNotTriggerFallbackRequestToNextScope() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let body = """
            {"ok":false,"code":"WORKER_DIRECTORY_DENIED","message":"Không có quyền truy cập phạm vi này."}
            """
            let resp = HTTPURLResponse(url: url, statusCode: 403, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo4.\(UUID().uuidString)"))

        // Even when requesting scope="all" or "managed" that returns 403, repo.fetchWorkers must NOT probe team/managed/recruited!
        let res = await repo.fetchWorkers(scope: "all")
        if case .success = res {
            XCTFail("Expected 403 failure")
        }
        let workerUrls = MockURLProtocol.recordedUrls().filter { $0.contains("/api/direct-entry/workers") }
        XCTAssertEqual(workerUrls.count, 1)
        XCTAssertTrue(workerUrls[0].contains("scope=all"))
        XCTAssertFalse(workerUrls.contains(where: { $0.contains("scope=team") }))
        XCTAssertFalse(workerUrls.contains(where: { $0.contains("scope=managed") }))
        XCTAssertFalse(workerUrls.contains(where: { $0.contains("scope=recruited") }))
    }

    @MainActor
    func testRegression5_LogoutAndLoginDifferentAccountDoesNotReuseCachedPermissions() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let body = """
            {"ok":true,"data":[]}
            """
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo5.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )

        // 1. Establish session for Account A (`["managed", "recruited"]`)
        let userA = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "pm.user",
            fullName: "Quản Lý PM",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["managed", "recruited"]
        )
        vm.onAuthenticatedSessionEstablished(user: userA)
        vm.workers = [WorkerItem(maNld: "w-1", hoTen: "Công Nhân Cũ")]
        XCTAssertEqual(vm.visibleWorkerTabs.map(\.key), ["managed", "recruited"])
        XCTAssertEqual(vm.selectedWorkerScope, "managed")

        // 2. Logout -> clears user, visibleWorkerTabs, selectedWorkerScope, and cached workers
        await vm.performLogout()
        XCTAssertNil(vm.currentUser)
        XCTAssertTrue(vm.visibleWorkerTabs.isEmpty)
        XCTAssertEqual(vm.selectedWorkerScope, "")
        XCTAssertTrue(vm.workers.isEmpty)

        // 3. Establish session for Account B (`allowed_worker_tabs = []`)
        MockURLProtocol.resetRecordedUrls()
        let userB = MiniBiUser(
            id: "bbbb2222-3333-4444-8555-666666666666",
            username: "luanpt",
            fullName: "Phạm Thành Luân",
            permissions: ["entry_read"],
            allowedWorkerTabs: []
        )
        vm.onAuthenticatedSessionEstablished(user: userB)
        XCTAssertTrue(vm.visibleWorkerTabs.isEmpty)
        XCTAssertEqual(vm.selectedWorkerScope, "")
        XCTAssertTrue(vm.workers.isEmpty)

        await vm.loadWorkers(resetPage: true)
        let urls = MockURLProtocol.recordedUrls()
        XCTAssertFalse(urls.contains(where: { $0.contains("/api/direct-entry/workers") }))
    }

    @MainActor
    func testRegression6_UploaderTabCallsSubmissionsNeverWorkersOrExportScopeAll() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let body: String
            if path == "/api/direct-entry/submissions" {
                body = """
                {"ok":true,"items":[{"submission_id":"aaaa1111-2222-4333-8444-555555555555","state":"SUBMITTED","entry_count":3,"created_at":"2026-11-08T08:00:00Z"}],"has_more":true,"next_cursor":"cur-2"}
                """
            } else if path == "/api/direct-entry/workers" {
                body = """
                {"ok":true,"scope":"managed","items":[{"entry_id":"eeee1111-2222-4333-8444-555555555555","employee_code":"HRP001","display_name":"Nguyễn Văn A"}],"summary":{"total_workers":1}}
                """
            } else {
                body = """
                {"ok":true,"data":[]}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo6.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )

        // Case A: allowed_worker_tabs = ["uploader", "managed"]
        // Round 6: "uploader" no longer creates a tab on WorkersScreen; only directory scopes ("managed") are visible.
        let uploaderAndManagedUser = MiniBiUser(
            id: "11112222-3333-4444-8555-666666666666",
            username: "uploader.pm",
            fullName: "Người Nhập Hộ & QLDA",
            permissions: ["entry_read", "submission_read"],
            allowedWorkerTabs: ["uploader", "managed"]
        )
        vm.currentUser = uploaderAndManagedUser
        vm.isAuthenticated = true
        XCTAssertEqual(vm.visibleWorkerTabs.map(\.key), ["managed"])
        XCTAssertEqual(vm.visibleWorkerTabs.map(\.label), ["Dự án quản lý"])

        // Forcing selectedWorkerScope = "uploader" on WorkersScreen must fail closed without calling workers API
        vm.selectedWorkerScope = "uploader"
        await vm.loadWorkers(resetPage: true)
        XCTAssertTrue(vm.workers.isEmpty)
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/workers") }))

        // Direct submission history service used inside "Cấp mới" ("Lịch sử") still works independently
        await vm.refreshOwnSubmissions(reset: true)
        XCTAssertEqual(vm.ownSubmissions.count, 1)
        XCTAssertTrue(vm.ownSubmissionsHasMore)
        XCTAssertEqual(vm.ownSubmissionsNextCursor, "cur-2")

        // Attempting to export while on uploader or calling fetchWorkers(scope: "uploader") directly must fail closed
        let directFetchUploader = await repo.fetchWorkers(scope: "uploader")
        if case .success = directFetchUploader {
            XCTFail("Expected fetchWorkers(scope: uploader) to fail closed")
        }
        let exportUploader = await repo.exportWorkersExcel(scope: "uploader")
        if case .success = exportUploader {
            XCTFail("Expected exportWorkersExcel(scope: uploader) to fail closed and never convert to scope=all")
        }

        // Switching to "managed" calls workers?scope=managed
        vm.selectedWorkerScope = "managed"
        await vm.loadWorkers(resetPage: true)
        XCTAssertEqual(vm.workers.count, 1)

        // Case B: allowed_worker_tabs = ["uploader"] only -> visibleWorkerTabs is empty and loadWorkers fires zero requests
        MockURLProtocol.resetRecordedUrls()
        let uploaderOnlyUser = MiniBiUser(
            id: "22223333-4444-4555-8666-777777777777",
            username: "uploader.only",
            fullName: "Chỉ Nhập Hộ",
            permissions: ["entry_read", "submission_read"],
            allowedWorkerTabs: ["uploader"]
        )
        vm.currentUser = uploaderOnlyUser
        vm.selectedWorkerScope = ""
        XCTAssertTrue(vm.visibleWorkerTabs.isEmpty)
        await vm.loadWorkers(resetPage: true)
        XCTAssertEqual(vm.selectedWorkerScope, "")

        let allUrls = MockURLProtocol.recordedUrls()
        XCTAssertFalse(allUrls.contains(where: { $0.contains("scope=uploader") }))
        XCTAssertFalse(allUrls.contains(where: { $0.contains("/api/direct-entry/workers") }))
        XCTAssertFalse(allUrls.contains(where: { $0.contains("/api/direct-entry/workers/export") }))
    }

    @MainActor
    func testRegression7_CatalogAndNewEntryNavigationPermissions() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let body = """
            {"ok":true,"projects":[{"project_id":"p1","display_name":"Dự án A"}],"recruiters":[],"banks":[],"labor_types":[]}
            """
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo7.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )

        // 1. luanpt (`allowed_worker_tabs=[]`), recruited-only, and uploader-only:
        //    neither canLoadDirectEntryCatalog (`entry_create || entry_own`) nor canAccessNewWorkerEntry (`entry_create && submission_create`)
        let unauthorizedAccounts: [MiniBiUser] = [
            MiniBiUser(id: "u-luanpt", username: "luanpt", fullName: "Phạm Thành Luân", permissions: ["entry_read"], allowedWorkerTabs: []),
            MiniBiUser(id: "u-recruited", username: "rec01", fullName: "Tuyển Dụng 01", permissions: ["entry_read"], allowedWorkerTabs: ["recruited"]),
            MiniBiUser(id: "u-uploader", username: "up01", fullName: "Nhập Hộ 01", permissions: ["entry_read", "submission_read", "submission_create"], allowedWorkerTabs: ["uploader"])
        ]

        for account in unauthorizedAccounts {
            XCTAssertFalse(account.canLoadDirectEntryCatalog, "Expected \(account.username) not to have catalog permission")
            XCTAssertFalse(account.canAccessNewWorkerEntry, "Expected \(account.username) not to access Cấp mới")

            vm.currentUser = account
            vm.isAuthenticated = true
            vm.currentDestination = .dashboard

            // Attempt navigateTo(.newEntry) and notification navigation to Cấp mới
            vm.navigateTo(.newEntry)
            XCTAssertEqual(vm.currentDestination, .dashboard)

            let notifItem = AppNotificationItem(
                id: 1,
                title: "Cấp mới",
                body: "Mở cấp mới",
                type: "DIRECT_ENTRY",
                isRead: false,
                createdAt: "2026-11-08T08:00:00Z",
                targetRoute: "/direct-entry"
            )
            await vm.handleNotificationTap(notifItem)
            XCTAssertNotEqual(vm.currentDestination, .newEntry)

            await vm.loadDirectEntryAssigneeOptions(force: true)
        }

        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/catalog") }))

        // 2. Account with `entry_own` ONLY -> can read catalog (`entry_create || entry_own`), but CANNOT enter Cấp mới (`entry_create && submission_create`)
        let entryOwnOnly = MiniBiUser(
            id: "u-entry-own",
            username: "own01",
            fullName: "Own 01",
            permissions: ["entry_own"],
            allowedWorkerTabs: ["recruited"]
        )
        XCTAssertTrue(entryOwnOnly.canLoadDirectEntryCatalog)
        XCTAssertFalse(entryOwnOnly.canAccessNewWorkerEntry)
        vm.currentUser = entryOwnOnly
        vm.navigateTo(.newEntry)
        XCTAssertEqual(vm.currentDestination, .dashboard)

        // 3. Account with `entry_create && submission_create` -> CAN enter Cấp mới and CAN load catalog
        let fullCreator = MiniBiUser(
            id: "u-creator",
            username: "creator01",
            fullName: "Creator 01",
            permissions: ["entry_create", "submission_create"],
            allowedWorkerTabs: ["uploader"]
        )
        XCTAssertTrue(fullCreator.canLoadDirectEntryCatalog)
        XCTAssertTrue(fullCreator.canAccessNewWorkerEntry)
        vm.currentUser = fullCreator
        vm.navigateTo(.newEntry)
        XCTAssertEqual(vm.currentDestination, .newEntry)
        await vm.loadDirectEntryAssigneeOptions(force: true)
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/catalog") }))
    }

    @MainActor
    func testRegression8_NullUserFailClosedAndDelayedResponseFromAccountABlockedAfterSwitchToAccountB() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [
            "/api/direct-entry/catalog": 0.25,
            "/api/salary-advance/context": 0.25,
            "/api/direct-entry/workers": 0.25
        ]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let body: String
            if path == "/api/direct-entry/catalog" {
                body = """
                {"ok":true,"projects":[{"project_id":"proj-a","display_name":"Dự án Tài Khoản A"}],"recruiters":[],"banks":[],"labor_types":[]}
                """
            } else if path == "/api/salary-advance/context" {
                body = """
                {"ok":true,"actor":{"app_user_id":"aaaa1111-2222-4333-8444-555555555555","display_name":"Account A","is_project_manager":true,"managed_projects":[{"project_id":"proj-a","project_code":"PA","project_name":"Dự án A","is_active_assignment":true,"has_active_accountant":true}]}}
                """
            } else if path == "/api/direct-entry/workers" {
                body = """
                {"ok":true,"scope":"managed","items":[{"entry_id":"w-a-1","employee_code":"A001","display_name":"Công Nhân Của A"}],"summary":{"total_workers":1}}
                """
            } else {
                body = """
                {"ok":true,"data":[]}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo8.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )

        // 1. Null user must fail closed and fire 0 requests
        vm.currentUser = nil
        vm.isAuthenticated = false
        await vm.loadDirectEntryAssigneeOptions(force: true)
        await vm.loadSalaryAdvanceContext(force: true)
        await vm.loadWorkers(resetPage: true)
        XCTAssertTrue(MockURLProtocol.recordedUrls().isEmpty)

        // 2. Login Account A and launch delayed requests
        let userA = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "account.a",
            fullName: "Account A",
            permissions: ["entry_create", "submission_create"],
            allowedWorkerTabs: ["managed"]
        )
        vm.currentUser = userA
        vm.isAuthenticated = true
        vm.selectedWorkerScope = "managed"

        let taskCatalogA = Task { await vm.loadDirectEntryAssigneeOptions(force: true) }
        let taskSalaryA = Task { await vm.loadSalaryAdvanceContext(force: true) }
        let taskWorkersA = Task { await vm.loadWorkers(resetPage: true) }

        // Give Account A requests 50ms to start in-flight
        try await Task.sleep(nanoseconds: 50_000_000)

        // Switch session to Account B (`luanpt` with no permissions) BEFORE Account A responses return
        let userB = MiniBiUser(
            id: "bbbb2222-3333-4444-8555-666666666666",
            username: "luanpt",
            fullName: "Account B",
            permissions: ["entry_read"],
            allowedWorkerTabs: []
        )
        vm.onAuthenticatedSessionEstablished(user: userB)

        _ = await (taskCatalogA.value, taskSalaryA.value, taskWorkersA.value)
        try await Task.sleep(nanoseconds: 300_000_000)

        // Verify Account A's delayed responses NEVER committed into Account B's state
        XCTAssertEqual(vm.currentUser?.id, userB.id)
        XCTAssertTrue(vm.directEntryOptions.catalogProjects.isEmpty)
        XCTAssertNil(vm.salaryAdvanceContext)
        XCTAssertTrue(vm.workers.isEmpty)
    }

    @MainActor
    func testRegression9_OpeningWorkersCallsSalaryAdvanceContextExactlyOnceAndDeduplicatesLifecycle() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [
            "/api/salary-advance/context": 0.10,
            "/api/direct-entry/workers": 0.10
        ]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let body: String
            if path == "/api/salary-advance/context" {
                body = """
                {"ok":true,"actor":{"app_user_id":"aaaa1111-2222-4333-8444-555555555555","display_name":"PM User","is_project_manager":true,"managed_projects":[{"project_id":"p1","project_code":"P1","project_name":"Dự án 1","is_active_assignment":true,"has_active_accountant":true}]}}
                """
            } else {
                body = """
                {"ok":true,"scope":"managed","items":[],"summary":{"total_workers":0}}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo9.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        let pmUser = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "pm.user",
            fullName: "PM User",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["managed", "recruited"]
        )
        vm.currentUser = pmUser
        vm.isAuthenticated = true
        vm.selectedWorkerScope = "managed"

        // Simulate simultaneous navigateTo(.workers) + WorkersScreen.onAppear + overlapping loadWorkers/loadSalaryAdvanceContext calls
        vm.navigateTo(.workers)
        async let c1: Void = vm.loadSalaryAdvanceContext()
        async let c2: Void = vm.loadSalaryAdvanceContext()
        async let w1: Void = vm.loadWorkers(resetPage: true)
        async let w2: Void = vm.loadWorkers(resetPage: true)
        _ = await (c1, c2, w1, w2)

        let urls = MockURLProtocol.recordedUrls()
        let salaryContextUrls = urls.filter { $0.contains("/api/salary-advance/context") }
        let workerUrls = urls.filter { $0.contains("/api/direct-entry/workers") }
        XCTAssertEqual(salaryContextUrls.count, 1, "Expected /api/salary-advance/context to be called exactly once")
        XCTAssertEqual(workerUrls.count, 1, "Expected overlapping loadWorkers(resetPage: true) to coalesce into 1 request")
    }

    @MainActor
    func testRegression10_PT409VersionConflictReloadsLatestVersionPreservesDraftAndUsesNewIdempotencyKey() async throws {
        MockURLProtocol.resetRecordedUrls()
        let entryId = "11111111-2222-4333-8444-555555555555"
        var privilegedEditAttempt = 0

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"
            if path.hasSuffix("/privileged-edit") && method == "POST" {
                privilegedEditAttempt += 1
                if privilegedEditAttempt == 1 {
                    let body = """
                    {"ok":false,"code":"CONFLICT","message":"Phiên bản hồ sơ đã cũ."}
                    """
                    let resp = HTTPURLResponse(url: url, statusCode: 409, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                    return (resp, Data(body.utf8))
                } else {
                    let body = """
                    {"ok":true,"entry":{"entry_id":"\(entryId)","version":4,"employee_code":"hrp-1126-000009","display_name":"Nguyễn Văn Mới","project_id":"p1","project_display":"Dự án 1","recruiter_id":"22222222-3333-4444-8555-666666666666","recruiter_display":"Tuyển 1","labor_type":"OFFICIAL","first_work_date":"2026-11-01","employment_status":"ON","national_id":"001200012345","allowed_actions":{"view":true,"direct_edit":true}}}
                    """
                    let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                    return (resp, Data(body.utf8))
                }
            } else if path.contains("/api/direct-entry/entries/\(entryId)") && method == "GET" {
                let ver = privilegedEditAttempt >= 2 ? 4 : 3
                let name = privilegedEditAttempt >= 2 ? "Nguyễn Văn Mới" : "Nguyễn Văn Cũ"
                let body = """
                {"ok":true,"entry":{"entry_id":"\(entryId)","version":\(ver),"employee_code":"hrp-1126-000009","display_name":"\(name)","project_id":"p1","project_display":"Dự án 1","recruiter_id":"22222222-3333-4444-8555-666666666666","recruiter_display":"Tuyển 1","labor_type":"OFFICIAL","first_work_date":"2026-11-01","employment_status":"ON","national_id":"001200012345","allowed_actions":{"view":true,"direct_edit":true}}}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else {
                let body = """
                {"ok":true,"items":[]}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            }
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo10.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "admin01",
            fullName: "Quản Trị Viên",
            permissions: ["entry_read", "entry_direct_edit"],
            allowedWorkerTabs: ["managed"]
        )
        vm.isAuthenticated = true
        vm.directEditBaselineDetail = WorkerEntryDetail(
            entryId: entryId,
            version: 1,
            projectId: "p1",
            projectDisplay: "Dự án 1",
            firstWorkDate: "2026-11-01",
            employeeCode: "hrp-1126-000009",
            recruiterId: "22222222-3333-4444-8555-666666666666",
            recruiterDisplay: "Tuyển 1",
            providerType: "hrp",
            laborType: "OFFICIAL",
            laborTypeDisplay: "Chính thức",
            displayName: "Nguyễn Văn Cũ",
            gender: "MALE",
            dateOfBirth: "1995-01-01",
            nationalId: "001200012345",
            nationalIdIssuedAt: "2021-01-01",
            address: "Hà Nội",
            phone: "0912345678",
            employmentStatus: "ON",
            employmentEffectiveDate: "2026-11-01",
            canDirectEdit: true
        )

        var userDraftForm = DirectEntryService.buildDirectEditFormInput(from: vm.directEditBaselineDetail!)
        userDraftForm.hoTen = "Nguyễn Văn Mới"

        // 1. First submit hits HTTP 409 CONFLICT -> must NOT blind retry, must reload server version (v3), and show conflict message
        await vm.submitDirectEditProfileAndDocuments(form: userDraftForm, stagedFiles: [:])
        let postReqsAfterFirst = MockURLProtocol.recordedRequests().filter { $0.url.contains("/privileged-edit") }
        XCTAssertEqual(postReqsAfterFirst.count, 1, "Must not blind-retry mutation on 409")
        XCTAssertTrue(postReqsAfterFirst[0].bodyString.contains("\"expected_entry_version\":1"))
        XCTAssertEqual(vm.directEditBaselineDetail?.entryVersion, 3, "Must reload latest version from server on 409")
        XCTAssertNotNil(vm.directEditErrorMessage)
        // User's draft form remains untouched ("Nguyễn Văn Mới")
        XCTAssertEqual(userDraftForm.hoTen, "Nguyễn Văn Mới")

        // 2. User reviews and confirms re-submitting -> sends refreshed expected_entry_version (3) and a NEW Idempotency-Key
        var completed = false
        await vm.submitDirectEditProfileAndDocuments(form: userDraftForm, stagedFiles: [:]) {
            completed = true
        }
        let postReqsAfterSecond = MockURLProtocol.recordedRequests().filter { $0.url.contains("/privileged-edit") }
        XCTAssertEqual(postReqsAfterSecond.count, 2)
        XCTAssertTrue(postReqsAfterSecond[1].bodyString.contains("\"expected_entry_version\":3"))
        let firstIdempKey = postReqsAfterFirst[0].headers["Idempotency-Key"] ?? ""
        let secondIdempKey = postReqsAfterSecond[1].headers["Idempotency-Key"] ?? ""
        XCTAssertFalse(firstIdempKey.isEmpty)
        XCTAssertFalse(secondIdempKey.isEmpty)
        XCTAssertNotEqual(firstIdempKey, secondIdempKey, "Re-submission after 409 must use a fresh Idempotency-Key")
        XCTAssertTrue(completed)
        XCTAssertNil(vm.directEditErrorMessage)
    }

    @MainActor
    func testRegression11_StalePaginationAndOpenDirectEditAcrossSessionsDiscarded() async throws {
        MockURLProtocol.resetRecordedUrls()
        let entryIdA = "aaaa1111-1111-4222-8333-444444444444"
        MockURLProtocol.pathDelaySec = [
            "/api/direct-entry/workers": 0.25,
            "/api/direct-entry/entries/\(entryIdA)": 0.25,
            "/api/direct-entry/submissions": 0.25
        ]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let body: String
            if path.contains("/api/direct-entry/entries/\(entryIdA)") {
                body = """
                {"ok":true,"entry":{"entry_id":"\(entryIdA)","version":2,"employee_code":"hrp-1126-000101","display_name":"Chi Tiết Của A","project_id":"p1","project_display":"Dự án A","recruiter_id":"22222222-3333-4444-8555-666666666666","recruiter_display":"Tuyển A","labor_type":"OFFICIAL","first_work_date":"2026-11-01","employment_status":"ON","national_id":"001200012345","allowed_actions":{"view":true,"direct_edit":true}}}
                """
            } else if path == "/api/direct-entry/workers" {
                body = """
                {"ok":true,"scope":"managed","items":[{"entry_id":"\(entryIdA)","employee_code":"hrp-1126-000101","display_name":"Công Nhân Trang 2 Của A"}],"summary":{"total_workers":2}}
                """
            } else if path == "/api/direct-entry/submissions" {
                body = """
                {"ok":true,"items":[{"submission_id":"bbbb1111-2222-4333-8444-555555555555","state":"SUBMITTED","entry_count":2,"created_at":"2026-11-08T08:00:00Z"}],"has_more":false,"next_cursor":null}
                """
            } else {
                body = """
                {"ok":true,"items":[]}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo11.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        let userA = MiniBiUser(
            id: "aaaa0011-2222-4333-8444-555555555555",
            username: "account.a",
            fullName: "Account A",
            permissions: ["entry_read", "entry_direct_edit", "submission_read"],
            allowedWorkerTabs: ["managed", "uploader"]
        )
        vm.currentUser = userA
        vm.isAuthenticated = true
        vm.selectedWorkerScope = "managed"
        vm.workersPage = 2
        vm.ownSubmissionsNextCursor = "cur-a-2"
        vm.ownSubmissionsHasMore = true
        // Pre-populate catalog so openDirectEdit goes straight to fetchWorkerEntryDetail
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "p1", displayName: "Dự án A")]
        )

        let workerRowA = WorkerItem(maNld: entryIdA, hoTen: "Công Nhân A", canDirectEdit: true)
        let taskWorkersPage2A = Task { await vm.loadWorkers(resetPage: false) }
        let taskSubmissionsMoreA = Task { await vm.loadMoreOwnSubmissions() }
        let taskOpenDirectEditA = Task { await vm.openDirectEdit(workerRowA) }

        try await Task.sleep(nanoseconds: 50_000_000)

        // Switch session to Account B before Account A's pagination and openDirectEdit complete
        let userB = MiniBiUser(
            id: "bbbb0011-2222-4333-8444-555555555555",
            username: "luanpt",
            fullName: "Account B",
            permissions: ["entry_read"],
            allowedWorkerTabs: []
        )
        vm.onAuthenticatedSessionEstablished(user: userB)

        _ = await (taskWorkersPage2A.value, taskSubmissionsMoreA.value, taskOpenDirectEditA.value)
        try await Task.sleep(nanoseconds: 300_000_000)

        XCTAssertEqual(vm.currentUser?.id, userB.id)
        XCTAssertTrue(vm.workers.isEmpty, "Account B workers must not contain page 2 data from Account A")
        XCTAssertTrue(vm.ownSubmissions.isEmpty, "Account B ownSubmissions must not contain appended items from Account A")
        XCTAssertNil(vm.directEditWorkerTarget, "Account B directEditWorkerTarget must remain nil")
        XCTAssertNil(vm.directEditBaselineDetail, "Account B directEditBaselineDetail must remain nil")
        XCTAssertFalse(vm.isLoadingWorkers)
        XCTAssertFalse(vm.isLoadingOwnSubmissions)
        XCTAssertFalse(vm.directEditLoadingDetail)
    }

    @MainActor
    func testRegression12_StalePT409ReloadAcrossSessionsDiscarded() async throws {
        MockURLProtocol.resetRecordedUrls()
        let entryIdA = "aaaa1212-2222-4333-8444-555555555555"
        let obligationIdA = "dddd1212-2222-4333-8444-555555555555"
        // Delay the GET reload endpoints triggered after 409 CONFLICT
        MockURLProtocol.pathDelaySec = [
            "/api/direct-entry/entries/\(entryIdA)": 0.25,
            "/api/work-reports/obligations/\(obligationIdA)": 0.25
        ]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"
            if path.hasSuffix("/privileged-edit") && method == "POST" {
                let body = """
                {"ok":false,"code":"CONFLICT","message":"Version conflict"}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 409, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path.contains("/api/direct-entry/entries/\(entryIdA)") && method == "GET" {
                let body = """
                {"ok":true,"entry":{"entry_id":"\(entryIdA)","version":9,"employee_code":"hrp-1126-000109","display_name":"Hồ Sơ Mới Của A","project_id":"p1","project_display":"Dự án 1","recruiter_id":"22222222-3333-4444-8555-666666666666","recruiter_display":"Tuyển 1","labor_type":"OFFICIAL","first_work_date":"2026-11-01","employment_status":"ON","national_id":"001200012345","allowed_actions":{"view":true,"direct_edit":true}}}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path.contains("/api/work-reports/submissions/\(obligationIdA)/submit") && method == "POST" {
                let body = """
                {"ok":false,"code":"WORK_REPORT_VERSION_CONFLICT","message":"Obligation conflict"}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 409, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path.contains("/api/work-reports/obligations/\(obligationIdA)") && method == "GET" {
                let body = """
                {"ok":true,"obligation":{"obligation_id":"\(obligationIdA)","template_name":"Báo Cáo Của A v9","obligation_status":"ACTIVE","submission_state":"DRAFT","submission_version":9,"is_overdue":false}}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else {
                let body = """
                {"ok":true,"items":[]}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            }
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo12.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        let userA = MiniBiUser(
            id: "aaaa0012-2222-4333-8444-555555555555",
            username: "account.a",
            fullName: "Account A",
            permissions: ["entry_read", "entry_direct_edit", "document_upload"],
            allowedWorkerTabs: ["managed"]
        )
        vm.currentUser = userA
        vm.isAuthenticated = true
        vm.directEditBaselineDetail = WorkerEntryDetail(
            entryId: entryIdA,
            version: 1,
            projectId: "p1",
            projectDisplay: "Dự án 1",
            firstWorkDate: "2026-11-01",
            employeeCode: "hrp-1126-000109",
            recruiterId: "22222222-3333-4444-8555-666666666666",
            recruiterDisplay: "Tuyển 1",
            providerType: "hrp",
            laborType: "OFFICIAL",
            laborTypeDisplay: "Chính thức",
            displayName: "Nguyễn Văn Cũ",
            gender: "MALE",
            dateOfBirth: "1995-01-01",
            nationalId: "001200012345",
            nationalIdIssuedAt: "2021-01-01",
            address: "Hà Nội",
            phone: "0912345678",
            employmentStatus: "ON",
            employmentEffectiveDate: "2026-11-01",
            canDirectEdit: true
        )
        vm.selectedObligationEditor = WorkReportsAndReportingService.parseObligationItem([
            "obligation_id": obligationIdA,
            "template_name": "Báo Cáo Của A",
            "obligation_status": "ACTIVE",
            "submission_state": "DRAFT",
            "submission_version": 1,
            "is_overdue": false
        ])

        var draftFormA = DirectEntryService.buildDirectEditFormInput(from: vm.directEditBaselineDetail!)
        draftFormA.hoTen = "Tên Sửa Bởi A"

        // Account A submits direct edit and work report -> both receive immediate 409 CONFLICT and enter delayed GET reload
        let taskDirectEdit409A = Task {
            await vm.submitDirectEditProfileAndDocuments(form: draftFormA, stagedFiles: [:])
        }
        let taskWorkReport409A = Task {
            await vm.submitWorkReportFinal()
        }

        try await Task.sleep(nanoseconds: 60_000_000)

        // Switch session to Account B while Account A's PT409 reload requests are still in-flight
        let userB = MiniBiUser(
            id: "bbbb0012-2222-4333-8444-555555555555",
            username: "luanpt",
            fullName: "Account B",
            permissions: ["entry_read"],
            allowedWorkerTabs: []
        )
        vm.onAuthenticatedSessionEstablished(user: userB)
        vm.dismissBanner()

        _ = await (taskDirectEdit409A.value, taskWorkReport409A.value)
        try await Task.sleep(nanoseconds: 300_000_000)

        XCTAssertEqual(vm.currentUser?.id, userB.id)
        XCTAssertNil(vm.directEditBaselineDetail, "Account B directEditBaselineDetail must not be updated by Account A PT409 reload")
        XCTAssertNil(vm.directEditErrorMessage, "Account B directEditErrorMessage must remain nil")
        XCTAssertNil(vm.selectedObligationEditor, "Account B selectedObligationEditor must not be updated by Account A PT409 reload")
        XCTAssertNil(vm.bannerMessage, "Account B bannerMessage must not show Account A PT409 conflict banner")
    }

    @MainActor
    func testRegression13_NullUserAndMissingDocumentUploadCapabilityMakeZeroNetworkRequests() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [:]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let body = """
            {"ok":true,"items":[]}
            """
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo13.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )

        let entryId = "aaaa1313-2222-4333-8444-555555555555"
        let baseline = WorkerEntryDetail(
            entryId: entryId,
            version: 1,
            projectId: "p1",
            projectDisplay: "Dự án 1",
            firstWorkDate: "2026-11-01",
            employeeCode: "hrp-1126-000113",
            recruiterId: "22222222-3333-4444-8555-666666666666",
            recruiterDisplay: "Tuyển 1",
            providerType: "hrp",
            laborType: "OFFICIAL",
            laborTypeDisplay: "Chính thức",
            displayName: "Nguyễn Văn 13",
            gender: "MALE",
            dateOfBirth: "1995-01-01",
            nationalId: "001200012345",
            nationalIdIssuedAt: "2021-01-01",
            address: "Hà Nội",
            phone: "0912345678",
            employmentStatus: "ON",
            employmentEffectiveDate: "2026-11-01",
            canDirectEdit: true
        )
        let dummyImg = try makeSolidTestJpeg(color: .systemRed, size: CGSize(width: 200, height: 200))
        let attachment = LocalAttachmentItem(fileName: "portrait.jpg", mimeType: "image/jpeg", data: dummyImg)

        // Part 1: currentUser == nil -> openDirectEdit, submitDirectEditProfileAndDocuments, retryDirectEditDocument, uploadWorkerContract make 0 requests
        vm.currentUser = nil
        vm.isAuthenticated = false
        vm.directEditBaselineDetail = baseline
        var modifiedForm = DirectEntryService.buildDirectEditFormInput(from: baseline)
        modifiedForm.hoTen = "Tên Mới Khi Null User"

        await vm.openDirectEdit(WorkerItem(maNld: entryId, hoTen: "Nguyễn Văn 13", canDirectEdit: true))
        await vm.submitDirectEditProfileAndDocuments(
            form: modifiedForm,
            stagedFiles: [DirectEntryContract.docTypeWorkerPortrait: [attachment]]
        )
        await vm.retryDirectEditDocument(
            docType: DirectEntryContract.docTypeWorkerPortrait,
            attachments: [attachment]
        )
        _ = await vm.uploadWorkerContract(maNld: entryId, attachments: [attachment])
        XCTAssertTrue(MockURLProtocol.recordedUrls().isEmpty, "Null user must make 0 network requests")

        // Part 2: User WITHOUT `document_upload` capability -> retryDirectEditDocument, uploadWorkerContract, and doc-only submitDirectEditProfileAndDocuments make 0 requests
        MockURLProtocol.resetRecordedUrls()
        vm.currentUser = MiniBiUser(
            id: "aaaa0013-2222-4333-8444-555555555555",
            username: "nodoc.user",
            fullName: "No Doc Upload",
            permissions: ["entry_read", "entry_direct_edit"],
            allowedWorkerTabs: ["managed"]
        )
        vm.isAuthenticated = true
        vm.directEditBaselineDetail = baseline
        let unchangedForm = DirectEntryService.buildDirectEditFormInput(from: baseline)

        await vm.retryDirectEditDocument(
            docType: DirectEntryContract.docTypeWorkerPortrait,
            attachments: [attachment]
        )
        _ = await vm.uploadWorkerContract(maNld: entryId, attachments: [attachment])
        await vm.submitDirectEditProfileAndDocuments(
            form: unchangedForm,
            stagedFiles: [DirectEntryContract.docTypeWorkerPortrait: [attachment]]
        )
        XCTAssertTrue(MockURLProtocol.recordedUrls().isEmpty, "User without document_upload capability must make 0 document upload requests")
    }

    @MainActor
    func testRegression14_OwnSubmissionsLoadMoreInFlightSupersededByResetAndRapidOpenDirectEditKeepsWorkerB() async throws {
        let entryIdA = "aaaa1414-1111-4333-8444-555555555555"
        let entryIdB = "bbbb1414-2222-4333-8444-555555555555"
        let batchInitialId = "11111414-0000-4333-8444-555555555555"
        let batchOldPage2Id = "22221414-0000-4333-8444-555555555555"
        let batchFresh1Id = "33331414-0000-4333-8444-555555555555"

        MockURLProtocol.resetRecordedUrls()
        // Hold the load-more request (`cursor=cur-old-1`) and Worker A detail (`entries/<entryIdA>`)
        MockURLProtocol.pathDelaySec = [
            "cursor=cur-old-1": 0.5,
            "/api/direct-entry/entries/\(entryIdA)": 0.5
        ]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let fullUrl = url.absoluteString
            let path = url.path
            let body: String
            if path.contains("/api/direct-entry/submissions") {
                if fullUrl.contains("cursor=cur-old-1") {
                    body = """
                    {
                      "ok": true,
                      "items": [
                        {
                          "submission_id": "\(batchOldPage2Id)",
                          "state": "SUBMITTED",
                          "version": 1,
                          "entry_count": 3,
                          "created_at": "2026-11-08T01:00:00Z"
                        }
                      ],
                      "has_more": false,
                      "next_cursor": "cur-old-2"
                    }
                    """
                } else {
                    body = """
                    {
                      "ok": true,
                      "items": [
                        {
                          "submission_id": "\(batchFresh1Id)",
                          "state": "SUBMITTED",
                          "version": 2,
                          "entry_count": 5,
                          "created_at": "2026-11-09T02:00:00Z"
                        }
                      ],
                      "has_more": true,
                      "next_cursor": "cur-fresh-2"
                    }
                    """
                }
            } else if path.contains("/api/direct-entry/entries/\(entryIdA)") {
                body = """
                {
                  "ok": true,
                  "entry": {
                    "entry_id": "\(entryIdA)",
                    "version": 1,
                    "employee_code": "HRP-A14",
                    "display_name": "Hồ Sơ Chậm A",
                    "project_id": "p1",
                    "project_display": "Dự án 1",
                    "employment_status": "ON",
                    "can_direct_edit": true
                  }
                }
                """
            } else if path.contains("/api/direct-entry/entries/\(entryIdB)") {
                body = """
                {
                  "ok": true,
                  "entry": {
                    "entry_id": "\(entryIdB)",
                    "version": 2,
                    "employee_code": "HRP-B14",
                    "display_name": "Hồ Sơ Nhanh B",
                    "project_id": "p1",
                    "project_display": "Dự án 1",
                    "employment_status": "ON",
                    "can_direct_edit": true
                  }
                }
                """
            } else {
                body = """
                {"ok":true,"items":[]}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo14.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa0014-2222-4333-8444-555555555555",
            username: "uploader.14",
            fullName: "Uploader 14",
            permissions: ["entry_read", "entry_direct_edit", "submission_read"],
            allowedWorkerTabs: ["uploader", "managed"]
        )
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "p1", displayName: "Dự án 1")]
        )

        // 1. Seed initial ownSubmissions state with cursor `cur-old-1`
        vm.ownSubmissions = [
            DirectEntryBatchHistoryItem(
                batchId: 1,
                submissionIdUuid: batchInitialId,
                status: "SUBMITTED",
                totalRows: 1,
                approvedRows: 1,
                pendingRows: 0,
                createdAt: "2026-11-08T00:00:00Z"
            )
        ]
        vm.ownSubmissionsNextCursor = "cur-old-1"
        vm.ownSubmissionsHasMore = true

        // Start loadMore (`cursor=cur-old-1`, held for 0.5s) and poll until request actually starts in MockURLProtocol
        let loadMoreTask = Task { await vm.loadMoreOwnSubmissions() }
        try await waitForRecordedUrl(containing: "cursor=cur-old-1")
        XCTAssertEqual(
            vm.ownSubmissions.map(\.submissionIdUuid),
            [batchInitialId],
            "Old loadMore request must be in-flight and not yet completed before reset runs"
        )

        // While loadMore is in-flight, user triggers reset ("Làm mới") -> completes immediately
        await vm.refreshOwnSubmissions(reset: true)
        XCTAssertEqual(vm.ownSubmissions.map(\.submissionIdUuid), [batchFresh1Id])
        XCTAssertEqual(vm.ownSubmissionsNextCursor, "cur-fresh-2")
        XCTAssertTrue(vm.ownSubmissionsHasMore)

        // Wait for the old loadMore response to finish and verify it does NOT append old items or overwrite cursor
        _ = await loadMoreTask.value
        try await Task.sleep(nanoseconds: 550_000_000)

        XCTAssertEqual(vm.ownSubmissions.map(\.submissionIdUuid), [batchFresh1Id], "Stale loadMore response must not append old items after reset")
        XCTAssertEqual(vm.ownSubmissionsNextCursor, "cur-fresh-2", "Stale loadMore response must not overwrite nextCursor of reset list")
        XCTAssertTrue(vm.ownSubmissionsHasMore)
        XCTAssertFalse(vm.isLoadingOwnSubmissions)
        XCTAssertNil(vm.ownSubmissionsErrorMessage)

        // 2. Rapid openDirectEdit(workerA) -> openDirectEdit(workerB) in same session: result must remain workerB
        let workerA = WorkerItem(maNld: entryIdA, hoTen: "Hồ Sơ Chậm A", canDirectEdit: true)
        let workerB = WorkerItem(maNld: entryIdB, hoTen: "Hồ Sơ Nhanh B", canDirectEdit: true)
        let openATask = Task { await vm.openDirectEdit(workerA) }
        try await waitForRecordedUrl(containing: "/api/direct-entry/entries/\(entryIdA)")
        XCTAssertNil(
            vm.directEditBaselineDetail,
            "Slow Worker A detail request must be in-flight and not yet completed before opening Worker B"
        )
        await vm.openDirectEdit(workerB)

        XCTAssertEqual(vm.directEditWorkerTarget?.maNld, entryIdB)
        XCTAssertEqual(vm.directEditBaselineDetail?.entryId, entryIdB)

        _ = await openATask.value
        try await Task.sleep(nanoseconds: 550_000_000)

        XCTAssertEqual(vm.directEditWorkerTarget?.maNld, entryIdB)
        XCTAssertEqual(vm.directEditBaselineDetail?.entryId, entryIdB)
        XCTAssertEqual(vm.directEditBaselineDetail?.displayName, "Hồ Sơ Nhanh B")
    }

    // MARK: - 23. Recruitment Posts Contract, Navigation & Fail-Closed Lifecycle (Section 9)

    func testRecruitmentPostsContractAndNavigationGate() throws {
        // 1-4. Main menu navigation & Cấp mới permission gate
        let fullUser = MiniBiUser(
            id: "aaaa0023-2222-4333-8444-555555555501",
            username: "full.user",
            fullName: "Full User",
            permissions: ["entry_create", "submission_create", "entry_read", "entry_own"],
            allowedWorkerTabs: ["managed", "recruited"]
        )
        let limitedUser = MiniBiUser(
            id: "aaaa0023-2222-4333-8444-555555555502",
            username: "limited.user",
            fullName: "Limited User",
            permissions: ["entry_read"],
            allowedWorkerTabs: []
        )
        XCTAssertEqual(
            MiniBiNavDestination.resolveMainNavigationDestinations(for: fullUser),
            [.dashboard, .workReports, .attendance, .workers, .recruitment]
        )
        XCTAssertEqual(
            MiniBiNavDestination.resolveMainNavigationDestinations(for: limitedUser),
            [.workReports, .attendance, .recruitment]
        )
        XCTAssertFalse(MiniBiNavDestination.resolveMainNavigationDestinations(for: fullUser).contains(.newEntry))
        XCTAssertTrue(fullUser.canAccessNewWorkerEntry)
        XCTAssertFalse(limitedUser.canAccessNewWorkerEntry)

        // 6 & 10. Contract parser, integer VND string formatting, created_by_display_name contact, and fail-closed validation
        let samplePostJson = Self.makeRecruitmentPostJson(
            briefId: "11111111-2222-4333-8444-555555555501",
            projectName: "Luxshare Bắc Giang",
            creatorName: "Nguyễn Người Tạo Tin",
            managerName: "Lê Quản Lý Cấm Hiển Thị"
        )
        let listBody = """
        {
          "ok": true,
          "data": {
            "items": [\(samplePostJson)],
            "page_size": 10,
            "has_more": true,
            "next_cursor": "cur-page-2",
            "snapshot_token": "snap-1"
          }
        }
        """
        let listObj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(listBody.utf8)) as? [String: Any])
        let parsedList = try RecruitmentPostContract.parseListEnvelope(listObj)
        XCTAssertEqual(parsedList.items.count, 1)
        XCTAssertEqual(parsedList.pageSize, 10)
        XCTAssertTrue(parsedList.hasMore)
        XCTAssertEqual(parsedList.nextCursor, "cur-page-2")
        XCTAssertEqual(parsedList.snapshotToken, "snap-1")

        let card = RecruitmentPostContract.toCardViewModel(parsedList.items[0])
        XCTAssertEqual(card.contactPersonDisplay, "Nguyễn Người Tạo Tin")
        XCTAssertFalse(card.contactDisplay.contains("Lê Quản Lý Cấm Hiển Thị"))
        XCTAssertEqual(card.contactPhoneDisplay, "0988111222")
        XCTAssertEqual(card.incomeRangeDisplay, "9.500.000 đ – 14.500.000 đ")
        XCTAssertEqual(card.locationDisplay, "Bắc Giang · KCN Quang Châu")

        let detailBody = """
        {"ok":true,"data":{"post":\(samplePostJson)}}
        """
        let detailObj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(detailBody.utf8)) as? [String: Any])
        let parsedDetail = try RecruitmentPostContract.parseDetailEnvelope(detailObj)
        let detailVm = RecruitmentPostContract.toDetailViewModel(parsedDetail)
        XCTAssertEqual(detailVm.section1General.contactPersonDisplay, "Nguyễn Người Tạo Tin")
        XCTAssertEqual(detailVm.section3CompensationBenefits.baseSalaryVndDisplay, "8.500.000 đ")
        XCTAssertEqual(detailVm.section3CompensationBenefits.seniorityAllowanceVndDisplay, "Chưa cung cấp")

        // Additive unknown keys must be ignored while missing required keys, WITHDRAWN status in feed, or float money string must throw
        var extraKeyItem = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(samplePostJson.utf8)) as? [String: Any])
        extraKeyItem["unexpected_key"] = "allow_additive"
        XCTAssertNoThrow(try RecruitmentPostContract.parseDetailEnvelope(["ok": true, "data": ["post": extraKeyItem]]))
        var missingReqItem = extraKeyItem
        missingReqItem.removeValue(forKey: "status")
        XCTAssertThrowsError(try RecruitmentPostContract.parseDetailEnvelope(["ok": true, "data": ["post": missingReqItem]]))

        var withdrawnItem = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(samplePostJson.utf8)) as? [String: Any])
        withdrawnItem["status"] = "WITHDRAWN"
        withdrawnItem["withdrawn_at"] = "2026-11-10T09:00:00Z"
        withdrawnItem["withdrawn_by_display_name"] = "Admin"
        XCTAssertThrowsError(
            try RecruitmentPostContract.parseListEnvelope([
                "ok": true,
                "data": [
                    "items": [withdrawnItem],
                    "page_size": 10,
                    "has_more": false,
                    "next_cursor": NSNull(),
                    "snapshot_token": "snap-1"
                ]
            ])
        )

        var floatCompItem = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(samplePostJson.utf8)) as? [String: Any])
        var compDict = try XCTUnwrap(floatCompItem["compensation"] as? [String: Any])
        compDict["base_salary_vnd"] = "8500000.5"
        floatCompItem["compensation"] = compDict
        XCTAssertThrowsError(try RecruitmentPostContract.parseDetailEnvelope(["ok": true, "data": ["post": floatCompItem]]))
    }

    @MainActor
    func testRecruitmentPostsPaginationRefreshSnapshotRetry404AndSessionPurge() async throws {
        let brief1 = "11111111-2222-4333-8444-555555555501"
        let brief2 = "11111111-2222-4333-8444-555555555502"
        let briefSlow = "11111111-2222-4333-8444-555555555599"
        var snapshotInvalidMode = false
        var detailNotFoundMode = false
        var listResponseMode = "NORMAL"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [
            "/api/recruitment-posts/\(briefSlow)": 0.4
        ]
        defer { MockURLProtocol.pathDelaySec = [:] }
        MockURLProtocol.requestHandler = { req in
            let url = try XCTUnwrap(req.url)
            let fullUrl = url.absoluteString
            let body: String
            var statusCode = 200

            if fullUrl.contains("/api/recruitment-posts?") {
                if listResponseMode == "FORBIDDEN" {
                    statusCode = 403
                    body = #"{"ok":false,"error":{"code":"ACTOR_NOT_AVAILABLE","message":"Forbidden"}}"#
                } else if listResponseMode == "NOT_FOUND_LIST" {
                    statusCode = 404
                    body = #"{"ok":false,"error":{"code":"NOT_FOUND","message":"Not found"}}"#
                } else if listResponseMode == "UNAVAILABLE_503" {
                    statusCode = 503
                    body = #"{"ok":false,"error":{"code":"RECRUITMENT_POST_UNAVAILABLE","message":"Unavailable"}}"#
                } else if fullUrl.contains("cursor=cur-p2") {
                    if snapshotInvalidMode {
                        statusCode = 400
                        body = #"{"ok":false,"error":{"code":"RECRUITMENT_POST_SNAPSHOT_INVALID","message":"Snapshot invalid"}}"#
                    } else {
                        body = """
                        {
                          "ok": true,
                          "data": {
                            "items": [
                              \(Self.makeRecruitmentPostJson(briefId: brief1, projectName: "Dự Án 1 Trùng", creatorName: "Người Tạo 1", managerName: "Quản Lý")),
                              \(Self.makeRecruitmentPostJson(briefId: brief2, projectName: "Dự Án 2 Mới", creatorName: "Người Tạo 2", managerName: "Quản Lý"))
                            ],
                            "page_size": 10,
                            "has_more": false,
                            "next_cursor": null,
                            "snapshot_token": "snap-p1"
                          }
                        }
                        """
                    }
                } else {
                    body = """
                    {
                      "ok": true,
                      "data": {
                        "items": [
                          \(Self.makeRecruitmentPostJson(briefId: brief1, projectName: "Dự Án 1", creatorName: "Người Tạo 1", managerName: "Quản Lý"))
                        ],
                        "page_size": 10,
                        "has_more": true,
                        "next_cursor": "cur-p2",
                        "snapshot_token": "snap-p1"
                      }
                    }
                    """
                }
            } else if fullUrl.contains("/api/recruitment-posts/\(briefSlow)") {
                body = """
                {"ok":true,"data":{"post":\(Self.makeRecruitmentPostJson(briefId: briefSlow, projectName: "Dự Án Chậm", creatorName: "Người Tạo Chậm", managerName: "Quản Lý"))}}
                """
            } else if fullUrl.contains("/api/recruitment-posts/\(brief1)") {
                if detailNotFoundMode {
                    statusCode = 404
                    body = #"{"ok":false,"error":{"code":"RECRUITMENT_POST_NOT_FOUND","message":"Not found"}}"#
                } else {
                    body = """
                    {"ok":true,"data":{"post":\(Self.makeRecruitmentPostJson(briefId: brief1, projectName: "Dự Án 1", creatorName: "Người Tạo 1", managerName: "Quản Lý"))}}
                    """
                }
            } else {
                body = #"{"ok":true,"items":[]}"#
            }

            let resp = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.rec23.\(UUID().uuidString)"))
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            salaryAdvanceService: SalaryAdvanceService(httpClient: client),
            recruitmentPostService: RecruitmentPostService(httpClient: client)
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa0023-2222-4333-8444-555555555599",
            username: "rec.23",
            fullName: "Recruiter 23",
            permissions: ["entry_create", "submission_create"],
            allowedWorkerTabs: ["managed"]
        )
        vm.isAuthenticated = true

        // 5. Draft preservation when navigating to .newEntry from .workers
        vm.newWorkerDraftRows[0].hoTen = "Nháp Giữ Nguyên"
        vm.navigateTo(.newEntry)
        XCTAssertEqual(vm.currentDestination, .newEntry)
        XCTAssertEqual(vm.newWorkerDraftRows[0].hoTen, "Nháp Giữ Nguyên")

        // 7-8. Load page 1 and loadMore with snapshot_token + deduplication by brief_id
        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertEqual(vm.recruitmentPosts.map(\.briefId), [brief1])
        XCTAssertTrue(vm.recruitmentPostsHasMore)
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/recruitment-posts/context") }))

        await vm.loadMoreRecruitmentPosts()
        XCTAssertEqual(vm.recruitmentPosts.map(\.briefId), [brief1, brief2])
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("cursor=cur-p2") && $0.contains("snapshot_token=snap-p1") }))

        // 9. Slow detail request closed before completion does not commit state
        let slowDetailTask = Task { await vm.openRecruitmentPostDetail(briefId: briefSlow) }
        try await waitForRecordedUrl(containing: "/api/recruitment-posts/\(briefSlow)")
        vm.closeRecruitmentPostDetail()
        _ = await slowDetailTask.value
        XCTAssertNil(vm.selectedRecruitmentPostDetail)

        // 12a. 400 RECRUITMENT_POST_SNAPSHOT_INVALID resets and reloads page 1 at most once
        await vm.loadRecruitmentPosts(reset: true)
        snapshotInvalidMode = true
        await vm.loadMoreRecruitmentPosts()
        XCTAssertEqual(vm.recruitmentPosts.map(\.briefId), [brief1])

        // 12b. 404 RECRUITMENT_POST_NOT_FOUND on detail removes item and shows banner
        detailNotFoundMode = true
        await vm.openRecruitmentPostDetail(briefId: brief1)
        XCTAssertTrue(vm.recruitmentPosts.isEmpty)
        XCTAssertNil(vm.selectedRecruitmentPostDetail)
        XCTAssertEqual(vm.bannerMessage, "Tin tuyển dụng không còn hiệu lực.")

        // 12c. 403 access denied, 404 list feature unavailable, 503 retryable error
        listResponseMode = "FORBIDDEN"
        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertTrue(vm.recruitmentPostsAccessDenied)

        listResponseMode = "NOT_FOUND_LIST"
        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertTrue(vm.recruitmentPostsFeatureUnavailable)

        listResponseMode = "UNAVAILABLE_503"
        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertNotNil(vm.recruitmentPostsError)
        XCTAssertTrue(vm.isAuthenticated)

        // 13. Session reset / logout purges all recruitment state
        await vm.performLogout()
        XCTAssertTrue(vm.recruitmentPosts.isEmpty)
        XCTAssertNil(vm.selectedRecruitmentPostDetail)
        XCTAssertFalse(vm.recruitmentPostsHasMore)
    }

    private static func makeRecruitmentPostJson(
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

    private func waitForRecordedUrl(containing substring: String, timeoutNanoseconds: UInt64 = 2_000_000_000) async throws {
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

    private func makeSolidTestJpeg(color: UIColor, size: CGSize) throws -> Data {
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

    private static func makeJsonResponse(_ req: URLRequest, statusCode: Int, json: String) -> (HTTPURLResponse, Data) {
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
    func testMustFix0_RecruitmentPostsContractLocksPageSize10AndNeverEmitsPageSize20() async throws {
        XCTAssertEqual(RecruitmentPostContract.defaultPageSize, 10)
        XCTAssertEqual(RecruitmentPostContract.maxPageSize, 10)
        XCTAssertEqual(RecruitmentPostContract.buildListPath(), "/api/recruitment-posts?page_size=10")
        XCTAssertEqual(RecruitmentPostContract.buildListPath(pageSize: 20), "/api/recruitment-posts?page_size=10")
        XCTAssertFalse(RecruitmentPostContract.buildListPath(pageSize: 20).contains("page_size=20"))

        MockURLProtocol.resetRecordedUrls()
        let firstPostJson = Self.makeRecruitmentPostJson(
            briefId: "11111111-2222-4333-8444-555555555551",
            projectName: "Công ty TNHH Điện tử A",
            creatorName: "Người Tạo A",
            managerName: "Quản Lý A"
        )
        let secondPostJson = Self.makeRecruitmentPostJson(
            briefId: "22222222-2222-4333-8444-555555555552",
            projectName: "Công ty TNHH Điện tử B",
            creatorName: "Người Tạo B",
            managerName: "Quản Lý B"
        )
        MockURLProtocol.requestHandler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            if urlStr.contains("/api/recruitment-posts") && urlStr.contains("cursor=cursor-p2") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {"ok":true,"data":{"items":[\(secondPostJson)],"page_size":10,"has_more":false,"next_cursor":null,"snapshot_token":"snap-1"}}
                    """
                )
            }
            if urlStr.contains("/api/recruitment-posts") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {"ok":true,"data":{"items":[\(firstPostJson)],"page_size":10,"has_more":true,"next_cursor":"cursor-p2","snapshot_token":"snap-1"}}
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let client = makeMockHttpClient()
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.mf0.\(UUID().uuidString)")),
            recruitmentPostService: RecruitmentPostService(httpClient: client)
        )
        vm.currentUser = MiniBiUser(
            id: "11111111-1111-4111-8111-111111111111",
            username: "recruiter.01",
            fullName: "Tuyển dụng 01",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true

        await vm.loadRecruitmentPosts(reset: true)
        await vm.loadMoreRecruitmentPosts()

        let recruitmentUrls = MockURLProtocol.recordedUrls().filter { $0.contains("/api/recruitment-posts") }
        XCTAssertEqual(recruitmentUrls.count, 2)
        XCTAssertTrue(recruitmentUrls.allSatisfy { $0.contains("page_size=10") })
        XCTAssertFalse(recruitmentUrls.contains(where: { $0.contains("page_size=20") }))
    }

    @MainActor
    func testMustFix1_ExponentialBackoffScheduleAndResetOnSuccess() async throws {
        // 1. Pure schedule check: 30s -> 60s -> 120s -> max 300s
        XCTAssertEqual(AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 0, jitterSample: 0.0), 0)
        XCTAssertEqual(AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 1, jitterSample: 0.0), 30_000)
        XCTAssertEqual(AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 2, jitterSample: 0.0), 60_000)
        XCTAssertEqual(AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 3, jitterSample: 0.0), 120_000)
        XCTAssertEqual(AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 4, jitterSample: 0.0), 300_000)
        XCTAssertEqual(AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 9, jitterSample: 0.0), 300_000)

        // With positive jitter, stays within [base, min(300s, base * 1.15)]
        let jittered1 = AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 1, jitterSample: 1.0)
        XCTAssertTrue((30_000...34_500).contains(jittered1))
        let jittered4 = AttendanceRetryBackoffPolicy.computeDelayMs(attempt: 4, jitterSample: 1.0)
        XCTAssertEqual(jittered4, 300_000)

        // 2. Deterministic clock backoff progression & reset on 200 OK without Task.sleep
        final class FakeClock: MonotonicClockProviding {
            var monoMs: Int64 = 1_000_000
            var wallMs: Int64 = 1_762_700_000_000
            func elapsedRealtimeMs() -> Int64 { monoMs }
            func currentEpochMs() -> Int64 { wallMs }
            func bootSessionId() -> String { "boot-hotfix-1" }
        }

        let fakeClock = FakeClock()
        let client = makeMockHttpClient()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.mf1.backoff.\(UUID().uuidString)")
        let anchorManager = AttendanceTimeAnchorManager(httpClient: client, keychain: keychain, clock: fakeClock)
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: keychain),
            timeAnchorManager: anchorManager
        )
        vm.backoffJitterProvider = { 0.0 }
        vm.currentUser = MiniBiUser(
            id: "11111111-1111-4111-8111-111111111111",
            username: "worker.backoff",
            fullName: "Nhân sự Backoff",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true

        var shouldReturn504 = true
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url?.absoluteString ?? ""
            if url.contains("/api/attendance/time") {
                if shouldReturn504 {
                    return Self.makeJsonResponse(req, statusCode: 504, json: #"{"ok":false,"code":"GATEWAY_TIMEOUT"}"#)
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"server_epoch_ms":1762700000000,"server_now":"2026-11-10T08:00:00.000+07:00","time_token":"tok-ok","expires_at_epoch_ms":1762743200000}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        // Failure #1 -> 30,000ms backoff
        let ok1 = await vm.syncAttendanceTimeAnchorOnly(force: true, isAutomatic: true)
        XCTAssertFalse(ok1)
        XCTAssertEqual(vm.timeAnchorBackoffAttempt, 1)
        XCTAssertEqual(vm.nextAllowedTimeAnchorSyncElapsedMs, 1_030_000)

        // Calling automatic sync at +15s (before 30s backoff) must NOT hit network
        fakeClock.monoMs = 1_015_000
        XCTAssertFalse(vm.canAttemptTimeAnchorAutoSync())
        let blockedByBackoff = await vm.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
        XCTAssertFalse(blockedByBackoff)
        XCTAssertEqual(MockURLProtocol.recordedUrls().filter { $0.contains("/api/attendance/time") }.count, 1)

        // Advance to 1_030_000ms -> Failure #2 -> 60,000ms backoff
        fakeClock.monoMs = 1_030_000
        XCTAssertTrue(vm.canAttemptTimeAnchorAutoSync())
        _ = await vm.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
        XCTAssertEqual(vm.timeAnchorBackoffAttempt, 2)
        XCTAssertEqual(vm.nextAllowedTimeAnchorSyncElapsedMs, 1_090_000)

        // Advance to 1_090_000ms -> Failure #3 -> 120,000ms backoff
        fakeClock.monoMs = 1_090_000
        _ = await vm.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
        XCTAssertEqual(vm.timeAnchorBackoffAttempt, 3)
        XCTAssertEqual(vm.nextAllowedTimeAnchorSyncElapsedMs, 1_210_000)

        // Advance to 1_210_000ms -> Failure #4 -> 300,000ms (max) backoff
        fakeClock.monoMs = 1_210_000
        _ = await vm.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
        XCTAssertEqual(vm.timeAnchorBackoffAttempt, 4)
        XCTAssertEqual(vm.nextAllowedTimeAnchorSyncElapsedMs, 1_510_000)

        // Advance to 1_510_000ms and recover -> resets attempt and nextAllowedElapsedMs to 0
        fakeClock.monoMs = 1_510_000
        shouldReturn504 = false
        let recovered = await vm.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
        XCTAssertTrue(recovered)
        XCTAssertEqual(vm.timeAnchorBackoffAttempt, 0)
        XCTAssertEqual(vm.nextAllowedTimeAnchorSyncElapsedMs, 0)
    }

    @MainActor
    func testMustFix1_SplitResponsibilities_Time504AndCheckIn504NeverChainAndPendingOutboxDoesNotTriggerTimerSync() async throws {
        final class FakeClock: MonotonicClockProviding {
            var monoMs: Int64 = 500_000
            var wallMs: Int64 = 1_762_700_000_000
            func elapsedRealtimeMs() -> Int64 { monoMs }
            func currentEpochMs() -> Int64 { wallMs }
            func bootSessionId() -> String { "boot-hotfix-split" }
        }

        let fakeClock = FakeClock()
        let client = makeMockHttpClient()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.mf1.split.\(UUID().uuidString)")
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("outbox_mf1_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let anchorManager = AttendanceTimeAnchorManager(httpClient: client, keychain: keychain, clock: fakeClock)
        let outboxService = AttendanceOutboxService(
            httpClient: client,
            timeAnchorManager: anchorManager,
            customStorageDirectory: tempDir
        )
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: keychain),
            attendanceOutboxService: outboxService,
            timeAnchorManager: anchorManager
        )
        vm.backoffJitterProvider = { 0.0 }
        vm.currentUser = MiniBiUser(
            id: "11111111-1111-4111-8111-111111111111",
            username: "worker.split",
            fullName: "Nhân sự Split",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true

        // Case A: Submit check-in when POST /api/attendance/check-in returns 504
        // Must NOT call GET /api/attendance/history and must preserve record in outbox
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url?.absoluteString ?? ""
            if url.contains("/api/attendance/check-in") {
                return Self.makeJsonResponse(req, statusCode: 504, json: #"{"ok":false,"code":"GATEWAY_TIMEOUT"}"#)
            }
            if url.contains("/api/attendance/time") {
                return Self.makeJsonResponse(req, statusCode: 504, json: #"{"ok":false,"code":"GATEWAY_TIMEOUT"}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let testPhoto = try makeSolidTestJpeg(color: .systemRed, size: CGSize(width: 320, height: 320))
        await vm.submitAttendanceCheckIn(
            lat: 21.0285,
            lng: 105.8542,
            accuracyM: 10.0,
            photoData: testPhoto,
            note: "Ca sáng"
        )
        XCTAssertEqual(vm.attendancePendingCount, 1)
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/attendance/history") }))
        XCTAssertEqual(vm.outboxBackoffAttempt, 1)

        // Case B: When time anchor is valid and attendancePendingCount > 0,
        // timer auto-sync (`syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)`) and Camera gate
        // must fire ZERO requests (neither /time, /check-in, nor /history).
        anchorManager.seedAnchorForTesting(
            ServerTimeAnchor(
                serverEpochMsAtSync: 1_762_700_000_000,
                serverNowIso: "2026-11-10T08:00:00.000+07:00",
                syncedElapsedRealtimeMs: 500_000,
                syncedDeviceEpochMs: 1_762_700_000_000,
                timeToken: "tok-valid",
                expiresAtEpochMs: 1_762_700_000_000 + 3_600_000,
                bootSessionId: "boot-hotfix-split"
            )
        )
        MockURLProtocol.resetRecordedUrls()
        for tick in 1...4 {
            fakeClock.monoMs += Int64(tick * 15_000)
            let ok = await vm.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
            XCTAssertTrue(ok)
        }
        XCTAssertTrue(MockURLProtocol.recordedUrls().isEmpty, "15s timer with valid anchor and pending outbox must fire 0 requests")

        // Case C: When GET /api/attendance/time fails with 504 on initial load,
        // it must NOT chain POST /api/attendance/check-in or GET /api/attendance/history.
        anchorManager.clearAnchor()
        MockURLProtocol.resetRecordedUrls()
        await vm.loadInitialAttendanceScreenDataIfNeeded()
        let urlsAfterTime504 = MockURLProtocol.recordedUrls()
        XCTAssertEqual(urlsAfterTime504.filter { $0.contains("/api/attendance/time") }.count, 1)
        XCTAssertFalse(urlsAfterTime504.contains(where: { $0.contains("/api/attendance/check-in") }))
        XCTAssertFalse(urlsAfterTime504.contains(where: { $0.contains("/api/attendance/history") }))

        // Case D: Manual/auto outbox flush when check-in fails with 504 sets and resets `isSyncingAttendance`
        // and does NOT call GET /api/attendance/history.
        MockURLProtocol.resetRecordedUrls()
        XCTAssertFalse(vm.isSyncingAttendance)
        await vm.flushAttendanceOutboxNow()
        XCTAssertFalse(vm.isSyncingAttendance, "isSyncingAttendance must be reset to false after failure")
        XCTAssertEqual(MockURLProtocol.recordedUrls().filter { $0.contains("/api/attendance/check-in") }.count, 1)
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/attendance/history") }))
        XCTAssertEqual(vm.attendancePendingCount, 1, "Outbox item must remain preserved for later retry")
    }

    @MainActor
    func testMustFix3_DefaultScreenOnLoginAndSessionRestoreIsAttendanceWithZeroBackgroundDashboardCalls() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url?.absoluteString ?? ""
            if url.contains("/api/auth/session") || url.contains("/api/direct-entry/session") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "actor": {
                        "app_user_id": "11111111-1111-4111-8111-111111111111",
                        "display_name": "Nhân sự Mặc Định",
                        "capabilities": ["entry_read", "entry_create", "submission_create"],
                        "scopes": [{"scope_kind": "own", "project_id": null}],
                        "allowed_worker_tabs": ["uploader", "recruited"]
                      }
                    }
                    """
                )
            }
            if url.contains("/api/attendance/time") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"server_epoch_ms":1762700000000,"server_now":"2026-11-10T08:00:00.000+07:00","time_token":"tok-init","expires_at_epoch_ms":1762743200000}}"#
                )
            }
            if url.contains("/api/attendance/history") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"items":[],"total":0}}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let client = makeMockHttpClient()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.mf3.\(UUID().uuidString)")
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("outbox_mf3_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let anchorManager = AttendanceTimeAnchorManager(httpClient: client, keychain: keychain)
        let outboxService = AttendanceOutboxService(
            httpClient: client,
            timeAnchorManager: anchorManager,
            customStorageDirectory: tempDir
        )
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: keychain),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            attendanceOutboxService: outboxService,
            timeAnchorManager: anchorManager,
            notificationService: NotificationService(httpClient: client),
            leaveService: LeaveService(httpClient: client),
            attendanceExplanationService: AttendanceExplanationService(httpClient: client),
            salaryAdvanceService: SalaryAdvanceService(httpClient: client),
            recruitmentPostService: RecruitmentPostService(httpClient: client)
        )

        // 1. Default destination before and after session establishment is `.attendance`
        XCTAssertEqual(vm.currentDestination, .attendance)
        let user = MiniBiUser(
            id: "11111111-1111-4111-8111-111111111111",
            username: "worker.default",
            fullName: "Nhân sự Mặc Định",
            permissions: ["entry_read", "entry_create", "submission_create", "entry_own"],
            allowedWorkerTabs: ["uploader", "recruited"]
        )
        vm.onAuthenticatedSessionEstablished(user: user)
        XCTAssertEqual(vm.currentDestination, .attendance)

        // Simulate AttendanceScreen.onAppear + navigateTo(.attendance) firing simultaneously
        await vm.loadInitialAttendanceScreenDataIfNeeded()
        vm.navigateTo(.attendance)
        await vm.loadInitialAttendanceScreenDataIfNeeded()

        let recordedAfterOpen = MockURLProtocol.recordedUrls()
        // Zero Dashboard endpoints called on app open / login!
        XCTAssertFalse(recordedAfterOpen.contains(where: { $0.contains("/api/reporting/") }))
        XCTAssertFalse(recordedAfterOpen.contains(where: { $0.contains("/api/direct-entry/workers") }))
        XCTAssertFalse(recordedAfterOpen.contains(where: { $0.contains("/api/cccd-review") }))
        // Initial Attendance time anchor and history each called at most once!
        XCTAssertEqual(recordedAfterOpen.filter { $0.contains("/api/attendance/time") }.count, 1)
        XCTAssertEqual(recordedAfterOpen.filter { $0.contains("/api/attendance/history") }.count, 1)

        // 2. Switching to another tab and returning from background keeps current tab
        vm.navigateTo(.recruitment)
        XCTAssertEqual(vm.currentDestination, .recruitment)
        _ = await vm.syncAttendanceTimeAnchorOnly(force: false, isAutomatic: true)
        XCTAssertEqual(vm.currentDestination, .recruitment)

        // 3. Switching to `.dashboard` loads Home summary first (`.mySpace`), and deep reporting loads lazily on demand
        vm.navigateTo(.dashboard)
        XCTAssertEqual(vm.currentDestination, .dashboard)
        try await waitForRecordedUrl(containing: "/api/home/summary")
        vm.setOverviewDisplayMode(.deepReporting)
        try await waitForRecordedUrl(containing: "/api/direct-entry/workers")
        await vm.performLogout()
    }

    // MARK: - Task Reminder Manager & ViewModel Tests (Bell Icon Local Task Reminders)

    @MainActor
    func testTaskReminderManagerAndViewModelUnlimitedRemindersPersistenceAndOnceAutoDisable() throws {
        let suiteName = "com.aistudio.minibi.reminders.\(UUID().uuidString)"
        guard let testDefaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Could not create isolated UserDefaults suite")
            return
        }
        defer {
            testDefaults.removePersistentDomain(forName: suiteName)
        }

        var currentNow = Date(timeIntervalSince1970: 1_762_732_800) // 2025-11-10 00:00:00 UTC
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current

        let manager = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "test_reminders_key",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false,
            calendar: cal,
            nowProvider: { currentNow }
        )

        // 1. Built-in system sounds catalog (zero external audio files)
        let sounds = TaskReminderSystemSound.allSystemSounds
        XCTAssertFalse(sounds.isEmpty)
        XCTAssertEqual(sounds.first?.id, "default")
        XCTAssertEqual(TaskReminderSystemSound.resolve(byId: "unknown_sound").id, "default")
        XCTAssertEqual(TaskReminderSystemSound.resolve(byId: "alarm").id, "alarm")

        // 2. Wire into MiniBiViewModel and create 12 reminders (unlimited) with custom and blank titles
        let client = makeMockHttpClient()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.remvm.\(UUID().uuidString)")
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: keychain),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            attendanceOutboxService: AttendanceOutboxService(httpClient: client),
            timeAnchorManager: AttendanceTimeAnchorManager(httpClient: client, keychain: keychain),
            notificationService: NotificationService(httpClient: client),
            leaveService: LeaveService(httpClient: client),
            attendanceExplanationService: AttendanceExplanationService(httpClient: client),
            salaryAdvanceService: SalaryAdvanceService(httpClient: client),
            recruitmentPostService: RecruitmentPostService(httpClient: client),
            taskReminderManager: manager
        )

        XCTAssertEqual(vm.taskReminders.count, 0)
        XCTAssertEqual(vm.enabledRemindersCount, 0)

        for idx in 0..<12 {
            let mode: TaskReminderRepeatMode = (idx % 2 == 0) ? .daily : .once
            let soundId = sounds[idx % sounds.count].id
            let hour = (21 - idx) % 24
            let minute = (idx * 5) % 60
            let rawTitle = (idx == 0) ? "   " : "Nhắc việc ca #\(idx)"
            _ = vm.saveTaskReminder(
                title: rawTitle,
                hour: hour,
                minute: minute,
                repeatMode: mode,
                soundId: soundId,
                isEnabled: true
            )
        }

        XCTAssertEqual(vm.taskReminders.count, 12)
        XCTAssertEqual(vm.enabledRemindersCount, 12)
        XCTAssertTrue(vm.taskReminders.contains(where: { $0.title == "Nhắc việc" }))

        // Verify ascending sort by time (hour * 60 + minute)
        for i in 0..<(vm.taskReminders.count - 1) {
            let lhsMin = vm.taskReminders[i].hour * 60 + vm.taskReminders[i].minute
            let rhsMin = vm.taskReminders[i + 1].hour * 60 + vm.taskReminders[i + 1].minute
            XCTAssertLessThanOrEqual(lhsMin, rhsMin)
        }

        // 3. Edit an existing reminder & verify persistence across a new TaskReminderManager instance
        let firstItem = vm.taskReminders[0]
        let edited = vm.saveTaskReminder(
            id: firstItem.id,
            title: "Đã sửa tiêu đề nhắc việc",
            hour: 6,
            minute: 15,
            repeatMode: .once,
            soundId: "bell",
            isEnabled: true
        )
        XCTAssertEqual(edited.title, "Đã sửa tiêu đề nhắc việc")
        XCTAssertEqual(edited.formattedTime, "06:15")
        XCTAssertEqual(edited.repeatMode, .once)
        XCTAssertEqual(edited.soundId, "bell")

        let reloadedManager = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "test_reminders_key",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false,
            calendar: cal,
            nowProvider: { currentNow }
        )
        XCTAssertEqual(reloadedManager.reminders.count, 12)
        XCTAssertEqual(reloadedManager.reminders.first?.id, edited.id)
        XCTAssertEqual(reloadedManager.reminders.first?.title, "Đã sửa tiêu đề nhắc việc")

        // 4. ONCE reminder auto-disables when triggered or when clock passes nextTriggerEpochMs
        _ = manager.onNotificationTriggered(id: edited.id, now: currentNow)
        vm.refreshTaskReminders()
        let afterTrigger = vm.taskReminders.first(where: { $0.id == edited.id })
        XCTAssertEqual(afterTrigger?.isEnabled, false)
        XCTAssertEqual(vm.enabledRemindersCount, 11)

        // Re-enable ONCE reminder -> recomputes nextTriggerEpochMs -> advance clock past nextTriggerEpochMs -> auto-disables
        vm.setTaskReminderEnabled(id: edited.id, isEnabled: true)
        let reEnabled = vm.taskReminders.first(where: { $0.id == edited.id })!
        XCTAssertTrue(reEnabled.isEnabled)
        currentNow = Date(timeIntervalSince1970: Double(reEnabled.nextTriggerEpochMs) / 1000.0 + 5.0)
        vm.refreshTaskReminders()
        let afterClockExpiry = vm.taskReminders.first(where: { $0.id == edited.id })!
        XCTAssertFalse(afterClockExpiry.isEnabled)

        // 5. DAILY reminder remains enabled after firing and advances nextTriggerEpochMs to next day
        let dailyCandidate = vm.taskReminders.first(where: { $0.repeatMode == .daily && $0.isEnabled })!
        let oldDailyTrigger = dailyCandidate.nextTriggerEpochMs
        _ = manager.onNotificationTriggered(id: dailyCandidate.id, now: currentNow)
        vm.refreshTaskReminders()
        let updatedDaily = vm.taskReminders.first(where: { $0.id == dailyCandidate.id })!
        XCTAssertTrue(updatedDaily.isEnabled)
        XCTAssertGreaterThan(updatedDaily.nextTriggerEpochMs, oldDailyTrigger)

        // 6. Delete reminder
        let countBeforeDelete = vm.taskReminders.count
        vm.deleteTaskReminder(id: edited.id)
        XCTAssertEqual(vm.taskReminders.count, countBeforeDelete - 1)
        XCTAssertNil(vm.taskReminders.first(where: { $0.id == edited.id }))
    }

    // MARK: - 14. Appllama UI Design Tokens & Tab Icon Contract Tests

    func testAppllamaNavTabIconNameOutlineVsFillAndDesignTokens() {
        // Outline when unselected (`isSelected: false`)
        XCTAssertEqual(MiniBiNavDestination.dashboard.tabIconName(isSelected: false), "chart.bar")
        XCTAssertEqual(MiniBiNavDestination.workReports.tabIconName(isSelected: false), "doc.text")
        XCTAssertEqual(MiniBiNavDestination.attendance.tabIconName(isSelected: false), "viewfinder.circle")
        XCTAssertEqual(MiniBiNavDestination.workers.tabIconName(isSelected: false), "person.3")
        XCTAssertEqual(MiniBiNavDestination.recruitment.tabIconName(isSelected: false), "megaphone")
        XCTAssertEqual(MiniBiNavDestination.newEntry.tabIconName(isSelected: false), "person.badge.plus")

        // Filled when selected (`isSelected: true`)
        XCTAssertEqual(MiniBiNavDestination.dashboard.tabIconName(isSelected: true), "chart.bar.fill")
        XCTAssertEqual(MiniBiNavDestination.workReports.tabIconName(isSelected: true), "doc.text.fill")
        XCTAssertEqual(MiniBiNavDestination.attendance.tabIconName(isSelected: true), "viewfinder.circle.fill")
        XCTAssertEqual(MiniBiNavDestination.workers.tabIconName(isSelected: true), "person.3.fill")
        XCTAssertEqual(MiniBiNavDestination.recruitment.tabIconName(isSelected: true), "megaphone.fill")
        XCTAssertEqual(MiniBiNavDestination.newEntry.tabIconName(isSelected: true), "person.fill.badge.plus")

        // Backward-compatible `systemIconName` preserved
        XCTAssertEqual(MiniBiNavDestination.dashboard.systemIconName, "chart.bar.xaxis")
        XCTAssertEqual(MiniBiNavDestination.workReports.systemIconName, "doc.text.fill")
        XCTAssertEqual(MiniBiNavDestination.attendance.systemIconName, "camera.viewfinder")
        XCTAssertEqual(MiniBiNavDestination.workers.systemIconName, "person.3.fill")
        XCTAssertEqual(MiniBiNavDestination.recruitment.systemIconName, "megaphone.fill")
        XCTAssertEqual(MiniBiNavDestination.newEntry.systemIconName, "person.badge.plus")

        // 4-step continuous corner radius scale (`HrpDesignTokens`)
        XCTAssertEqual(HrpDesignTokens.radiusXS, 8)
        XCTAssertEqual(HrpDesignTokens.radiusMD, 12)
        XCTAssertEqual(HrpDesignTokens.radiusCard, 16)
        XCTAssertEqual(HrpDesignTokens.radiusHero, 22)
    }

    @MainActor
    func testAppllamaRound2LabelInitialsAndPaginationDefaults() async throws {
        // 1. Shortened tab labels ("Giải trình", "Nghỉ phép", "Duyệt giải trình")
        XCTAssertEqual(AttendanceAreaTab.explanation.label, "Giải trình")
        XCTAssertEqual(AttendanceAreaTab.leaveRequest.label, "Nghỉ phép")
        XCTAssertEqual(AttendanceAreaTab.explanationApproval.label, "Duyệt giải trình")

        // 1b. Compact worker status helper ("Đang làm việc" -> "Đang làm", "Đã nghỉ việc" -> "Đã nghỉ")
        XCTAssertEqual(WorkersScreen.compactWorkerStatusLabel("Đang làm việc"), "Đang làm")
        XCTAssertEqual(WorkersScreen.compactWorkerStatusLabel("Đã nghỉ việc"), "Đã nghỉ")
        XCTAssertEqual(WorkersScreen.compactWorkerStatusLabel("Chờ nhận việc"), "Chờ nhận việc")

        // 1c. RecruitmentPostContract page size & security invariants preserved
        XCTAssertEqual(RecruitmentPostContract.defaultPageSize, 10)
        XCTAssertEqual(RecruitmentPostContract.maxPageSize, 10)

        // 2. Explanation default page limit is 15
        XCTAssertEqual(AttendanceExplanationContract.defaultPageLimit, 15)

        // 3. Initials extraction for 2-line worker avatar
        XCTAssertEqual(HrpInitialsAvatar.extractInitials(from: "Nguyễn Văn An"), "NA")
        XCTAssertEqual(HrpInitialsAvatar.extractInitials(from: "Lê Hoa"), "LH")
        XCTAssertEqual(HrpInitialsAvatar.extractInitials(from: "Minh"), "MI")
        XCTAssertEqual(HrpInitialsAvatar.extractInitials(from: "   "), "NL")

        // 4. Date-scoped attendance history query contract (`from_date`, `to_date`, `page`, `page_size=15`)
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            return Self.makeJsonResponse(
                req,
                statusCode: 200,
                json: #"{"ok":true,"data":{"items":[],"has_more":true,"total":34}}"#
            )
        }

        let client = makeMockHttpClient()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.round2.\(UUID().uuidString)")
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox_round2_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let anchorManager = AttendanceTimeAnchorManager(httpClient: client, keychain: keychain)
        let outboxService = AttendanceOutboxService(
            httpClient: client,
            timeAnchorManager: anchorManager,
            customStorageDirectory: tempDir
        )

        let synced = await outboxService.syncServerHistoryForUser(
            userKey: "user-round2",
            fromDate: "2026-11-11",
            toDate: "2026-11-11",
            page: 2,
            pageSize: 15
        )
        if case .success(let payload, _) = synced {
            XCTAssertTrue(payload.items.isEmpty)
        } else {
            XCTFail("Expected syncServerHistoryForUser to succeed")
        }
        XCTAssertTrue(outboxService.lastHistorySyncHasMore)
        XCTAssertEqual(outboxService.lastHistorySyncTotalCount, 34)

        let historyUrls = MockURLProtocol.recordedUrls().filter { $0.contains("/api/attendance/history") }
        XCTAssertEqual(historyUrls.count, 1)
        let queryUrl = try XCTUnwrap(historyUrls.first)
        XCTAssertTrue(queryUrl.contains("from_date=2026-11-11"))
        XCTAssertTrue(queryUrl.contains("to_date=2026-11-11"))
        XCTAssertTrue(queryUrl.contains("page=2"))
        XCTAssertTrue(queryUrl.contains("page_size=15"))
    }

    @MainActor
    func testRound4PlainVietnameseExplanationHelpersAndWorkerTabLabel() {
        // 1. friendlySlotTitle: converts technical/default labels ("Time 1", "SLOT_1", "Mốc #2") to "Mốc N", preserves custom Vietnamese labels
        XCTAssertEqual(
            AttendanceExplanationContract.friendlySlotTitle(slotLabel: "Time 1", slotCode: "SLOT_1", slotIndex: 1),
            "Mốc 1"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlySlotTitle(slotLabel: "SLOT_1", slotCode: "SLOT_1", slotIndex: 1),
            "Mốc 1"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlySlotTitle(slotLabel: "Mốc #2", slotCode: "SLOT_2", slotIndex: 2),
            "Mốc 2"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlySlotTitle(slotLabel: "TIME 3", slotCode: "SLOT_3", slotIndex: 3),
            "Mốc 3"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlySlotTitle(slotLabel: "", slotCode: "SLOT_4", slotIndex: 4),
            "Mốc 4"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlySlotTitle(slotLabel: "Ca sáng", slotCode: "SLOT_1", slotIndex: 1),
            "Ca sáng"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlySlotTitle(slotLabel: "Vào ca sáng", slotCode: "SLOT_1", slotIndex: 1),
            "Vào ca sáng"
        )

        // 2. friendlyValidTimeRange: calculates "07:15 – 07:45" from "07:30" with 15, 15
        XCTAssertEqual(
            AttendanceExplanationContract.friendlyValidTimeRange(
                targetTime: "07:30",
                graceBeforeMinutes: 15,
                graceAfterMinutes: 15
            ),
            "07:15 – 07:45"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlyValidTimeRange(
                targetTime: "08:00",
                graceBeforeMinutes: 0,
                graceAfterMinutes: 0
            ),
            "Đúng 08:00"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlyValidTimeRange(
                targetTime: "invalid",
                graceBeforeMinutes: 10,
                graceAfterMinutes: 15
            ),
            "±15 phút"
        )

        // 3. compactSlotStatusBadge
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("ON_TIME"), "Đúng giờ")
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("OUT_OF_GRACE"), "Ngoài khung giờ")
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("MISSING"), "Thiếu chấm")
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("LEAVE_COVERED"), "Nghỉ phép")
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("UPCOMING"), "Chưa đến giờ")
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("EXPLAINED_PENDING"), "Chờ duyệt")
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("EXPLAINED_APPROVED"), "Đã duyệt")
        XCTAssertEqual(AttendanceExplanationContract.compactSlotStatusBadge("EXPLAINED_REJECTED"), "Từ chối")

        // 4. friendlyProfileSummary & friendlyApproverSummary
        let defaultEval = AttendanceExplanationDayEvaluationProjection(
            businessDate: "2026-11-11",
            policyProfileCodeUsed: "DEFAULT",
            policyProfileNameUsed: "Mặc định",
            policyIsDefaultUsed: true,
            policyVersionUsed: 1,
            slots: []
        )
        XCTAssertEqual(AttendanceExplanationContract.friendlyProfileSummary(dayEval: defaultEval), "0 mốc/ngày")

        let customEval = AttendanceExplanationDayEvaluationProjection(
            businessDate: "2026-11-11",
            policyProfileCodeUsed: "KHOI_TD_MB",
            policyProfileNameUsed: "Khối Tuyển dụng Miền Bắc",
            policyIsDefaultUsed: false,
            policyVersionUsed: 3,
            slots: []
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlyProfileSummary(dayEval: customEval),
            "Khối Tuyển dụng Miền Bắc · 0 mốc"
        )

        let directTeamRouting = AttendanceExplanationRoutingProjection(
            routeKind: "TEAM_LEADER",
            unitKind: "RECRUITMENT",
            primaryApprover: AttendanceExplanationAccountSummaryProjection(
                appUserId: "u-leader",
                displayName: "Nguyễn Văn A"
            ),
            teamName: "Team 3"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlyApproverSummary(routing: directTeamRouting),
            "Nguyễn Văn A (Team 3)"
        )

        let fallbackRouting = AttendanceExplanationRoutingProjection(
            routeKind: "ADMIN_BOD_FALLBACK",
            unitKind: "RECRUITMENT",
            primaryApprover: nil,
            fallbackReason: "UNMAPPED_PERSONNEL"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlyApproverSummary(routing: fallbackRouting),
            "Ban Quản trị / Nhân sự"
        )

        // 5. friendlyRequesterSubtitle deduplicates when personnelCode == loginId -> "Team 3 · chungpb.td"
        let requester = AttendanceExplanationAccountSummaryProjection(
            appUserId: "u-chung",
            displayName: "Phạm Bảo Chung",
            loginId: "chungpb.td",
            personnelCode: "chungpb.td"
        )
        XCTAssertEqual(
            AttendanceExplanationContract.friendlyRequesterSubtitle(
                requester: requester,
                teamName: "Team 3"
            ),
            "Team 3 · chungpb.td"
        )

        // 6. Round 6: "uploader" is excluded from WorkersScreen tabs; directory scopes use concise labels
        let uploaderUser = MiniBiUser(
            id: "u-up",
            username: "uploader",
            fullName: "Uploader",
            allowedWorkerTabs: ["uploader", "managed", "recruited", "team", "all"]
        )
        let resolvedWorkerTabs = MiniBiViewModel.resolveVisibleWorkerTabs(for: uploaderUser)
        XCTAssertEqual(resolvedWorkerTabs.map(\.key), ["managed", "recruited", "team", "all"])
        XCTAssertEqual(resolvedWorkerTabs.map(\.label), ["Dự án quản lý", "Tôi tuyển", "Nhóm quản lý", "Toàn hệ thống"])
    }

    // MARK: - Round 5 Regression Tests (Cursor Pagination & Refreshable Cancellation)

    @MainActor
    func testWorkersPaginationUsesCursorAndNeverSendsPageParam() async throws {
        MockURLProtocol.resetRecordedUrls()
        var workerFetchCallCount = 0

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let query = url.query ?? ""
            let body: String
            if path == "/api/direct-entry/workers" {
                workerFetchCallCount += 1
                if query.contains("cursor=cursor_page_2") {
                    body = """
                    {
                      "ok": true,
                      "scope": "managed",
                      "items": [
                        {"entry_id": "w-3", "employee_code": "HRP-003", "display_name": "Lê Văn C", "employment_status": "ON"}
                      ],
                      "next_cursor": null,
                      "has_more": false,
                      "summary": {"total_workers": 3}
                    }
                    """
                } else {
                    body = """
                    {
                      "ok": true,
                      "scope": "managed",
                      "items": [
                        {"entry_id": "w-1", "employee_code": "HRP-001", "display_name": "Nguyễn Văn A", "employment_status": "ON"},
                        {"entry_id": "w-2", "employee_code": "HRP-002", "display_name": "Trần Thị B", "employment_status": "ON"}
                      ],
                      "next_cursor": "cursor_page_2",
                      "has_more": true,
                      "summary": {"total_workers": 3}
                    }
                    """
                }
            } else {
                body = """
                {"ok": true, "items": []}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.r5workers.\(UUID().uuidString)")
        )
        let vm = MiniBiViewModel(repository: repo)
        vm.currentUser = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "pm.user",
            fullName: "PM User",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["managed"]
        )
        vm.isAuthenticated = true
        vm.selectedWorkerScope = "managed"

        await vm.loadWorkers(resetPage: true)

        XCTAssertEqual(vm.workers.count, 2)
        XCTAssertEqual(vm.workersTotalCount, 3)
        XCTAssertTrue(vm.workersHasMore)
        XCTAssertEqual(vm.workersNextCursor, "cursor_page_2")

        await vm.loadMoreWorkers()

        XCTAssertEqual(vm.workers.count, 3)
        XCTAssertFalse(vm.workersHasMore)
        XCTAssertNil(vm.workersNextCursor)

        // Calling loadMoreWorkers when workersHasMore == false must not fire a 3rd request
        await vm.loadMoreWorkers()
        XCTAssertEqual(workerFetchCallCount, 2)

        let workerUrls = MockURLProtocol.recordedUrls().filter { $0.contains("/api/direct-entry/workers") }
        XCTAssertEqual(workerUrls.count, 2)
        for url in workerUrls {
            XCTAssertFalse(url.contains("page="), "Workers API must never send page= parameter: \(url)")
            XCTAssertTrue(url.contains("page_size=15"), "Workers API must send page_size=15: \(url)")
        }
        XCTAssertFalse(workerUrls[0].contains("cursor="), "First page must not send cursor=: \(workerUrls[0])")
        XCTAssertTrue(workerUrls[1].contains("cursor=cursor_page_2"), "Second page must send cursor=cursor_page_2: \(workerUrls[1])")
    }

    @MainActor
    func testRefreshableCancellationNeverSetsInlineErrorInExplanationOrLeaveInbox() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path.contains("/api/attendance/explanations/approvals") || path.contains("/api/leave/approvals") {
                throw URLError(.cancelled)
            }
            let resp = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data("{\"ok\":true}".utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.r5cancel.\(UUID().uuidString)")
        )
        let leaveService = LeaveService(httpClient: client)
        let explanationService = AttendanceExplanationService(httpClient: client)
        let vm = MiniBiViewModel(
            repository: repo,
            leaveService: leaveService,
            attendanceExplanationService: explanationService
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "leader.user",
            fullName: "Leader User",
            permissions: ["attendance_access"]
        )
        vm.isAuthenticated = true

        let seededExplanation = AttendanceExplanationItemProjection(
            explanationId: "exp-1",
            appUserId: "emp-1",
            requester: AttendanceExplanationAccountSummaryProjection(
                appUserId: "emp-1",
                displayName: "Nguyễn Văn A"
            ),
            businessDate: "2026-11-11",
            slotCode: "SLOT_1",
            slotIndex: 1,
            slotLabel: "Ca sáng",
            targetTime: "07:30",
            originalSlotStatus: "LATE",
            status: "PENDING",
            reason: "Tắc đường",
            rowVersion: 1
        )
        vm.explanationApprovalInbox = AttendanceExplanationApprovalInboxProjection(
            viewer: AttendanceExplanationApprovalInboxViewerProjection(
                appUserId: "aaaa1111-2222-4333-8444-555555555555",
                canApproveExplanations: true
            ),
            pagination: AttendanceExplanationApprovalInboxPaginationProjection(
                limit: 15,
                offset: 0,
                totalRows: 1,
                pendingCount: 1
            ),
            items: [seededExplanation]
        )

        let seededLeave = LeaveRequestProjection(
            requestId: "leave-1",
            appUserId: "emp-1",
            status: "PENDING",
            reason: "Việc gia đình",
            rowVersion: 1
        )
        vm.leaveApprovalInbox = LeaveApprovalInboxProjection(
            asOfDate: "2026-11-11",
            statusFilter: "PENDING",
            total: 1,
            limit: 15,
            offset: 0,
            items: [seededLeave]
        )

        await vm.performRefreshable {
            await vm.refreshExplanationApprovalInbox()
        }
        await vm.performRefreshable {
            await vm.refreshLeaveApprovalInbox()
        }

        XCTAssertNil(vm.explanationInboxError, "REQUEST_CANCELLED must never set explanationInboxError")
        XCTAssertNil(vm.explanationInboxErrorCode, "REQUEST_CANCELLED must never set explanationInboxErrorCode")
        XCTAssertFalse(vm.isLoadingExplanationInbox)
        XCTAssertEqual(vm.explanationApprovalInbox?.items.count, 1, "Existing explanationApprovalInbox items must be preserved on cancellation")

        XCTAssertNil(vm.leaveInboxError, "REQUEST_CANCELLED must never set leaveInboxError")
        XCTAssertFalse(vm.isLoadingLeaveInbox)
        XCTAssertEqual(vm.leaveApprovalInbox?.items.count, 1, "Existing leaveApprovalInbox items must be preserved on cancellation")
    }

    @MainActor
    func testWorkReportReviewsPaginationUsesCursorWithoutPageOrStateParam() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let query = url.query ?? ""
            let body: String
            if path == "/api/work-reports/reviews" {
                if query.contains("cursor=rev_cursor_2") {
                    body = """
                    {
                      "ok": true,
                      "items": [
                        {"obligation_id": "ob-2", "submission_id": "sub-2", "template_name": "Báo cáo ngày", "submitter_name": "Trần Thị B", "submission_state": "SUBMITTED", "submission_version": 1}
                      ],
                      "next_cursor": null,
                      "has_more": false
                    }
                    """
                } else {
                    body = """
                    {
                      "ok": true,
                      "items": [
                        {"obligation_id": "ob-1", "submission_id": "sub-1", "template_name": "Báo cáo ngày", "submitter_name": "Nguyễn Văn A", "submission_state": "SUBMITTED", "submission_version": 1}
                      ],
                      "next_cursor": "rev_cursor_2",
                      "has_more": true
                    }
                    """
                }
            } else {
                body = """
                {"ok": true, "items": []}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.r5reviews.\(UUID().uuidString)")
        )
        let workReportsService = WorkReportsAndReportingService(httpClient: client)
        let vm = MiniBiViewModel(
            repository: repo,
            workReportsService: workReportsService
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "reviewer.user",
            fullName: "Reviewer User",
            permissions: ["report_review"]
        )
        vm.isAuthenticated = true

        await vm.loadWorkReportsData(force: true)

        XCTAssertEqual(vm.workReportReviews.count, 1)
        XCTAssertTrue(vm.workReportReviewsHasMore)
        XCTAssertEqual(vm.workReportReviewsNextCursor, "rev_cursor_2")

        await vm.loadMoreWorkReportReviews()

        XCTAssertEqual(vm.workReportReviews.count, 2)
        XCTAssertFalse(vm.workReportReviewsHasMore)
        XCTAssertNil(vm.workReportReviewsNextCursor)

        let reviewUrls = MockURLProtocol.recordedUrls().filter { $0.contains("/api/work-reports/reviews") }
        XCTAssertEqual(reviewUrls.count, 2)
        for url in reviewUrls {
            XCTAssertFalse(url.contains("page="), "Work report reviews API must never send page= parameter: \(url)")
            XCTAssertFalse(url.contains("state="), "Work report reviews API must never send state= parameter: \(url)")
            XCTAssertTrue(url.contains("page_size=15"), "Work report reviews API must send page_size=15: \(url)")
        }
        XCTAssertFalse(reviewUrls[0].contains("cursor="), "First page must not send cursor=: \(reviewUrls[0])")
        XCTAssertTrue(reviewUrls[1].contains("cursor=rev_cursor_2"), "Second page must send cursor=rev_cursor_2: \(reviewUrls[1])")
    }

    // MARK: - Round 6 Regression Tests (Dashboard 2-Tab + Filter Reset Skeleton + Uploader Creator Edge Case)

    @MainActor
    func testRound6_DashboardTwoTabClampFilterResetSkeletonAndStreamlinedNetwork() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [
            "/api/reporting/workforce-deep": 0.15
        ]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let query = url.query ?? ""
            let body: String
            if path == "/api/reporting/workforce-deep" {
                let isFiltered = query.contains("from=")
                let totalCount = isFiltered ? 42 : 120
                body = """
                {
                  "ok": true,
                  "workforce": {
                    "snapshot": {
                      "eligible_episode_total": \(totalCount),
                      "on_count": \(totalCount - 10),
                      "off_count": 10,
                      "unconfirmed_count": 0
                    },
                    "balance": {
                      "applicable": \(isFiltered ? "true" : "false"),
                      "new_episodes_in_period": {"total": \(totalCount)},
                      "by_status": {
                        "on": {"total_inflow_count": \(totalCount - 10)},
                        "off": {"total_inflow_count": 10},
                        "unconfirmed": {"total_inflow_count": 0}
                      }
                    },
                    "dimensions": {
                      "by_team": {
                        "buckets": [
                          {"key": "team_1", "display": "Team 1", "eligible_episode_count": 20, "on_count": 18, "off_count": 2, "unconfirmed_count": 0}
                        ]
                      }
                    }
                  }
                }
                """
            } else {
                body = """
                {"ok": true, "items": [], "groups": []}
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }
        defer {
            MockURLProtocol.pathDelaySec = [:]
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.r6dash.\(UUID().uuidString)")
        )
        let directEntry = DirectEntryService(httpClient: client)
        let workReportsService = WorkReportsAndReportingService(httpClient: client)
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: workReportsService
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "admin.user",
            fullName: "Admin User",
            permissions: ["entry_read", "entry_admin"],
            allowedWorkerTabs: ["all"]
        )
        vm.isAuthenticated = true

        // 1. Only 2 primary tabs exist; setting removed tabs clamps back to .overview
        XCTAssertEqual(DashboardSubTab.primaryTabs, [.overview, .teamReport])
        vm.selectedDashboardSubTab = .deepMetrics
        XCTAssertEqual(vm.selectedDashboardSubTab, .overview)
        vm.selectedDashboardSubTab = .duplicateCccd
        XCTAssertEqual(vm.selectedDashboardSubTab, .overview)
        vm.selectedDashboardSubTab = .cccdReview
        XCTAssertEqual(vm.selectedDashboardSubTab, .overview)
        vm.selectedDashboardSubTab = .teamReport
        XCTAssertEqual(vm.selectedDashboardSubTab, .teamReport)

        // 2. Initial load (even with includeCccdTabs: true) never calls duplicate-cccd or cccd-review APIs
        vm.applyDatePreset(.all, reload: false)
        await vm.loadDashboardData(includeCccdTabs: true, force: true)
        XCTAssertTrue(vm.hasLoadedDashboardInSession)
        XCTAssertFalse(vm.isLoadingDashboard)
        XCTAssertEqual(vm.generalOverview.kpis.totalHeadcount, 120)
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 120)
        XCTAssertEqual(vm.teamReport.teams.count, 1)
        XCTAssertEqual(vm.teamScopeOptions.count, 1)
        XCTAssertNotNil(vm.selectedTeamReport)

        let initialUrls = MockURLProtocol.recordedUrls()
        XCTAssertFalse(initialUrls.contains(where: { $0.contains("duplicate-cccd") }))
        XCTAssertFalse(initialUrls.contains(where: { $0.contains("cccd-review") }))

        // 3. Changing date preset immediately clears stale data and triggers skeleton state before network completes
        vm.applyDatePreset(.lastMonth, reload: true)
        XCTAssertFalse(vm.hasLoadedDashboardInSession, "hasLoadedDashboardInSession must reset immediately on filter change")
        XCTAssertTrue(vm.isLoadingDashboard, "isLoadingDashboard must become true immediately on filter change")
        XCTAssertEqual(vm.generalOverview.kpis.totalHeadcount, 0, "Stale generalOverview KPIs must be cleared immediately")
        XCTAssertNil(vm.generalOverviewSnapshot, "Stale generalOverviewSnapshot must be cleared immediately")
        XCTAssertNil(vm.selectedTeamReport, "Stale selectedTeamReport must be cleared immediately")
        XCTAssertTrue(vm.teamReport.teams.isEmpty, "Stale teamReport must be cleared immediately")

        // Wait for delayed reload task to complete
        for _ in 0..<25 {
            if vm.hasLoadedDashboardInSession && !vm.isLoadingDashboard {
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertTrue(vm.hasLoadedDashboardInSession, "hasLoadedDashboardInSession must become true after network completion")
        XCTAssertFalse(vm.isLoadingDashboard)
        XCTAssertEqual(vm.generalOverview.kpis.totalHeadcount, 42)
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 42)
    }

    @MainActor
    func testRound6_UploaderWithNewEntryPermissionCanOpenWorkersGuidanceWithoutWorkersApiCall() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let resp = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data("{\"ok\":true,\"projects\":[]}".utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.r6uploader.\(UUID().uuidString)")
        )
        let directEntry = DirectEntryService(httpClient: client)
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry
        )

        let uploaderCreator = MiniBiUser(
            id: "cccc1111-2222-4333-8444-555555555555",
            username: "creator.uploader",
            fullName: "Người Nhập Liệu",
            permissions: ["entry_create", "submission_create"],
            allowedWorkerTabs: ["uploader"]
        )
        vm.currentUser = uploaderCreator
        vm.isAuthenticated = true

        XCTAssertTrue(vm.visibleWorkerTabs.isEmpty)
        XCTAssertTrue(vm.canAccessNewWorkerEntry)
        XCTAssertTrue(
            MiniBiNavDestination.resolveMainNavigationDestinations(for: uploaderCreator).contains(.workers),
            "Uploader account with canAccessNewWorkerEntry must still see Nhân sự menu to reach + Cấp mới"
        )

        vm.navigateTo(.workers)
        XCTAssertEqual(vm.currentDestination, .workers)
        await vm.loadWorkers(resetPage: true)
        XCTAssertFalse(
            MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/workers") }),
            "WorkersScreen must fail-closed and never call /api/direct-entry/workers when visibleWorkerTabs is empty"
        )

        vm.navigateTo(.newEntry)
        XCTAssertEqual(vm.currentDestination, .newEntry)
    }

    // MARK: - Round 7: Full Name Resolution for Login Handles, Gender Label & Recruitment Filters

    @MainActor
    func testRound7_LoginHandleDetectionAndRealVietnameseFullNameResolution() async throws {
        // 1. Login handle detection rules & HRPartner Brand Logo asset availability
        XCTAssertNotNil(UIImage(named: "hrpartner_logo"), "hrpartner_logo asset must exist in main bundle for TopAppBar brand logo")
        XCTAssertTrue(MiniBiUser.looksLikeLoginHandle("sampt.td", username: "sampt.td"))
        XCTAssertTrue(MiniBiUser.looksLikeLoginHandle("sampt.td"))
        XCTAssertTrue(MiniBiUser.looksLikeLoginHandle("luanpt_01"))
        XCTAssertTrue(MiniBiUser.looksLikeLoginHandle("sampt@hrpartner.vn"))
        XCTAssertTrue(MiniBiUser.looksLikeLoginHandle("   "))
        XCTAssertFalse(MiniBiUser.looksLikeLoginHandle("Phạm Thái Sâm", username: "sampt.td"))
        XCTAssertFalse(MiniBiUser.looksLikeLoginHandle("Nhân sự Mặc Định"))

        // 2. Active resolution via /api/attendance/history?limit=1 + Keychain cache + SavedLoginAccount update
        let samUserId = "77777777-2222-4333-8444-555555555501"
        var attendanceHistoryCallCount = 0

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = try XCTUnwrap(req.url)
            let fullUrl = url.absoluteString
            let body: String
            if fullUrl.contains("/api/auth/login") || fullUrl.contains("/api/auth/session") || fullUrl.contains("/api/direct-entry/session") {
                body = """
                {
                  "ok": true,
                  "token": "tok-sam-r7",
                  "actor": {
                    "app_user_id": "\(samUserId)",
                    "username": "sampt.td",
                    "display_name": "sampt.td",
                    "self_recruiter_suggestion": "rec-sam-01",
                    "capabilities": ["entry_read", "entry_create"],
                    "allowed_worker_tabs": ["recruited"]
                  }
                }
                """
            } else if fullUrl.contains("/api/attendance/history") {
                attendanceHistoryCallCount += 1
                body = """
                {
                  "ok": true,
                  "data": {
                    "items": [
                      {
                        "id": "att-sam-1",
                        "employee_display_name": "Phạm Thái Sâm",
                        "checked_in_at": "2026-11-12T08:00:00Z",
                        "status": "VALID"
                      }
                    ]
                  }
                }
                """
            } else {
                body = #"{"ok":true}"#
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.r7sam.\(UUID().uuidString)")
        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: keychain)
        repo.saveLoginAccount(identifier: "sampt.td", password: "secret", displayName: "sampt.td")

        let loginResult = await repo.login(identifier: "sampt.td", password: "secret")
        guard case .success(let loggedInUser, _) = loginResult else {
            XCTFail("Expected login success")
            return
        }
        XCTAssertEqual(loggedInUser.fullName, "Phạm Thái Sâm")
        XCTAssertEqual(loggedInUser.selfRecruiterSuggestion, "rec-sam-01")
        XCTAssertEqual(attendanceHistoryCallCount, 1)
        XCTAssertEqual(repo.getCachedResolvedFullName(forUserId: samUserId, username: "sampt.td"), "Phạm Thái Sâm")
        XCTAssertEqual(repo.getSavedLoginAccounts().first?.displayName, "Phạm Thái Sâm")

        // Subsequent session restore hits Keychain cache immediately without calling /api/attendance/history again
        let sessionResult = await repo.fetchCurrentUser()
        guard case .success(let restoredUser, _) = sessionResult else {
            XCTFail("Expected fetchCurrentUser success")
            return
        }
        XCTAssertEqual(restoredUser.fullName, "Phạm Thái Sâm")
        XCTAssertEqual(attendanceHistoryCallCount, 1, "Cached full name must prevent redundant fallback network calls")

        // 3. Fallback chain via /api/leave/me + /api/direct-entry/catalog when attendance history & obligations have no items
        let recUserId = "77777777-2222-4333-8444-555555555502"
        MockURLProtocol.requestHandler = { req in
            let url = try XCTUnwrap(req.url)
            let fullUrl = url.absoluteString
            let body: String
            if fullUrl.contains("/api/auth/session") || fullUrl.contains("/api/direct-entry/session") {
                body = """
                {
                  "ok": true,
                  "actor": {
                    "app_user_id": "\(recUserId)",
                    "username": "sampt.td",
                    "display_name": "sampt.td",
                    "self_recruiter_suggestion": "rec-sam-02",
                    "capabilities": ["entry_read"]
                  }
                }
                """
            } else if fullUrl.contains("/api/attendance/history") {
                body = #"{"ok":true,"data":{"items":[]}}"#
            } else if fullUrl.contains("/api/work-reports/obligations") {
                body = #"{"ok":true,"items":[]}"#
            } else if fullUrl.contains("/api/leave/me") {
                body = """
                {
                  "ok": true,
                  "data": {
                    "account": {
                      "app_user_id": "\(recUserId)",
                      "display_name": "sampt.td",
                      "recruiter_id": "rec-sam-02"
                    }
                  }
                }
                """
            } else if fullUrl.contains("/api/direct-entry/catalog") {
                body = """
                {
                  "ok": true,
                  "projects": [],
                  "recruiters": [
                    {"recruiter_id": "rec-sam-02", "display_name": "Phạm Thái Sâm"}
                  ],
                  "banks": [],
                  "labor_types": []
                }
                """
            } else {
                body = #"{"ok":true}"#
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let keychain2 = KeychainStore(serviceName: "com.aistudio.minibi.r7sam2.\(UUID().uuidString)")
        let repo2 = MiniBiRepository(httpClient: client, keychain: keychain2)
        let sessionResult2 = await repo2.fetchCurrentUser()
        guard case .success(let catalogResolvedUser, _) = sessionResult2 else {
            XCTFail("Expected fetchCurrentUser success via catalog fallback")
            return
        }
        XCTAssertEqual(catalogResolvedUser.fullName, "Phạm Thái Sâm")
    }

    @MainActor
    func testRound7_RecruitmentPostsGenderLabelFiltersAndAutoLoadPages() async throws {
        // 1. Gender label for ANY must be "Nam/Nữ" (not "Cặp Nam/Nữ")
        XCTAssertEqual(RecruitmentPostContract.genderRequirementLabels["ANY"], "Nam/Nữ")

        let brief1 = "77777777-2222-4333-8444-666666666601"
        let brief2 = "77777777-2222-4333-8444-666666666602"
        let brief3 = "77777777-2222-4333-8444-666666666603"
        let ipQuangChau = "aaaaaaaa-1111-4222-8333-444444444402"
        let ipVanTrung = "bbbbbbbb-1111-4222-8333-444444444402"

        let post1Json = Self.makeRecruitmentPostJson(
            briefId: brief1,
            projectName: "Luxshare Quang Châu 1",
            creatorName: "Phạm Thái Sâm",
            managerName: "Quản Lý 1",
            industrialParkId: ipQuangChau,
            industrialParkCode: "KCN_QUANG_CHAU",
            industrialParkName: "KCN Quang Châu",
            laborTypesJson: #"{"labor_type_key": "THOI_VU", "display_name": "Thời vụ"}"#
        )
        let post2Json = Self.makeRecruitmentPostJson(
            briefId: brief2,
            projectName: "Foxconn Vân Trung 2",
            creatorName: "Phạm Thái Sâm",
            managerName: "Quản Lý 2",
            industrialParkId: ipVanTrung,
            industrialParkCode: "KCN_VAN_TRUNG",
            industrialParkName: "KCN Vân Trung",
            laborTypesJson: #"{"labor_type_key": "CHINH_THUC", "display_name": "Chính thức"}"#
        )
        let post3Json = Self.makeRecruitmentPostJson(
            briefId: brief3,
            projectName: "Goertek Quang Châu 3",
            creatorName: "Phạm Thái Sâm",
            managerName: "Quản Lý 3",
            industrialParkId: ipQuangChau,
            industrialParkCode: "KCN_QUANG_CHAU",
            industrialParkName: "KCN Quang Châu",
            laborTypesJson: #"{"labor_type_key": "CHINH_THUC", "display_name": "Chính thức"}"#
        )

        let detailObj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data("{\"ok\":true,\"data\":{\"post\":\(post1Json)}}".utf8)) as? [String: Any])
        let parsedDetail = try RecruitmentPostContract.parseDetailEnvelope(detailObj)
        let cardVm = RecruitmentPostContract.toCardViewModel(parsedDetail)
        let detailVm = RecruitmentPostContract.toDetailViewModel(parsedDetail)
        XCTAssertEqual(cardVm.genderDisplay, "Nam/Nữ")
        XCTAssertEqual(detailVm.section2CandidateRequirements.genderDisplay, "Nam/Nữ")
        XCTAssertEqual(cardVm.industrialParkId, ipQuangChau)
        XCTAssertEqual(cardVm.industrialParkName, "KCN Quang Châu")
        XCTAssertEqual(cardVm.laborTypes.map(\.laborTypeKey), ["THOI_VU"])

        // 2. ViewModel KCN + Hình thức filtering and auto-loading all pages
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = try XCTUnwrap(req.url)
            let fullUrl = url.absoluteString
            let body: String
            if fullUrl.contains("/api/recruitment-posts?") {
                if fullUrl.contains("cursor=cur-r7-p2") {
                    body = """
                    {
                      "ok": true,
                      "data": {
                        "items": [\(post3Json)],
                        "page_size": 10,
                        "has_more": false,
                        "next_cursor": null,
                        "snapshot_token": "snap-r7"
                      }
                    }
                    """
                } else {
                    body = """
                    {
                      "ok": true,
                      "data": {
                        "items": [\(post1Json), \(post2Json)],
                        "page_size": 10,
                        "has_more": true,
                        "next_cursor": "cur-r7-p2",
                        "snapshot_token": "snap-r7"
                      }
                    }
                    """
                }
            } else {
                body = #"{"ok":true}"#
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.r7rec.\(UUID().uuidString)"))
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            salaryAdvanceService: SalaryAdvanceService(httpClient: client),
            recruitmentPostService: RecruitmentPostService(httpClient: client)
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa0023-2222-4333-8444-555555555599",
            username: "sampt.td",
            fullName: "Phạm Thái Sâm",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true

        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertEqual(vm.recruitmentPosts.map(\.briefId), [brief1, brief2])
        XCTAssertTrue(vm.recruitmentPostsHasMore)
        XCTAssertFalse(vm.hasActiveRecruitmentPostFilter)
        XCTAssertEqual(vm.filteredRecruitmentPosts.map(\.briefId), [brief1, brief2])

        // Selecting KCN filter triggers auto-loading of remaining pages
        await vm.selectRecruitmentIndustrialParkFilter(ipQuangChau)
        XCTAssertTrue(vm.hasActiveRecruitmentPostFilter)
        XCTAssertEqual(vm.recruitmentPosts.map(\.briefId), [brief1, brief2, brief3])
        XCTAssertEqual(vm.filteredRecruitmentPosts.map(\.briefId), [brief1, brief3])
        XCTAssertEqual(vm.availableRecruitmentIndustrialParkFilters.map(\.industrialParkId), [ipQuangChau, ipVanTrung])
        XCTAssertEqual(vm.availableRecruitmentLaborTypeFilters.map(\.laborTypeKey), ["CHINH_THUC", "THOI_VU"])

        // Combining KCN + Hình thức filter narrows down to brief3
        await vm.selectRecruitmentLaborTypeFilter("CHINH_THUC")
        XCTAssertEqual(vm.filteredRecruitmentPosts.map(\.briefId), [brief3])

        // Pull-to-refresh preserves active filters and auto-loads remaining pages
        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertEqual(vm.selectedRecruitmentIndustrialParkId, ipQuangChau)
        XCTAssertEqual(vm.selectedRecruitmentLaborTypeKey, "CHINH_THUC")
        XCTAssertEqual(vm.recruitmentPosts.map(\.briefId), [brief1, brief2, brief3])
        XCTAssertEqual(vm.filteredRecruitmentPosts.map(\.briefId), [brief3])

        // Clearing filters restores full list
        vm.clearRecruitmentPostFilters()
        XCTAssertFalse(vm.hasActiveRecruitmentPostFilter)
        XCTAssertNil(vm.selectedRecruitmentIndustrialParkId)
        XCTAssertNil(vm.selectedRecruitmentLaborTypeKey)
        XCTAssertEqual(vm.filteredRecruitmentPosts.map(\.briefId), [brief1, brief2, brief3])

        // Logout resets filters to nil
        await vm.selectRecruitmentIndustrialParkFilter(ipVanTrung)
        await vm.selectRecruitmentLaborTypeFilter("CHINH_THUC")
        await vm.performLogout()
        XCTAssertNil(vm.selectedRecruitmentIndustrialParkId)
        XCTAssertNil(vm.selectedRecruitmentLaborTypeKey)
        XCTAssertTrue(vm.recruitmentPosts.isEmpty)
    }

    @MainActor
    func testRound8_RecruitmentAutoLoadAllPagesAndKcnJobCountsAndDateNavigatorNoFutureDates() async throws {
        // 1. Verify HrpDateNavigatorBar never shows future dates when allowFutureDates == false
        // 2026-11-12 is Thursday (T5)
        let days = HrpDateNavigatorBar.computeWeekDays(
            selectedDateIso: "2026-11-12",
            todayDateIso: "2026-11-12",
            allowFutureDates: false,
            currentWindowEndIso: nil
        )
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(
            days.map(\.id),
            ["2026-11-06", "2026-11-07", "2026-11-08", "2026-11-09", "2026-11-10", "2026-11-11", "2026-11-12"]
        )
        XCTAssertEqual(
            days.map(\.weekdayShort),
            ["T6", "T7", "CN", "T2", "T3", "T4", "T5"]
        )
        XCTAssertTrue(days.allSatisfy { !$0.isDisabled && $0.id <= "2026-11-12" })
        XCTAssertTrue(days.last?.isSelected == true)
        XCTAssertTrue(days.last?.isToday == true)

        // Clamping window end when currentWindowEndIso > todayDateIso
        let clampedWindowEnd = HrpDateNavigatorBar.resolveWindowEndDateIso(
            selectedDateIso: "2026-11-10",
            todayDateIso: "2026-11-12",
            allowFutureDates: false,
            currentWindowEndIso: "2026-11-20"
        )
        XCTAssertEqual(clampedWindowEnd, "2026-11-12")

        // When allowFutureDates == true (e.g. leave creation if ever enabled), fixed Mon-Sun week is preserved
        let futureAllowedDays = HrpDateNavigatorBar.computeWeekDays(
            selectedDateIso: "2026-11-12",
            todayDateIso: "2026-11-12",
            allowFutureDates: true,
            currentWindowEndIso: nil
        )
        XCTAssertEqual(
            futureAllowedDays.map(\.id),
            ["2026-11-09", "2026-11-10", "2026-11-11", "2026-11-12", "2026-11-13", "2026-11-14", "2026-11-15"]
        )

        // 2. Verify Recruitment include_facets=true server-indexed facets (page_size=10 single-page load, job_count >= 1)
        let ipAn = "10000000-0000-4000-8000-000000000301"
        let ipAng = "10000000-0000-4000-8000-000000000302"
        let ipBaThien = "55555555-5555-4555-8555-555555555555"
        let ipZero = "10000000-0000-4000-8000-000000000399"
        let snap1 = "dddd0001-2222-4333-8444-555555555501"
        let cursor1 = "eeee0001-2222-4333-8444-555555555501"

        XCTAssertEqual(
            RecruitmentPostContract.buildListPath(
                pageSize: 10,
                cursor: nil,
                snapshotToken: nil,
                industrialParkId: ipBaThien,
                laborTypeKey: "CHINH_THUC",
                includeFacets: true
            ),
            "/api/recruitment-posts?include_facets=true&page_size=10&industrial_park_id=\(ipBaThien)&labor_type_key=CHINH_THUC"
        )

        func makeItemJson(idx: Int, ipId: String, ipCode: String, ipName: String, laborKey: String, laborLabel: String) -> String {
            let briefId = String(format: "888800%02d-2222-4333-8444-555555555500", idx)
            return Self.makeRecruitmentPostJson(
                briefId: briefId,
                projectName: "Compal \(idx)",
                creatorName: "Phạm Thái Sâm",
                managerName: "Quản Lý \(idx)",
                industrialParkId: ipId,
                industrialParkCode: ipCode,
                industrialParkName: ipName,
                laborTypesJson: #"{"labor_type_key": "\#(laborKey)", "display_name": "\#(laborLabel)"}"#
            )
        }

        let page1Items = [
            makeItemJson(idx: 1, ipId: ipBaThien, ipCode: "VP_BA_THIEN_1", ipName: "KCN Bá Thiện 1", laborKey: "CHINH_THUC", laborLabel: "Chính thức"),
            makeItemJson(idx: 2, ipId: ipBaThien, ipCode: "VP_BA_THIEN_1", ipName: "KCN Bá Thiện 1", laborKey: "CHINH_THUC", laborLabel: "Chính thức"),
            makeItemJson(idx: 3, ipId: ipAng, ipCode: "AA_ANG", ipName: "KCN Ang", laborKey: "THOI_VU", laborLabel: "Thời vụ")
        ].joined(separator: ",")

        let filteredBaThienItems = [
            makeItemJson(idx: 1, ipId: ipBaThien, ipCode: "VP_BA_THIEN_1", ipName: "KCN Bá Thiện 1", laborKey: "CHINH_THUC", laborLabel: "Chính thức"),
            makeItemJson(idx: 2, ipId: ipBaThien, ipCode: "VP_BA_THIEN_1", ipName: "KCN Bá Thiện 1", laborKey: "CHINH_THUC", laborLabel: "Chính thức")
        ].joined(separator: ",")

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let fullUrl = url.absoluteString
            let body: String
            if fullUrl.contains("/api/recruitment-posts?") {
                if fullUrl.contains("industrial_park_id=\(ipBaThien)") {
                    body = """
                    {
                      "ok": true,
                      "data": {
                        "items": [\(filteredBaThienItems)],
                        "page_size": 10,
                        "has_more": true,
                        "next_cursor": "\(cursor1)",
                        "snapshot_token": "\(snap1)",
                        "total_count": 20,
                        "industrial_parks": [
                          {
                            "industrial_park_id": "\(ipBaThien)",
                            "industrial_park_code": "VP_BA_THIEN_1",
                            "display_name": "KCN Bá Thiện 1",
                            "active": true,
                            "job_count": 20
                          }
                        ],
                        "labor_types": [
                          {
                            "labor_type_key": "CHINH_THUC",
                            "display_name": "Chính thức",
                            "job_count": 20
                          }
                        ]
                      }
                    }
                    """
                } else {
                    body = """
                    {
                      "ok": true,
                      "data": {
                        "items": [\(page1Items)],
                        "page_size": 10,
                        "has_more": true,
                        "next_cursor": "\(cursor1)",
                        "snapshot_token": "\(snap1)",
                        "total_count": 25,
                        "industrial_parks": [
                          {
                            "industrial_park_id": "\(ipAn)",
                            "industrial_park_code": "ZZ_AN_NFD",
                            "display_name": "KCN Án",
                            "active": true,
                            "job_count": 2
                          },
                          {
                            "industrial_park_id": "\(ipAng)",
                            "industrial_park_code": "AA_ANG",
                            "display_name": "KCN Ang",
                            "active": true,
                            "job_count": 3
                          },
                          {
                            "industrial_park_id": "\(ipBaThien)",
                            "industrial_park_code": "VP_BA_THIEN_1",
                            "display_name": "KCN Bá Thiện 1",
                            "active": true,
                            "job_count": 20
                          },
                          {
                            "industrial_park_id": "\(ipZero)",
                            "industrial_park_code": "ZZ_ZERO",
                            "display_name": "KCN Rỗng",
                            "active": true,
                            "job_count": 0
                          }
                        ],
                        "labor_types": [
                          {
                            "labor_type_key": "CHINH_THUC",
                            "display_name": "Chính thức",
                            "job_count": 20
                          },
                          {
                            "labor_type_key": "THOI_VU",
                            "display_name": "Thời vụ",
                            "job_count": 5
                          }
                        ]
                      }
                    }
                    """
                }
            } else {
                body = #"{"ok":true}"#
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.r8rec.\(UUID().uuidString)"))
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            salaryAdvanceService: SalaryAdvanceService(httpClient: client),
            recruitmentPostService: RecruitmentPostService(httpClient: client)
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa0024-2222-4333-8444-555555555599",
            username: "sampt.td",
            fullName: "Phạm Thái Sâm",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true

        // Initial page 1 load ONLY fetches 1 page (`include_facets=true&page_size=10`), no background multi-page loop
        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertEqual(vm.recruitmentPosts.count, 3)
        XCTAssertTrue(vm.recruitmentPostsHasMore)
        XCTAssertEqual(vm.recruitmentTotalCount, 25)
        XCTAssertEqual(vm.recruitmentCatalogTotalJobCount, 25)
        XCTAssertEqual(vm.recruitmentHeaderBadgeText, "25")
        XCTAssertFalse(vm.recruitmentHeaderBadgeText?.contains("+") == true)
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("include_facets=true") && $0.contains("page_size=10") }))
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("cursor=\(cursor1)") }))

        // Filter menus must include all KCNs and Labor Types from server facets with job_count >= 1
        let kcnFilters = vm.availableRecruitmentIndustrialParkFilters
        XCTAssertEqual(
            kcnFilters.map(\.formattedLabel),
            ["KCN Án (2)", "KCN Ang (3)", "KCN Bá Thiện 1 (20)"]
        )

        let laborFilters = vm.availableRecruitmentLaborTypeFilters
        XCTAssertEqual(
            laborFilters.map(\.formattedLabel),
            ["Chính thức (20)", "Thời vụ (5)"]
        )

        // Selecting KCN Bá Thiện 1 requests server-filtered page 1 (`industrial_park_id=...`) while keeping full catalog facets
        await vm.selectRecruitmentIndustrialParkFilter(ipBaThien)
        XCTAssertEqual(vm.filteredRecruitmentPosts.count, 2)
        XCTAssertEqual(vm.recruitmentTotalCount, 20)
        XCTAssertEqual(vm.recruitmentCatalogTotalJobCount, 25)
        XCTAssertEqual(vm.recruitmentHeaderBadgeText, "20/25")
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("industrial_park_id=\(ipBaThien)") }))
        XCTAssertEqual(
            vm.availableRecruitmentIndustrialParkFilters.map(\.formattedLabel),
            ["KCN Án (2)", "KCN Ang (3)", "KCN Bá Thiện 1 (20)"]
        )
        XCTAssertEqual(
            vm.availableRecruitmentLaborTypeFilters.map(\.formattedLabel),
            ["Chính thức (20)", "Thời vụ (5)"]
        )

        // Work report history date clamps future date to todayVietnamIsoDate
        let todayIso = LeaveContract.todayVietnamIsoDate()
        vm.workReportHistorySelectedDate = "2099-12-31"
        vm.selectWorkReportHistoryDate("2099-12-31")
        XCTAssertEqual(vm.workReportHistorySelectedDate, todayIso)
    }

    // MARK: - Round 9: Dashboard Reporting Parity with Android & Zero Fake `on_count` Defaults

    @MainActor
    func testRound9_DashboardTeamReportNoFakeOnCountAndHiringSummaryAndDrillDownPagination() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { request in
            let url = request.url!
            let path = url.path
            let query = url.query ?? ""

            if path == "/api/reporting/workforce-deep" {
                let body = """
                {
                  "ok": true,
                  "workforce": {
                    "as_of_date": "2026-11-12",
                    "snapshot": {
                      "eligible_episode_total": 300,
                      "on_count": 240,
                      "off_count": 45,
                      "unconfirmed_count": 15
                    },
                    "dimensions": {
                      "by_team": {
                        "buckets": [
                          {"key": "team:team_1", "display": "Nhóm Tuyển dụng 1", "eligible_episode_count": 232, "on_count": 190, "off_count": 32, "unconfirmed_count": 10},
                          {"key": "team:team_2", "display": "Nhóm Tuyển dụng 2", "eligible_episode_count": 68, "on_count": 50, "off_count": 13, "unconfirmed_count": 5}
                        ]
                      },
                      "by_recruiter": {
                        "buckets": [
                          {"key": "rec_trang", "display": "VD Trang Way", "eligible_episode_count": 33},
                          {"key": "rec_hung", "display": "Nguyễn Văn Hùng", "eligible_episode_count": 199}
                        ]
                      },
                      "by_project": {
                        "buckets": [
                          {"key": "proj_a", "display": "Dự án Luxshare", "eligible_episode_count": 180},
                          {"key": "proj_b", "display": "Dự án Compal", "eligible_episode_count": 120}
                        ]
                      }
                    }
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path == "/api/reporting/team-report" {
                let isTeam1 = query.contains("dGVhbV8x")
                    || query.contains("VEVBTTE")
                    || query.contains("VEVBTV8x")
                    || query.contains("team_1")
                let isTeam2 = !isTeam1
                if isTeam2 && query.contains("from=") {
                    // Simulate server returning 400 INVALID_FILTER when team_2 has 0 new recruits in filtered period
                    let errBody = #"{"ok":false,"error":{"code":"INVALID_FILTER","message":"No rows in period"}}"#
                    let resp = HTTPURLResponse(url: url, statusCode: 400, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                    return (resp, Data(errBody.utf8))
                } else if isTeam2 {
                    let body = """
                    {
                      "ok": true,
                      "bucket": {"key": "team:team_2", "display": "Nhóm Tuyển dụng 2"},
                      "report": {
                        "recruitedTotal": 68,
                        "activeRecruiterCount": 2,
                        "activeProjectCount": 1
                      }
                    }
                    """
                    let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                    return (resp, Data(body.utf8))
                } else {
                    // team_1 report: byRecruiter only has recruitedCount (NO on_count!)
                    let body = """
                    {
                      "ok": true,
                      "bucket": {"key": "team:team_1", "display": "Nhóm Tuyển dụng 1"},
                      "report": {
                        "recruitedTotal": 232,
                        "activeRecruiterCount": 2,
                        "activeProjectCount": 2,
                        "byDate": [
                          {"businessDate": "2026-11-01", "recruitedCount": 10},
                          {"businessDate": "2026-11-02", "recruitedCount": 25},
                          {"businessDate": "2026-11-03", "recruitedCount": 0},
                          {"businessDate": "2026-11-04", "recruitedCount": 13}
                        ],
                        "byRecruiter": [
                          {"recruiterKey": "rec_trang", "recruiterDisplay": "VD Trang Way", "recruitedCount": 33},
                          {"recruiterKey": "rec_hung", "recruiterDisplay": "Nguyễn Văn Hùng", "recruitedCount": 199}
                        ],
                        "byProject": [
                          {"projectKey": "proj_a", "projectDisplay": "Dự án Luxshare", "recruitedCount": 150},
                          {"projectKey": "proj_b", "projectDisplay": "Dự án Compal", "recruitedCount": 82}
                        ]
                      },
                      "detail": {
                        "rows": [
                          {
                            "id": "row_1",
                            "businessDate": "2026-11-04",
                            "projectDisplay": "Dự án Luxshare",
                            "recruiterDisplay": "VD Trang Way",
                            "providerTypeDisplay": "Vendor",
                            "employmentTypeDisplay": "Thời vụ",
                            "recruitedCount": 5
                          }
                        ],
                        "nextCursor": "CURSOR_PAGE_2"
                      }
                    }
                    """
                    let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                    return (resp, Data(body.utf8))
                }
            } else if path == "/api/reporting/team-drill-down" {
                let body = """
                {
                  "ok": true,
                  "detail": {
                    "rows": [
                      {
                        "id": "row_2",
                        "businessDate": "2026-11-02",
                        "projectDisplay": "Dự án Compal",
                        "recruiterDisplay": "Nguyễn Văn Hùng",
                        "providerTypeDisplay": "Nội bộ HRP",
                        "employmentTypeDisplay": "Chính thức",
                        "recruitedCount": 12
                      }
                    ],
                    "nextCursor": null
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            }

            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(#"{"ok":true}"#.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.r9dash.\(UUID().uuidString)"))
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client)
        )
        vm.currentUser = MiniBiUser(
            id: "aaaa1111-2222-4333-8444-555555555555",
            username: "admin.user",
            fullName: "Admin User",
            permissions: ["entry_read", "entry_admin"],
            allowedWorkerTabs: ["all"],
            scopes: [ActorScopeGrant(kind: "all", reference: nil)]
        )
        vm.isAuthenticated = true

        vm.applyDatePreset(.all, reload: false)
        await vm.loadDashboardData(force: true)

        // 1. Verify GeneralOverviewSnapshot & TeamReportSnapshot do NOT invent fake `onCount = count`
        guard let overview = vm.generalOverviewSnapshot else {
            XCTFail("generalOverviewSnapshot must be loaded")
            return
        }
        XCTAssertEqual(overview.totalProfiles, 300)
        let ovTrang = overview.byRecruiter.first(where: { $0.display == "VD Trang Way" })
        XCTAssertNotNil(ovTrang)
        XCTAssertEqual(ovTrang?.count, 33)
        XCTAssertNil(ovTrang?.onCount, "onCount must be nil when Server JSON does not include on_count")
        XCTAssertNil(ovTrang?.offCount, "offCount must be nil when Server JSON does not include off_count")

        vm.selectDashboardSubTab(.teamReport)
        await vm.ensureSelectedTeamReportLoaded()
        guard let team1 = vm.selectedTeamReport else {
            XCTFail("selectedTeamReport must be lazy-loaded when opening .teamReport tab")
            return
        }
        XCTAssertEqual(team1.bucketKey, "team:team_1")
        XCTAssertEqual(team1.totalRecruited, 232)
        let teamTrang = team1.byRecruiter.first(where: { $0.display == "VD Trang Way" })
        XCTAssertNotNil(teamTrang)
        XCTAssertEqual(teamTrang?.count, 33)
        XCTAssertEqual(teamTrang?.sharePct ?? 0, 33.0 * 100.0 / 232.0, accuracy: 0.05) // ~14.22%
        XCTAssertNil(teamTrang?.onCount, "Team recruiter bucket must NEVER fake onCount = 33")
        XCTAssertNil(teamTrang?.offCount, "Team recruiter bucket must NEVER fake offCount = 0")

        // 2. Verify HiringDaySummary from `byDate` (3 active days: 10 + 25 + 13 = 48 -> avg = 16.0, peak = 25 on 2026-11-02)
        XCTAssertEqual(team1.activeHiringDays, 3)
        XCTAssertEqual(team1.avgPerActiveDay ?? 0, 16.0, accuracy: 0.01)
        XCTAssertEqual(team1.peakDailyCount, 25)
        XCTAssertEqual(team1.peakDateIso, "2026-11-02")

        // 3. Verify drill-down pagination via `/api/reporting/team-drill-down`
        XCTAssertEqual(team1.rows.count, 1)
        XCTAssertEqual(team1.nextCursor, "CURSOR_PAGE_2")
        await vm.loadMoreTeamDrillDown()
        XCTAssertEqual(vm.selectedTeamReport?.rows.count, 2)
        XCTAssertNil(vm.selectedTeamReport?.nextCursor)

        // 4. Verify switching to team_2 in a filtered period when Server returns 400 INVALID_FILTER (0 recruits in period)
        vm.filterStartDate = "2026-11-01"
        vm.filterEndDate = "2026-11-12"
        await vm.loadTeamReport("team:team_2")
        XCTAssertNil(vm.teamReportErrorMessage, "Valid team with 0 recruits in period must not show error")
        XCTAssertEqual(vm.selectedTeamReport?.bucketDisplay, "Nhóm Tuyển dụng 2")
        XCTAssertEqual(vm.selectedTeamReport?.totalRecruited, 0)
        XCTAssertTrue(vm.selectedTeamReport?.rows.isEmpty == true)
    }

    @MainActor
    func testRound9_ScopedDashboardTeamAndOwnAccountsFromDirectEntryWorkers() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { request in
            let url = request.url!
            let path = url.path
            if path == "/api/direct-entry/workers" {
                let body = """
                {
                  "ok": true,
                  "items": [
                    {
                      "ma_nld": "W001",
                      "ho_ten": "Công nhân A",
                      "du_an": "Dự án Foxconn",
                      "nguoi_tuyen": "Trần Thị B",
                      "ngay_vao_lam": "2026-11-05",
                      "employment_status_code": "ON",
                      "nganh_nghe": "Chính thức",
                      "provider_type": "internal",
                      "team_id": "team_1",
                      "team_display": "Nhóm Tuyển dụng 1"
                    },
                    {
                      "ma_nld": "W002",
                      "ho_ten": "Công nhân B",
                      "du_an": "Dự án Foxconn",
                      "nguoi_tuyen": "Trần Thị B",
                      "ngay_vao_lam": "2026-11-06",
                      "employment_status_code": "OFF",
                      "nganh_nghe": "Thời vụ",
                      "provider_type": "vendor",
                      "team_id": "team_1",
                      "team_display": "Nhóm Tuyển dụng 1"
                    }
                  ],
                  "total": 2,
                  "page": 1,
                  "total_pages": 1,
                  "has_more": false
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(#"{"ok":true}"#.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.r9scoped.\(UUID().uuidString)"))
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client)
        )

        // Team leader account (has "team" scope, not "all")
        vm.currentUser = MiniBiUser(
            id: "bbbb1111-2222-4333-8444-555555555555",
            username: "leader.user",
            fullName: "Team Leader",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["team", "recruited"],
            scopes: [
                ActorScopeGrant(kind: "team", reference: "team_1"),
                ActorScopeGrant(kind: "recruited", reference: nil)
            ]
        )
        vm.isAuthenticated = true
        vm.applyDatePreset(.all, reload: false)
        await vm.loadDashboardData(force: true)

        XCTAssertTrue(vm.canViewTeamReport)
        XCTAssertEqual(vm.generalOverviewSnapshot?.audienceKind, "team")
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 2)
        XCTAssertEqual(vm.generalOverviewSnapshot?.workingCount, 1)
        XCTAssertEqual(vm.generalOverviewSnapshot?.leftCount, 1)
        XCTAssertEqual(vm.generalOverviewSnapshot?.secondaryGroupTitle, "Cơ cấu theo loại hình lao động")
        XCTAssertEqual(vm.selectedTeamReport?.totalRecruited, 2)
        XCTAssertEqual(vm.selectedTeamReport?.workingCount, 1)
        XCTAssertEqual(vm.selectedTeamReport?.leftCount, 1)

        // Personal recruiter account (only "recruited" scope -> canViewTeamReport must be false)
        vm.currentUser = MiniBiUser(
            id: "cccc1111-2222-4333-8444-555555555555",
            username: "recruiter.user",
            fullName: "Recruiter User",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"],
            scopes: [ActorScopeGrant(kind: "recruited", reference: nil)]
        )
        await vm.loadDashboardData(force: true)
        XCTAssertFalse(vm.canViewTeamReport)
        XCTAssertEqual(vm.generalOverviewSnapshot?.audienceKind, "own")
        XCTAssertEqual(vm.generalOverviewSnapshot?.scopeDescription, "Cá nhân & dự án phụ trách")
        XCTAssertNil(vm.selectedTeamReport)

        // Non-recruitment account (e.g., Accounting / Marketing like Tạ Thị Thu Nga with no worker scopes)
        vm.currentUser = MiniBiUser(
            id: "dddd1111-2222-4333-8444-555555555555",
            username: "nga.ttt",
            fullName: "Tạ Thị Thu Nga",
            permissions: [],
            allowedWorkerTabs: [],
            scopes: []
        )
        await vm.loadDashboardData(force: true)
        XCTAssertEqual(vm.dashboardErrorMessage, "")
        XCTAssertFalse(vm.canViewTeamReport)
        XCTAssertEqual(vm.generalOverviewSnapshot?.audienceKind, "own")
        XCTAssertEqual(vm.generalOverviewSnapshot?.scopeDescription, "Cá nhân & dự án phụ trách")
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 0)
        XCTAssertNil(vm.selectedTeamReport)
    }

    @MainActor
    func testRound9_HrpBulletinMockupItemsAndCategoryFilter() throws {
        XCTAssertTrue(HrpBulletinContract.REMOTE_API_ENABLED)
        XCTAssertEqual(HrpBulletinContract.screenTitle, "Thông báo")
        XCTAssertEqual(HrpBulletinContract.markAllReadPath, "/api/bulletins/read-all")
        XCTAssertEqual(
            HrpBulletinContract.buildListPath(category: .hrNews, pageSize: 20, cursor: "cur_1"),
            "/api/bulletins?category=HR_NEWS&page_size=20&cursor=cur_1"
        )
        XCTAssertEqual(
            HrpBulletinContract.buildDetailPath(bulletinId: "bul_20261113_001"),
            "/api/bulletins/bul_20261113_001"
        )
        XCTAssertEqual(
            HrpBulletinContract.buildMarkReadPath(bulletinId: "bul_20261113_001"),
            "/api/bulletins/bul_20261113_001/read"
        )
        XCTAssertEqual(
            HrpBulletinContract.buildAttachmentContentPath(bulletinId: "bul_20261113_001", attachmentId: "att_1"),
            "/api/bulletins/bul_20261113_001/attachments/att_1/content"
        )

        let vm = MiniBiViewModel()
        vm.resetBulletinReadStateForTesting()
        defer { vm.resetBulletinReadStateForTesting() }

        XCTAssertFalse(vm.isBulletinSheetPresented)
        XCTAssertEqual(vm.selectedBulletinCategory, .all)
        XCTAssertTrue(vm.bulletinItems.isEmpty, "Live mode must not pre-populate mockup bulletin items")
        XCTAssertEqual(vm.unreadBulletinCount, 0)

        // Verify UIGraphicsImageRenderer, HrpCenteringZoomScrollView & UIGraphicsPDFRenderer 2-page PDF helpers
        let hrBulletin = try XCTUnwrap(HrpBulletinItem.defaultMockupItems.first)
        XCTAssertEqual(hrBulletin.title, "Tin nhân sự ngày 13-11-2026")
        XCTAssertEqual(hrBulletin.imageAttachments.count, 1)
        XCTAssertEqual(hrBulletin.pdfAttachments.count, 1)

        let imageAtt = try XCTUnwrap(hrBulletin.imageAttachments.first)
        let generatedImg = HrpBulletinMockupMediaGenerator.sampleImage(for: imageAtt, bulletin: hrBulletin)
        XCTAssertGreaterThan(generatedImg.size.width, 0)
        XCTAssertGreaterThan(generatedImg.size.height, 0)

        // Verify HrpCenteringZoomScrollView aspect-fit centering (no top-left clipping at 1x or 2x zoom)
        let zoomScroll = HrpCenteringZoomScrollView(image: generatedImg)
        zoomScroll.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        zoomScroll.layoutSubviews()
        XCTAssertEqual(zoomScroll.imageView.frame.origin, .zero)
        XCTAssertEqual(zoomScroll.imageView.frame.width, 390, accuracy: 1.0)
        XCTAssertGreaterThan(zoomScroll.contentInset.top, 200)
        zoomScroll.setZoomScale(2.0, animated: false)
        zoomScroll.scrollViewDidZoom(zoomScroll)
        XCTAssertEqual(zoomScroll.contentSize.width, 780, accuracy: 2.0)

        let pdfAtt = try XCTUnwrap(hrBulletin.pdfAttachments.first)
        let pdfUrl = try XCTUnwrap(HrpBulletinMockupMediaGenerator.samplePdfUrl(for: pdfAtt, bulletin: hrBulletin))
        let pdfDoc = try XCTUnwrap(PDFDocument(url: pdfUrl))
        XCTAssertEqual(pdfDoc.pageCount, 2)

        // Verify /api/bulletins JSON contract parser
        let parsedContractBulletin = try XCTUnwrap(HrpBulletinContract.parseBulletinItem([
            "id": "bul_20261113_999",
            "category": "HOLIDAY_SCHEDULE",
            "category_display": "Lịch nghỉ lễ",
            "title": "Lịch nghỉ lễ ngày Văn hóa Việt Nam",
            "summary": "Tóm tắt bản tin nghỉ lễ",
            "content_sections": ["Đoạn 1", "Đoạn 2"],
            "published_at": "2026-11-13T08:00:00Z",
            "published_date_display": "13-11-2026",
            "author_display": "Phòng HCNS",
            "is_pinned": true,
            "is_read": false,
            "attachment_summary": [
                "image_count": 1,
                "pdf_count": 1
            ],
            "attachments": [
                [
                    "id": "att_img_999",
                    "kind": "IMAGE",
                    "file_name": "banner.jpg",
                    "title": "Banner thông báo",
                    "mime_type": "image/jpeg",
                    "file_size_bytes": 384210,
                    "url": "https://bi.hrpartner.vn/api/bulletins/bul_20261113_999/attachments/att_img_999/content",
                    "thumbnail_url": "https://bi.hrpartner.vn/api/bulletins/bul_20261113_999/attachments/att_img_999/thumbnail",
                    "width": 1600,
                    "height": 900
                ],
                [
                    "id": "att_pdf_999",
                    "kind": "PDF",
                    "file_name": "quyet-dinh.pdf",
                    "title": "Quyết định nghỉ lễ",
                    "mime_type": "application/pdf",
                    "file_size_bytes": 1245184,
                    "url": "https://bi.hrpartner.vn/api/bulletins/bul_20261113_999/attachments/att_pdf_999/content",
                    "page_count": 2
                ]
            ]
        ]))
        XCTAssertEqual(parsedContractBulletin.id, "bul_20261113_999")
        XCTAssertEqual(parsedContractBulletin.category, .holidaySchedule)
        XCTAssertEqual(parsedContractBulletin.imageAttachments.count, 1)
        XCTAssertEqual(parsedContractBulletin.pdfAttachments.count, 1)
        XCTAssertEqual(parsedContractBulletin.pdfAttachments.first?.pageCount, 2)
    }

    @MainActor
    func testDirectEditEmploymentStatusAuthorizedByServerRowAndSessionCapabilitiesAndWorkerDetailsNestedKey() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [:]

        let userId = "aaaa1680-1111-4222-8333-444444444444"
        let entryId = "bbbb1680-2222-4333-8444-555555555555"

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/session" && method == "GET" {
                let body = """
                {
                  "ok": true,
                  "actor": {
                    "app_user_id": "\(userId)",
                    "full_name": "Nguyễn Thị Bích Thủy",
                    "allowed_worker_tabs": ["uploader", "all"],
                    "capabilities": ["entry_read", "entry_direct_edit", "submission_create", "entry_create"]
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path.contains("/api/direct-entry/entries/\(entryId)") && method == "GET" {
                let body = """
                {
                  "ok": true,
                  "entry": {
                    "entry_id": "\(entryId)",
                    "version": 1,
                    "employee_code": "hrp-2026-003729",
                    "display_name": "Trần Thị Mai",
                    "project_id": "jahwa_vina",
                    "project_display": "Công Ty Tnhh Jahwa Vina",
                    "recruiter_id": "22222222-3333-4444-8555-666666666666",
                    "recruiter_display": "VD Thịnh Vượng - Vendor",
                    "labor_type": "thoi_vu",
                    "labor_type_display": "Thời vụ",
                    "first_work_date": "2026-11-18",
                    "worker": {
                      "display_name": "Trần Thị Mai",
                      "gender": { "state": "provided", "value": "FEMALE" },
                      "national_id": { "state": "provided", "value": "008300003374" },
                      "national_id_issued_place": { "state": "provided", "value": "Bộ Công An" },
                      "phone": { "state": "provided", "value": "0984564502" }
                    },
                    "employment_status": {
                      "status": "ON",
                      "effective_date": "2026-11-18",
                      "version": 1
                    },
                    "allowed_actions": {
                      "view": true,
                      "direct_edit": true
                    }
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path.hasSuffix("/privileged-edit") && method == "POST" {
                let body = """
                {
                  "ok": true,
                  "entry": {
                    "entry_id": "\(entryId)",
                    "version": 2,
                    "employee_code": "hrp-2026-003729",
                    "display_name": "Trần Thị Mai",
                    "project_id": "jahwa_vina",
                    "project_display": "Công Ty Tnhh Jahwa Vina",
                    "recruiter_id": "22222222-3333-4444-8555-666666666666",
                    "recruiter_display": "VD Thịnh Vượng - Vendor",
                    "labor_type": "thoi_vu",
                    "labor_type_display": "Thời vụ",
                    "first_work_date": "2026-11-18",
                    "worker": {
                      "display_name": "Trần Thị Mai",
                      "gender": { "state": "provided", "value": "FEMALE" },
                      "national_id": { "state": "provided", "value": "008300003374" },
                      "national_id_issued_place": { "state": "provided", "value": "Bộ Công An" },
                      "phone": { "state": "provided", "value": "0984564502" }
                    },
                    "employment_status": {
                      "status": "OFF",
                      "effective_date": "2026-11-19",
                      "leave_reason": "Nghỉ việc cá nhân",
                      "version": 2
                    },
                    "allowed_actions": {
                      "view": true,
                      "direct_edit": true
                    }
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else {
                let body = """
                {"ok":true,"items":[]}
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            }
        }

        // 1. Verify parseWorkerItem parses personal fields nested under `"worker"` (including national_id_issued_place -> noiCapCccd)
        let parsedWorker = MiniBiRepository.parseWorkerItem([
            "entry_id": entryId,
            "employee_code": "hrp-2026-003729",
            "entry_version": 1,
            "first_work_date": "2026-11-18",
            "labor_type": "thoi_vu",
            "project": ["project_id": "jahwa_vina", "display_name": "Công Ty Tnhh Jahwa Vina"],
            "recruiter": ["recruiter_id": "22222222-3333-4444-8555-666666666666", "display_name": "VD Thịnh Vượng - Vendor"],
            "worker": [
                "display_name": "Trần Thị Mai",
                "gender": ["state": "provided", "value": "FEMALE"],
                "national_id": ["state": "provided", "value": "008300003374"],
                "national_id_issued_place": ["state": "provided", "value": "Bộ Công An"],
                "phone": ["state": "provided", "value": "0984564502"]
            ],
            "employment_status": [
                "status": "ON",
                "effective_date": "2026-11-18"
            ],
            "allowed_actions": [
                "view": true,
                "direct_edit": true
            ]
        ])
        XCTAssertEqual(parsedWorker.hoTen, "Trần Thị Mai")
        XCTAssertEqual(parsedWorker.gioiTinh, "Nữ")
        XCTAssertEqual(parsedWorker.soCccd, "008300003374")
        XCTAssertEqual(parsedWorker.noiCapCccd, "Bộ Công An")
        XCTAssertEqual(parsedWorker.sdt, "0984564502")
        XCTAssertTrue(parsedWorker.canDirectEdit)

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.repo168.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let salaryAdvance = SalaryAdvanceService(httpClient: client)

        // 2. Verify syncDirectEntrySession merges `actor.capabilities` into `user.permissions`
        let initialUser = MiniBiUser(
            id: userId,
            username: "thuynb.td",
            fullName: "Nguyễn Thị Bích Thủy",
            permissions: ["entry_read"],
            allowedWorkerTabs: []
        )
        let syncedUser = await repo.syncDirectEntrySession(for: initialUser)
        XCTAssertTrue(syncedUser.hasCapability("entry_direct_edit"))
        XCTAssertTrue(syncedUser.canLoadDirectEntryCatalog)

        // 3. Even if `user.permissions` only had `["entry_read"]` (row-level direct_edit granted by server),
        //    `openDirectEdit` and `submitDirectEditProfileAndDocuments` succeed when `worker.canDirectEdit == true`
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: directEntry,
            workReportsService: reporting,
            salaryAdvanceService: salaryAdvance
        )
        vm.currentUser = initialUser
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "jahwa_vina", displayName: "Công Ty Tnhh Jahwa Vina")]
        )

        await vm.openDirectEdit(parsedWorker)
        XCTAssertNil(vm.bannerMessage, "Must not block openDirectEdit with permission error banner when worker.canDirectEdit is true")
        XCTAssertNil(vm.directEditErrorMessage)
        XCTAssertEqual(vm.directEditBaselineDetail?.entryId, entryId)
        XCTAssertEqual(vm.directEditBaselineDetail?.soCccd, "008300003374")
        XCTAssertEqual(vm.directEditBaselineDetail?.noiCapCccd, "Bộ Công An")
        XCTAssertEqual(vm.directEditBaselineDetail?.sdt, "0984564502")

        var editForm = DirectEntryService.buildDirectEditFormInput(from: try XCTUnwrap(vm.directEditBaselineDetail))
        editForm.employmentStatusCode = "OFF"
        editForm.employmentEffectiveDate = "19/11/2026"
        editForm.leaveReason = "Nghỉ việc cá nhân"

        var didComplete = false
        await vm.submitDirectEditProfileAndDocuments(form: editForm, stagedFiles: [:]) {
            didComplete = true
        }
        XCTAssertTrue(didComplete)
        XCTAssertNil(vm.directEditErrorMessage)
        let postReqs = MockURLProtocol.recordedRequests().filter { $0.url.contains("/privileged-edit") }
        XCTAssertEqual(postReqs.count, 1)
        XCTAssertTrue(postReqs[0].bodyString.contains("\"status\":\"OFF\""))
        XCTAssertTrue(postReqs[0].bodyString.contains("\"leave_reason\":\"Nghỉ việc cá nhân\""))
    }

    // MARK: - Build 169: Attendance Metadata, Work Reports Analytics, RBAC & Leave Dept Fallback

    func testAttendanceOutbox11KeyMetadataContract() throws {
        let expectedKeys: Set<String> = [
            "latitude",
            "longitude",
            "accuracy_meters",
            "address_hint",
            "client_captured_at",
            "note",
            "idempotency_key",
            "photo_sha256",
            "time_source",
            "time_token",
            "elapsed_since_anchor_ms"
        ]

        // 1. DEVICE_CLOCK_UNVERIFIED -> exact 11 keys, NSNull for time_token & elapsed_since_anchor_ms
        let unverifiedItem = AttendanceOutboxItem(
            localId: "att-local-1",
            userKey: "nv001",
            idempotencyKey: "att-11111111-2222-4333-8444-555555555501",
            clientCapturedAt: "2026-11-26T08:30:00.000+07:00",
            timeSource: AttendanceTimeContract.sourceDeviceClockUnverified,
            timeToken: "stale-should-not-send",
            elapsedSinceAnchorMs: 1200,
            lat: 21.0285,
            lng: 105.8542,
            accuracyM: 12.5,
            photoSha256: "sha256-abc",
            photoSizeBytes: 2048,
            note: "Ca sáng",
            createdAtEpochMs: 1_764_120_600_000
        )
        let unverifiedMeta = AttendanceOutboxService.buildCheckInMetadataObject(for: unverifiedItem)
        XCTAssertEqual(Set(unverifiedMeta.keys), expectedKeys)
        XCTAssertEqual(unverifiedMeta["idempotency_key"] as? String, "11111111-2222-4333-8444-555555555501")
        XCTAssertEqual(unverifiedMeta["time_source"] as? String, AttendanceTimeContract.sourceDeviceClockUnverified)
        XCTAssertEqual(unverifiedMeta["address_hint"] as? String, "")
        XCTAssertEqual(unverifiedMeta["note"] as? String, "Ca sáng")
        XCTAssertEqual(unverifiedMeta["accuracy_meters"] as? Double, 12.5)
        XCTAssertTrue(unverifiedMeta["time_token"] is NSNull, "DEVICE_CLOCK_UNVERIFIED must emit NSNull for time_token")
        XCTAssertTrue(unverifiedMeta["elapsed_since_anchor_ms"] is NSNull, "DEVICE_CLOCK_UNVERIFIED must emit NSNull for elapsed_since_anchor_ms")

        let unverifiedJsonData = try JSONSerialization.data(withJSONObject: unverifiedMeta)
        let unverifiedJsonObj = try XCTUnwrap(JSONSerialization.jsonObject(with: unverifiedJsonData) as? [String: Any])
        XCTAssertTrue(unverifiedJsonObj["time_token"] is NSNull)
        XCTAssertTrue(unverifiedJsonObj["elapsed_since_anchor_ms"] is NSNull)

        // 2. SERVER_ANCHORED -> exact 11 keys, non-null time_token & elapsed_since_anchor_ms
        let anchoredItem = AttendanceOutboxItem(
            localId: "att-local-2",
            userKey: "nv001",
            idempotencyKey: "22222222-2222-4333-8444-555555555502",
            clientCapturedAt: "2026-11-26T08:35:00.000+07:00",
            timeSource: AttendanceTimeContract.sourceServerAnchored,
            timeToken: "anchor-jwt-token-xyz",
            elapsedSinceAnchorMs: 45_200,
            lat: 21.0285,
            lng: 105.8542,
            accuracyM: -5.0,
            photoSha256: "sha256-def",
            photoSizeBytes: 2048,
            note: "",
            createdAtEpochMs: 1_764_120_900_000
        )
        let anchoredMeta = AttendanceOutboxService.buildCheckInMetadataObject(for: anchoredItem)
        XCTAssertEqual(Set(anchoredMeta.keys), expectedKeys)
        XCTAssertEqual(anchoredMeta["accuracy_meters"] as? Double, 15.0)
        XCTAssertEqual(anchoredMeta["time_source"] as? String, AttendanceTimeContract.sourceServerAnchored)
        XCTAssertEqual(anchoredMeta["time_token"] as? String, "anchor-jwt-token-xyz")
        XCTAssertEqual(anchoredMeta["elapsed_since_anchor_ms"] as? Int64, 45_200)
    }

    @MainActor
    func testWorkReportsAnalyticsContractOptionsOverviewBreakdownAndSubTabGates() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [:]

        let tplId1 = "11111111-aaaa-4bbb-8ccc-000000000001"
        let tplId2 = "22222222-aaaa-4bbb-8ccc-000000000002"
        var returnEmptyTemplates = false

        MockURLProtocol.requestHandler = { req in
            let url = try XCTUnwrap(req.url)
            let path = url.path
            let body: String
            if path == "/api/work-reports/analytics/options" {
                if returnEmptyTemplates {
                    body = """
                    {
                      "ok": true,
                      "data": {
                        "effective_scope": "TEAM",
                        "templates": [],
                        "teams": [],
                        "assignees": []
                      }
                    }
                    """
                } else {
                    body = """
                    {
                      "ok": true,
                      "data": {
                        "effective_scope": "ALL",
                        "templates": [
                          {"template_id": "\(tplId1)", "code": "DAILY_RECRUIT", "name": "Báo cáo Tuyển dụng Ngày", "period_type": "DAILY"},
                          {"template_id": "\(tplId2)", "code": "WEEKLY_OPS", "name": "Báo cáo Tuần Vận hành", "period_type": "WEEKLY"}
                        ],
                        "teams": [
                          {"team_id": "team_north", "label": "Miền Bắc"}
                        ],
                        "assignees": [
                          {"assignee_id": "usr_1", "display_name": "Nguyễn Văn A"}
                        ]
                      }
                    }
                    """
                }
            } else if path == "/api/work-reports/analytics/overview" {
                body = """
                {
                  "ok": true,
                  "data": {
                    "compliance": {
                      "due_count": 20,
                      "completed_count": 16,
                      "on_time_count": 14,
                      "late_submitted_count": 2,
                      "pending_due_count": 1,
                      "overdue_missing_count": 2,
                      "exempted_count": 1,
                      "pending_review_count": 3,
                      "completion_rate": 0.8
                    },
                    "metrics": [
                      {
                        "metric_key": "new_candidates",
                        "label": "Ứng viên mới",
                        "unit": "người",
                        "sum_value": 124,
                        "avg_value": 7.75,
                        "count_valid": 16
                      },
                      {
                        "metric_key": "dropout_rate",
                        "label": "Ghi chú định tính",
                        "unit": "",
                        "sum_value": null,
                        "avg_value": null,
                        "count_valid": 0
                      }
                    ]
                  }
                }
                """
            } else if path == "/api/work-reports/analytics/breakdown" {
                body = """
                {
                  "ok": true,
                  "data": {
                    "items": [
                      {
                        "team_id": "team_north",
                        "team_name": "Miền Bắc",
                        "compliance": {
                          "due_count": 10,
                          "completed_count": 9,
                          "overdue_missing_count": 1,
                          "completion_rate": 0.9
                        }
                      }
                    ]
                  }
                }
                """
            } else {
                body = #"{"ok":true,"items":[]}"#
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let service = WorkReportsAndReportingService(httpClient: client)

        // 1. fetchAnalyticsOptions calls /api/work-reports/analytics/options (never /templates/selectable)
        let optsRes = await service.fetchAnalyticsOptions()
        guard case .success(let opts, _) = optsRes else {
            XCTFail("Expected fetchAnalyticsOptions to succeed")
            return
        }
        XCTAssertEqual(opts.effectiveScope, "ALL")
        XCTAssertEqual(opts.templates.count, 2)
        XCTAssertEqual(opts.templates[0].templateId, tplId1)
        XCTAssertEqual(opts.templates[0].id, tplId1)
        XCTAssertEqual(opts.teams.first?.label, "Miền Bắc")
        XCTAssertEqual(opts.assignees.first?.label, "Nguyễn Văn A")

        // 2. fetchAnalyticsSnapshot sends only allowlist params and parses compliance + metrics + breakdown
        let snapRes = await service.fetchAnalyticsSnapshot(
            templateId: tplId1,
            fromDate: "2026-11-01",
            toDate: "2026-11-26",
            teamId: "team_north",
            assigneeId: "usr_1",
            finality: "FINAL"
        )
        guard case .success(let snapshot, _) = snapRes else {
            XCTFail("Expected fetchAnalyticsSnapshot to succeed")
            return
        }
        XCTAssertEqual(snapshot.selectedTemplateId, tplId1)
        XCTAssertEqual(snapshot.kpis.totalObligations, 20)
        XCTAssertEqual(snapshot.kpis.submittedCount, 16)
        XCTAssertEqual(snapshot.kpis.onTimeCount, 14)
        XCTAssertEqual(snapshot.kpis.lateSubmittedCount, 2)
        XCTAssertEqual(snapshot.kpis.pendingDueCount, 1)
        XCTAssertEqual(snapshot.kpis.overdueCount, 2)
        XCTAssertEqual(snapshot.kpis.exemptedCount, 1)
        XCTAssertEqual(snapshot.kpis.pendingReviewCount, 3)
        XCTAssertEqual(snapshot.kpis.completionRate, 0.8, accuracy: 0.0001)
        XCTAssertEqual(snapshot.metrics.count, 2)
        XCTAssertEqual(snapshot.metrics[0].metricKey, "new_candidates")
        XCTAssertEqual(snapshot.metrics[0].sumValue, 124)
        XCTAssertEqual(snapshot.metrics[0].avgValue, 7.75)
        XCTAssertEqual(snapshot.metrics[0].countValid, 16)
        XCTAssertNil(snapshot.metrics[1].sumValue)
        XCTAssertNil(snapshot.metrics[1].avgValue)
        XCTAssertEqual(snapshot.byUnit.count, 1)
        XCTAssertEqual(snapshot.byUnit[0].groupLabel, "Miền Bắc")
        XCTAssertEqual(snapshot.byUnit[0].submittedCount, 9)
        XCTAssertEqual(snapshot.byUnit[0].overdueCount, 1)

        let urls = MockURLProtocol.recordedUrls()
        XCTAssertTrue(urls.contains(where: { $0.contains("/api/work-reports/analytics/options") }))
        XCTAssertFalse(urls.contains(where: { $0.contains("/templates/selectable") }))
        XCTAssertFalse(urls.contains(where: { $0.contains("/analytics/summary") }))
        let overviewUrl = try XCTUnwrap(urls.first(where: { $0.contains("/api/work-reports/analytics/overview") }))
        let overviewComponents = try XCTUnwrap(URLComponents(string: overviewUrl))
        let overviewNames = Set((overviewComponents.queryItems ?? []).map(\.name))
        XCTAssertEqual(overviewNames, ["template_id", "from", "to", "team_id", "assignee_id", "finality"])
        XCTAssertFalse(overviewNames.contains("template_code"))
        XCTAssertFalse(overviewNames.contains("period_type"))
        XCTAssertFalse(overviewNames.contains("period_key"))

        // 3. Empty templates skips /analytics/overview + visibleWorkReportsSubTabs gating
        let baseUser = MiniBiUser(id: "u1", username: "emp", fullName: "Nhân Viên", permissions: [])
        let scopeReviewer = MiniBiUser(
            id: "u2",
            username: "lead",
            fullName: "Trưởng Nhóm",
            permissions: [],
            effectiveReportReviewScopes: ["team_north"]
        )
        let analyticsViewer = MiniBiUser(
            id: "u3",
            username: "ana",
            fullName: "Phân Tích",
            permissions: ["report_analytics_view"]
        )
        let fullUser = MiniBiUser(
            id: "u4",
            username: "full",
            fullName: "Quản Lý",
            permissions: ["report_review", "report_analytics_view"]
        )
        XCTAssertEqual(WorkReportsSubTab.visibleTabs(for: baseUser), [.actionable, .history])
        XCTAssertEqual(WorkReportsSubTab.visibleTabs(for: scopeReviewer), [.actionable, .history, .reviewQueue])
        XCTAssertEqual(WorkReportsSubTab.visibleTabs(for: analyticsViewer), [.actionable, .history, .analytics])
        XCTAssertEqual(WorkReportsSubTab.visibleTabs(for: fullUser), [.actionable, .history, .reviewQueue, .analytics])

        returnEmptyTemplates = true
        MockURLProtocol.resetRecordedUrls()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.wr169.\(UUID().uuidString)"))
        let vm = MiniBiViewModel(repository: repo, workReportsService: service)
        vm.currentUser = analyticsViewer
        vm.isAuthenticated = true
        vm.selectedWorkReportsSubTab = .reviewQueue
        await vm.loadWorkReportsData(force: true)

        XCTAssertEqual(vm.visibleWorkReportsSubTabs, [.actionable, .history, .analytics])
        XCTAssertEqual(vm.selectedWorkReportsSubTab, .actionable, "Unauthorized reviewQueue sub-tab must clamp to actionable")
        XCTAssertTrue(vm.workReportTemplates.isEmpty)
        XCTAssertEqual(vm.selectedWorkReportAnalyticsTemplateId, "")
        let emptyRunUrls = MockURLProtocol.recordedUrls()
        XCTAssertTrue(emptyRunUrls.contains(where: { $0.contains("/api/work-reports/analytics/options") }))
        XCTAssertFalse(emptyRunUrls.contains(where: { $0.contains("/api/work-reports/analytics/overview") }), "Empty templates must skip /analytics/overview")
        XCTAssertFalse(emptyRunUrls.contains(where: { $0.contains("/api/work-reports/reviews") }), "User without review capability or scopes must skip /reviews")
    }

    @MainActor
    func testRbacDashboardWorkforceDeepTeamCatalogAndDirectEditCatalogGate() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [:]

        let entryId = "cccc1690-1111-4222-8333-444444444444"
        var catalogStatusCode = 200

        MockURLProtocol.requestHandler = { req in
            let url = try XCTUnwrap(req.url)
            let path = url.path
            if path == "/api/direct-entry/catalog" {
                let resp = HTTPURLResponse(url: url, statusCode: catalogStatusCode, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                let body = catalogStatusCode == 200
                    ? #"{"ok":true,"projects":[{"project_id":"p1","display_name":"Dự án P1"}],"recruiters":[],"banks":[],"labor_types":[]}"#
                    : #"{"ok":false,"error":{"code":"FORBIDDEN","message":"Forbidden"}}"#
                return (resp, Data(body.utf8))
            } else if path == "/api/direct-entry/entries/\(entryId)" {
                let body = """
                {
                  "ok": true,
                  "entry": {
                    "entry_id": "\(entryId)",
                    "version": 1,
                    "employee_code": "hrp-2026-169001",
                    "display_name": "Lê Văn Sửa",
                    "project_id": "p1",
                    "project_display": "Dự án P1",
                    "recruiter_id": "rec-1",
                    "recruiter_display": "Tuyển 1",
                    "labor_type": "thoi_vu",
                    "labor_type_display": "Thời vụ",
                    "first_work_date": "2026-11-20",
                    "employment_status": {"status": "ON", "effective_date": "2026-11-20", "version": 1},
                    "allowed_actions": {"view": true, "direct_edit": true}
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path == "/api/reporting/workforce-deep" {
                let body = """
                {
                  "ok": true,
                  "workforce": {
                    "snapshot": {"eligible_episode_total": 10, "on_count": 8, "off_count": 2, "unconfirmed_count": 0},
                    "dimensions": {
                      "by_team": {
                        "buckets": [
                          {"key": "team:team_1", "display": "Team 1", "eligible_episode_count": 10, "on_count": 8, "off_count": 2, "unconfirmed_count": 0}
                        ]
                      }
                    }
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path == "/api/admin/catalog/teams" {
                let body = #"{"ok":true,"items":[{"team_id":"t1","team_code":"TEAM_1","display_name":"Team 1"}]}"#
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(#"{"ok":true,"items":[]}"#.utf8))
        }

        // 1. EMPLOYEE_BASE hides .dashboard
        let employeeBase = MiniBiUser(
            id: "emp-base-1",
            username: "emp.base",
            fullName: "Nhân Viên Cơ Bản",
            permissions: [],
            allowedWorkerTabs: []
        )
        XCTAssertFalse(employeeBase.canAccessDashboard)
        XCTAssertFalse(MiniBiNavDestination.resolveMainNavigationDestinations(for: employeeBase).contains(.dashboard))

        // 2. HR_OPERATOR (scopes: [all], permissions: ["entry_read", "entry_direct_edit"]) must NOT call /api/reporting/workforce-deep
        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.rbac169.\(UUID().uuidString)"))
        let directEntry = DirectEntryService(httpClient: client)
        let reporting = WorkReportsAndReportingService(httpClient: client)
        let vm = MiniBiViewModel(repository: repo, directEntryService: directEntry, workReportsService: reporting)

        let hrOperator = MiniBiUser(
            id: "hr-op-1",
            username: "hr.op",
            fullName: "HR Operator",
            permissions: ["entry_read", "entry_direct_edit"],
            allowedWorkerTabs: ["all"],
            scopes: [ActorScopeGrant(kind: "all", reference: nil)]
        )
        vm.currentUser = hrOperator
        vm.isAuthenticated = true
        vm.applyDatePreset(.all, reload: false)
        await vm.loadDashboardData(force: true)

        XCTAssertFalse(
            MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/reporting/workforce-deep") }),
            "HR_OPERATOR without entry_admin or report_analytics_view must NOT call workforce-deep"
        )

        // 3. Old capability strings ("admin", "team_manage", "catalog_manage", "user_manage") do NOT unlock /api/admin/catalog/teams;
        //    new capabilities ("team_master_manage") DO unlock it.
        MockURLProtocol.resetRecordedUrls()
        vm.currentUser = MiniBiUser(
            id: "legacy-cap-1",
            username: "legacy.viewer",
            fullName: "Legacy Viewer",
            permissions: ["report_analytics_view", "admin", "team_manage", "catalog_manage", "user_manage"],
            allowedWorkerTabs: ["all"],
            scopes: [ActorScopeGrant(kind: "all", reference: nil)]
        )
        await vm.loadDashboardData(force: true)
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/reporting/workforce-deep") }))
        XCTAssertFalse(
            MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/admin/catalog/teams") }),
            "Old capability strings must NOT trigger /api/admin/catalog/teams"
        )

        MockURLProtocol.resetRecordedUrls()
        vm.currentUser = MiniBiUser(
            id: "new-cap-1",
            username: "team.master",
            fullName: "Team Master",
            permissions: ["report_analytics_view", "team_master_manage"],
            allowedWorkerTabs: ["all"],
            scopes: [ActorScopeGrant(kind: "all", reference: nil)]
        )
        await vm.loadDashboardData(force: true)
        vm.selectDashboardSubTab(.teamReport)
        await vm.ensureSelectedTeamReportLoaded()
        XCTAssertTrue(
            MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/admin/catalog/teams") }),
            "New team_master_manage capability must trigger /api/admin/catalog/teams"
        )

        // 4. Direct Edit: HR_OPERATOR (without entry_create / entry_own) loads /api/direct-entry/catalog?effective_date=...
        //    and fails silently when catalog returns 403.
        MockURLProtocol.resetRecordedUrls()
        vm.currentUser = hrOperator
        vm.directEntryOptions = DirectEntryAssigneeOptions()
        catalogStatusCode = 403
        let worker = WorkerItem(maNld: entryId, hoTen: "Lê Văn Sửa", canDirectEdit: true)
        await vm.openDirectEdit(worker)

        let catalogUrlsOn403 = MockURLProtocol.recordedUrls().filter { $0.contains("/api/direct-entry/catalog") }
        XCTAssertEqual(catalogUrlsOn403.count, 1)
        XCTAssertTrue(catalogUrlsOn403[0].contains("effective_date="))
        XCTAssertNil(vm.directEditErrorMessage, "403 from catalog during openDirectEdit must fail silently")
        XCTAssertNil(vm.bannerMessage, "403 from catalog during openDirectEdit must not set bannerMessage")
        XCTAssertEqual(vm.directEditBaselineDetail?.entryId, entryId)

        MockURLProtocol.resetRecordedUrls()
        catalogStatusCode = 200
        vm.directEntryOptions = DirectEntryAssigneeOptions()
        await vm.openDirectEdit(worker)
        let catalogUrlsOn200 = MockURLProtocol.recordedUrls().filter { $0.contains("/api/direct-entry/catalog") }
        XCTAssertEqual(catalogUrlsOn200.count, 1)
        XCTAssertTrue(catalogUrlsOn200[0].contains("effective_date="))
        XCTAssertEqual(vm.directEntryOptions.catalogProjects.first?.projectId, "p1")
    }

    @MainActor
    func testResolveRealFullNameIfHandleSendsPageSize1AndEffectiveDate() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = try XCTUnwrap(req.url)
            let path = url.path
            let body: String
            if path == "/api/attendance/history" {
                body = #"{"ok":true,"data":{"items":[]}}"#
            } else if path == "/api/work-reports/obligations" {
                body = #"{"ok":true,"items":[]}"#
            } else if path == "/api/leave/me" {
                body = """
                {
                  "ok": true,
                  "data": {
                    "account": {
                      "app_user_id": "aaaa1690-1111-4222-8333-444444444441",
                      "display_name": "linhnt.td",
                      "recruiter_id": "rec-linh-1"
                    }
                  }
                }
                """
            } else if path == "/api/direct-entry/catalog" {
                body = """
                {
                  "ok": true,
                  "projects": [],
                  "recruiters": [
                    {"recruiter_id": "rec-linh-1", "display_name": "Nguyễn Thùy Linh"}
                  ],
                  "banks": [],
                  "labor_types": []
                }
                """
            } else {
                body = #"{"ok":true}"#
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.handle169.\(UUID().uuidString)"))
        let handleUser = MiniBiUser(
            id: "aaaa1690-1111-4222-8333-444444444441",
            username: "linhnt.td",
            fullName: "linhnt.td",
            permissions: ["entry_read"],
            selfRecruiterSuggestion: "rec-linh-1"
        )
        let resolved = await repo.resolveRealFullNameIfHandle(for: handleUser)
        XCTAssertEqual(resolved.fullName, "Nguyễn Thùy Linh")

        let historyUrl = try XCTUnwrap(MockURLProtocol.recordedUrls().first(where: { $0.contains("/api/attendance/history") }))
        XCTAssertTrue(historyUrl.contains("page_size=1"), "Must send page_size=1 on /api/attendance/history: \(historyUrl)")
        XCTAssertFalse(historyUrl.contains("limit=1"), "Must never send limit=1 on /api/attendance/history: \(historyUrl)")

        let catalogUrl = try XCTUnwrap(MockURLProtocol.recordedUrls().first(where: { $0.contains("/api/direct-entry/catalog") }))
        XCTAssertTrue(catalogUrl.contains("effective_date="), "Must send effective_date= on /api/direct-entry/catalog: \(catalogUrl)")
    }

    func testLeaveParseMyLeaveSummaryAndDisplayLabelOrgDepartmentFallback() throws {
        let userId = "aaaa1690-1111-4222-8333-555555555501"
        let meJson: [String: Any] = [
            "ok": true,
            "data": [
                "as_of_date": "2026-11-27",
                "leave_year": 2026,
                "org_department": [
                    "department_id": "dept_ops",
                    "department_name": "Khối Vận Hành"
                ],
                "account": [
                    "app_user_id": userId,
                    "display_name": "Trần Văn An",
                    "account_enabled": true
                ],
                "authority": [
                    "app_user_id": userId,
                    "can_submit_request": true
                ],
                "routing": [
                    "route_kind": "DEPARTMENT_HEAD",
                    "unit_kind": "UNCLASSIFIED",
                    "profile_configured": true
                ],
                "balance": [
                    "leave_year": 2026,
                    "as_of_date": "2026-11-27",
                    "has_profile": true,
                    "profile_configured": true,
                    "employment_status": "OFFICIAL",
                    "unit_kind": "UNCLASSIFIED",
                    "available_units": 10
                ],
                "requests": [],
                "ledger_entries": []
            ]
        ]

        let result = LeaveContract.parseMyLeaveSummary(meJson)
        guard case .success(let summary, _) = result else {
            XCTFail("Expected parseMyLeaveSummary to succeed")
            return
        }

        XCTAssertEqual(summary.orgDepartmentName, "Khối Vận Hành")
        XCTAssertEqual(summary.balance.unitKind, "UNCLASSIFIED")
        XCTAssertEqual(summary.balance.orgDepartmentName, "Khối Vận Hành")
        XCTAssertEqual(summary.routing.unitKind, "UNCLASSIFIED")
        XCTAssertEqual(summary.routing.orgDepartmentName, "Khối Vận Hành")

        XCTAssertEqual(
            LeaveContract.leaveUnitDisplayLabel(
                unitKind: summary.balance.unitKind,
                orgDepartmentName: summary.balance.orgDepartmentName ?? summary.orgDepartmentName
            ),
            "Khối Vận Hành"
        )
        XCTAssertEqual(
            LeaveContract.leaveUnitDisplayLabel(
                unitKind: "RECRUITMENT",
                orgDepartmentName: "Khối Vận Hành"
            ),
            LeaveContract.leaveUnitKindLabel("RECRUITMENT")
        )
        XCTAssertEqual(
            LeaveContract.leaveRouteKindLabel(
                summary.routing.routeKind,
                teamName: summary.routing.teamName,
                unitKind: summary.routing.unitKind,
                orgDepartmentName: summary.routing.orgDepartmentName ?? summary.orgDepartmentName
            ),
            "Trưởng bộ phận (Khối Vận Hành)"
        )
    }

    // MARK: - v1.1.2 CCCD 2021 QR Cyan Suppression + MRZ ICAO 9303 + Vietnamese OCR Tests

    func testCccd2021MrzAndVietnameseOcrAndChecksumValidation() throws {
        // 1. Real-world 2021 CCCD TD1 MRZ + combined Front/Back Vietnamese OCR lines
        let combinedLines = [
            "CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM",
            "Số / No.: 026198004355",
            "Họ và tên / Full name:",
            "ĐỖ THỊ LAN ANH",
            "Ngày sinh / Date of birth: 18/12/1998",
            "Giới tính / Sex: Nữ   Quốc tịch / Nationality: Việt Nam",
            "Quê quán / Place of origin: Trung Kiên, Yên Lạc, Vĩnh Phúc",
            "Nơi thường trú / Place of residence:",
            "Xóm Chùa, Trung Kiên",
            "Yên Lạc, Vĩnh Phúc",
            "Có giá trị đến / Date of expiry: 18/12/2038",
            "Ngày, tháng, năm / Date, month, year",
            "04/07/2023",
            "IDVNM1980043557026198004355<<9",
            "9812183F3812181VNM<<<<<<<<<<<8",
            "DO<<THI<LAN<ANH<<<<<<<<<<<<<<<"
        ]
        let parsedCombined = try XCTUnwrap(CccdQrDecoder.parseFromRecognizedTextLines(combinedLines))
        XCTAssertEqual(parsedCombined.soCccd, "026198004355")
        XCTAssertEqual(parsedCombined.hoTen, "ĐỖ THỊ LAN ANH")
        XCTAssertEqual(parsedCombined.ngaySinh, "18/12/1998")
        XCTAssertEqual(parsedCombined.gioiTinh, "Nữ")
        XCTAssertEqual(parsedCombined.queQuan, "Xóm Chùa, Trung Kiên, Yên Lạc, Vĩnh Phúc")
        XCTAssertEqual(parsedCombined.ngayCap, "04/07/2023")

        // 2. MRZ-only back-side lines fall back to unaccented MRZ name + issue date
        let backOnlyLines = [
            "04/07/2023",
            "Ngày, tháng, năm / Date, month, year",
            "IDVNM1980043557026198004355<<9",
            "9812183F3812181VNM<<<<<<<<<<<8",
            "DO<<THI<LAN<ANH<<<<<<<<<<<<<<<"
        ]
        let parsedBack = try XCTUnwrap(CccdQrDecoder.parseFromRecognizedTextLines(backOnlyLines))
        XCTAssertEqual(parsedBack.soCccd, "026198004355")
        XCTAssertEqual(parsedBack.hoTen, "DO THI LAN ANH")
        XCTAssertEqual(parsedBack.ngaySinh, "18/12/1998")
        XCTAssertEqual(parsedBack.gioiTinh, "Nữ")
        XCTAssertEqual(parsedBack.ngayCap, "04/07/2023")

        // 3. Modulo-10 OCR digit-typo sanitization (O->0, I/L->1, B->8, S->5) passes when checksum matches
        let typoMrzLines = [
            "IDVNM198OO43557O26I980O4355<<9",
            "98L2I83F3812181VNM<<<<<<<<<<<8",
            "DO<<THI<LAN<ANH<<<<<<<<<<<<<<<"
        ]
        let parsedTypo = try XCTUnwrap(CccdQrDecoder.parseMrzFromLines(typoMrzLines))
        XCTAssertEqual(parsedTypo.soCccd, "026198004355")
        XCTAssertEqual(parsedTypo.ngaySinh, "18/12/1998")
        XCTAssertEqual(parsedTypo.gioiTinh, "Nữ")

        // 4. Corrupted check digit in Line 1 must be rejected cleanly (fail-closed)
        let badLine1Checksum = [
            "IDVNM1980043550026198004355<<9", // check digit 7 corrupted to 0
            "9812183F3812181VNM<<<<<<<<<<<8",
            "DO<<THI<LAN<ANH<<<<<<<<<<<<<<<"
        ]
        XCTAssertNil(CccdQrDecoder.parseMrzFromLines(badLine1Checksum))

        // Corrupted check digit in Line 2 DOB must reject DOB instead of filling wrong birth date
        let badLine2DobChecksum = [
            "IDVNM1980043557026198004355<<9",
            "9812180F3812181VNM<<<<<<<<<<<8", // check digit 3 corrupted to 0
            "DO<<THI<LAN<ANH<<<<<<<<<<<<<<<"
        ]
        let parsedWithBadDob = try XCTUnwrap(CccdQrDecoder.parseMrzFromLines(badLine2DobChecksum))
        XCTAssertEqual(parsedWithBadDob.soCccd, "026198004355")
        XCTAssertEqual(parsedWithBadDob.ngaySinh, "")
        XCTAssertEqual(parsedWithBadDob.gioiTinh, "Nữ") // From 4th digit '1' of CCCD

        // 5. Smart fill (onlyEmptyFields: true): upgrades unaccented MRZ name -> Vietnamese diacritic name without clobbering manual fields
        var draft = NewWorkerEntryDraft()
        draft = CccdQrDecoder.applyToDraft(draft, qrData: parsedBack, onlyEmptyFields: true)
        XCTAssertEqual(draft.hoTen, "DO THI LAN ANH")
        draft.sdt = "0912345678"
        let frontOcrOnly = try XCTUnwrap(CccdQrDecoder.parseFromRecognizedTextLines([
            "Số / No.: 026198004355",
            "Họ và tên / Full name: ĐỖ THỊ LAN ANH",
            "Nơi thường trú / Place of residence:",
            "Xóm Chùa, Trung Kiên",
            "Yên Lạc, Vĩnh Phúc"
        ]))
        draft = CccdQrDecoder.applyToDraft(draft, qrData: frontOcrOnly, onlyEmptyFields: true)
        XCTAssertEqual(draft.hoTen, "ĐỖ THỊ LAN ANH")
        XCTAssertEqual(draft.queQuan, "Xóm Chùa, Trung Kiên, Yên Lạc, Vĩnh Phúc")
        XCTAssertEqual(draft.ngayCap, "04/07/2023")
        XCTAssertEqual(draft.sdt, "0912345678")
    }

    func testCccd2021QrDetectionWithTealBackgroundAndVerticalRotation() throws {
        let payload = "026198004355||Đỗ Thị Lan Anh|18121998|Nữ|Xóm Chùa, Trung Kiên, Yên Lạc, Vĩnh Phúc|04072023"
        let filter = try XCTUnwrap(CIFilter(name: "CIQRCodeGenerator"))
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        let qrCi = try XCTUnwrap(filter.outputImage)
            .transformed(by: CGAffineTransform(scaleX: 4, y: 4))
        let ciCtx = CIContext()
        let qrCg = try XCTUnwrap(ciCtx.createCGImage(qrCi, from: qrCi.extent))

        // Render a vertical card photo with teal/cyan 2021 CCCD background and a small QR placed in bottom-right corner
        let canvasSize = CGSize(width: 900, height: 1400)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        let cardImg = renderer.image { ctx in
            UIColor(red: 0.72, green: 0.90, blue: 0.89, alpha: 1.0).setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            // Place crisp small QR in bottom-right corner (vertical card layout)
            ctx.cgContext.interpolationQuality = .none
            let qrRect = CGRect(x: 680, y: 1160, width: 170, height: 170)
            UIImage(cgImage: qrCg).draw(in: qrRect)

            // Draw simulated teal security wave lines over the card
            UIColor(red: 0.35, green: 0.72, blue: 0.71, alpha: 0.35).setStroke()
            let wavePath = UIBezierPath()
            wavePath.lineWidth = 2
            for y in stride(from: 40, through: 1360, by: 28) {
                wavePath.move(to: CGPoint(x: 0, y: y))
                wavePath.addLine(to: CGPoint(x: 900, y: y + 18))
            }
            wavePath.stroke()
        }
        let jpegData = try XCTUnwrap(cardImg.jpegData(compressionQuality: 0.75))

        let detected = CccdQrScannerSheet.detectQrFromImageData(jpegData)
        XCTAssertEqual(detected, payload)
        let parsed = try XCTUnwrap(CccdQrDecoder.parse(detected))
        XCTAssertEqual(parsed.soCccd, "026198004355")
        XCTAssertEqual(parsed.hoTen, "Đỗ Thị Lan Anh")
    }

    // MARK: - Build 172 Live /api/bulletins* + App Icon Badge Sync + SHA-256 LRU Cache Tests

    @MainActor
    func testLiveBulletinsApiBadgeSync404GracefulAndAttachmentCache() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [:]

        let sampleData = Data("HRPartner Live PDF Payload v1.1.2".utf8)
        let sampleSha = HrpBulletinAttachmentCache.sha256Hex(of: sampleData)
        var shouldReturn404 = false

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"

            if path == "/api/bulletins" && method == "GET" {
                if shouldReturn404 {
                    let body = #"{"ok":false,"code":"NOT_FOUND","message":"Not enabled"}"#
                    let resp = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                    return (resp, Data(body.utf8))
                }
                let query = url.query ?? ""
                if query.contains("cursor=cur_p2") {
                    let body = """
                    {
                      "ok": true,
                      "data": {
                        "items": [
                          {
                            "id": "bul_2",
                            "category": "INTERNAL_POLICY",
                            "category_display": "Nội quy",
                            "title": "Quy định chấm công mới",
                            "summary": "Cập nhật quy định chấm công.",
                            "content_sections": ["Chi tiết quy định"],
                            "published_at": "2026-11-28T07:00:00Z",
                            "published_date_display": "28-11-2026",
                            "is_read": false,
                            "attachments": []
                          }
                        ],
                        "unread_count": 2,
                        "next_cursor": null,
                        "has_more": false
                      }
                    }
                    """
                    let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                    return (resp, Data(body.utf8))
                }
                let body = """
                {
                  "ok": true,
                  "data": {
                    "items": [
                      {
                        "id": "bul_1",
                        "category": "HR_NEWS",
                        "category_display": "Tin nhân sự",
                        "title": "Thông báo vận hành sáng 28/11",
                        "summary": "Nhắc lịch cập nhật hồ sơ.",
                        "content_sections": [],
                        "published_at": "2026-11-28T08:00:00Z",
                        "published_date_display": "28-11-2026",
                        "is_read": false,
                        "attachment_summary": { "image_count": 0, "pdf_count": 1 }
                      }
                    ],
                    "unread_count": 2,
                    "next_cursor": "cur_p2",
                    "has_more": true
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path == "/api/bulletins/bul_1" && method == "GET" {
                let body = """
                {
                  "ok": true,
                  "data": {
                    "id": "bul_1",
                    "category": "HR_NEWS",
                    "category_display": "Tin nhân sự",
                    "title": "Thông báo vận hành sáng 28/11",
                    "summary": "Nhắc lịch cập nhật hồ sơ.",
                    "content_sections": ["Đoạn chi tiết 1", "Đoạn chi tiết 2"],
                    "published_at": "2026-11-28T08:00:00Z",
                    "published_date_display": "28-11-2026",
                    "is_read": true,
                    "attachments": [
                      {
                        "id": "att_pdf_1",
                        "kind": "PDF",
                        "file_name": "huong-dan.pdf",
                        "title": "Hướng dẫn chi tiết",
                        "mime_type": "application/pdf",
                        "file_size_bytes": \(sampleData.count),
                        "url": "/api/bulletins/bul_1/attachments/att_pdf_1/content",
                        "page_count": 2,
                        "sha256": "\(sampleSha)"
                      }
                    ]
                  }
                }
                """
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path == "/api/bulletins/bul_1/read" && method == "POST" {
                let body = #"{"ok":true,"data":{"unread_count":1}}"#
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path == "/api/bulletins/read-all" && method == "POST" {
                let body = #"{"ok":true,"data":{"unread_count":0}}"#
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(body.utf8))
            } else if path == "/api/bulletins/bul_1/attachments/att_pdf_1/content" && method == "GET" {
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/pdf"])!
                return (resp, sampleData)
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(#"{"ok":true}"#.utf8))
        }

        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.bul172.\(UUID().uuidString)"))
        let reminderManager = TaskReminderManager(
            userDefaults: UserDefaults(suiteName: "com.aistudio.minibi.bul172.rem.\(UUID().uuidString)")!,
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false
        )
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: reminderManager
        )
        vm.resetBulletinReadStateForTesting()
        defer { vm.resetBulletinReadStateForTesting() }

        vm.currentUser = MiniBiUser(
            id: "aaaa1720-1111-4222-8333-444444444444",
            username: "user.172",
            fullName: "Nhân Sự 172",
            permissions: ["entry_read"],
            allowedWorkerTabs: []
        )
        vm.isAuthenticated = true

        // 1. Load list page 1 + pagination page 2 -> badge synced to 2
        await vm.loadBulletins(category: .all, reset: true, notifyNewItems: false)
        XCTAssertEqual(vm.bulletinItems.count, 1)
        XCTAssertTrue(vm.bulletinHasMore)
        XCTAssertEqual(vm.unreadBulletinCount, 2)
        XCTAssertEqual(reminderManager.lastSyncedAppBadgeCount, 2)

        await vm.loadMoreBulletins()
        XCTAssertEqual(vm.bulletinItems.count, 2)
        XCTAssertFalse(vm.bulletinHasMore)

        // 2. Detail GET must have 0 query params (`assertNoQueryParams`)
        vm.selectedBulletinDetailId = "bul_1"
        await vm.loadBulletinDetail(bulletinId: "bul_1")
        XCTAssertEqual(vm.selectedBulletinDetail?.contentSections.count, 2)
        let detailReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/api/bulletins/bul_1") && !$0.url.contains("/read") && !$0.url.contains("/attachments/") }))
        XCTAssertFalse(detailReq.url.contains("?"))

        // 3. Mark single read & read-all must have 0 query params + empty JSON body and update badge 2 -> 1 -> 0
        await vm.markBulletinReadAsync("bul_1")
        XCTAssertEqual(vm.unreadBulletinCount, 1)
        XCTAssertEqual(reminderManager.lastSyncedAppBadgeCount, 1)
        let markReadReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/api/bulletins/bul_1/read") }))
        XCTAssertFalse(markReadReq.url.contains("?"))
        XCTAssertEqual(markReadReq.bodyString, "{}")

        await vm.markAllBulletinsReadAsync()
        XCTAssertEqual(vm.unreadBulletinCount, 0)
        XCTAssertEqual(reminderManager.lastSyncedAppBadgeCount, 0)
        let markAllReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/api/bulletins/read-all") }))
        XCTAssertFalse(markAllReq.url.contains("?"))
        XCTAssertEqual(markAllReq.bodyString, "{}")

        // 4. 404 graceful empty fallback (no error banner)
        vm.dismissBanner()
        shouldReturn404 = true
        await vm.loadBulletins(category: .all, reset: true, notifyNewItems: false)
        XCTAssertTrue(vm.bulletinItems.isEmpty)
        XCTAssertEqual(vm.unreadBulletinCount, 0)
        XCTAssertEqual(reminderManager.lastSyncedAppBadgeCount, 0)
        XCTAssertNil(vm.bannerMessage)

        // 5. Attachment cache: SHA-256 verification + corruption rejection + 14-day TTL & LRU eviction
        let tempCacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("bul_cache_test_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempCacheDir) }

        let cache = HrpBulletinAttachmentCache(
            cacheDirectory: tempCacheDir,
            maxAgeSeconds: 14 * 24 * 60 * 60,
            maxBytes: 60
        )
        let validAtt = HrpBulletinAttachment(
            id: "att_pdf_1",
            kind: .pdf,
            fileName: "huong-dan.pdf",
            title: "Hướng dẫn chi tiết",
            mimeType: "application/pdf",
            url: "/api/bulletins/bul_1/attachments/att_pdf_1/content",
            sha256: sampleSha
        )
        let fetchRes = await cache.fetchOrLoadAttachment(bulletinId: "bul_1", attachment: validAtt, httpClient: client)
        let cachedUrl = try fetchRes.get()
        XCTAssertTrue(FileManager.default.fileExists(atPath: cachedUrl.path))

        // Corrupt sha256 expectation -> rejected
        let badShaAtt = HrpBulletinAttachment(
            id: "att_pdf_bad",
            kind: .pdf,
            fileName: "bad.pdf",
            title: "Bad",
            mimeType: "application/pdf",
            url: "/api/bulletins/bul_1/attachments/att_pdf_1/content",
            sha256: String(repeating: "0", count: 64)
        )
        let badRes = await cache.fetchOrLoadAttachment(bulletinId: "bul_1", attachment: badShaAtt, httpClient: client)
        if case .success = badRes {
            XCTFail("Expected SHA-256 mismatch to fail")
        }

        // Old file (> 14 days) pruned & LRU byte cap enforced
        let oldFile = tempCacheDir.appendingPathComponent("expired.pdf")
        try Data(repeating: 1, count: 25).write(to: oldFile)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-(15 * 24 * 60 * 60))], ofItemAtPath: oldFile.path)

        let olderWithinTtl = tempCacheDir.appendingPathComponent("older_lru.pdf")
        try Data(repeating: 2, count: 40).write(to: olderWithinTtl)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-3600)], ofItemAtPath: olderWithinTtl.path)

        cache.pruneCache()
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldFile.path), "Expired >14 day file must be removed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: olderWithinTtl.path), "Oldest LRU file exceeding maxBytes must be evicted")
        XCTAssertTrue(FileManager.default.fileExists(atPath: cachedUrl.path), "Most recently used file must remain")

        // 6. Logout resets badge to 0
        await vm.performLogout()
        XCTAssertEqual(reminderManager.lastSyncedAppBadgeCount, 0)
    }

    // MARK: - PR #58 Collaborator (CTV) Support Tests

    func testCollaboratorCatalogParsingSupportedEmptyAndLegacy() throws {
        // 1. Catalog with collaborators (active, inactive, invalid ID, and __system_vendor__)
        let supportedOptions = DirectEntryService.parseAssigneeOptions([
            "catalog": [
                "projects": [
                    ["project_id": "proj-1", "display_name": "Dự án A", "is_active": true]
                ],
                "recruiters": [
                    ["recruiter_id": "11111111-1111-4111-8111-111111111111", "display_name": "NVTD HRP 1", "provider_type": "hrp"],
                    ["recruiter_id": "22222222-2222-4222-8222-222222222222", "display_name": "Vendor A", "provider_type": "vendor"]
                ],
                "collaborators": [
                    ["collaborator_id": "ctv_hoa", "display_name": "Chị Hoa CTV", "active": true],
                    ["collaborator_id": "ctv_old", "display_name": "Anh Cũ CTV", "active": false],
                    ["collaborator_id": "__system_vendor__", "display_name": "System Vendor", "active": true],
                    ["collaborator_id": "invalid id with spaces", "display_name": "Bad CTV", "active": true]
                ]
            ]
        ])
        XCTAssertTrue(supportedOptions.supportsCollaborators)
        XCTAssertEqual(supportedOptions.catalogCollaborators.count, 2)
        XCTAssertEqual(supportedOptions.activeCollaborators.map(\.collaboratorId), ["ctv_hoa"])
        XCTAssertEqual(supportedOptions.catalogCollaborators.first(where: { $0.collaboratorId == "ctv_old" })?.active, false)

        // 2. Catalog with empty collaborators array (`supportsCollaborators == true`, `collaborators == []`)
        let emptyOptions = DirectEntryService.parseAssigneeOptions([
            "catalog": [
                "projects": [],
                "recruiters": [],
                "collaborators": []
            ]
        ])
        XCTAssertTrue(emptyOptions.supportsCollaborators)
        XCTAssertTrue(emptyOptions.catalogCollaborators.isEmpty)
        XCTAssertTrue(emptyOptions.activeCollaborators.isEmpty)

        // 3. Legacy catalog omitting `collaborators` (`supportsCollaborators == false`, zero errors)
        let legacyOptions = DirectEntryService.parseAssigneeOptions([
            "catalog": [
                "projects": [
                    ["project_id": "proj-1", "display_name": "Dự án A"]
                ],
                "recruiters": [
                    ["recruiter_id": "11111111-1111-4111-8111-111111111111", "display_name": "NVTD HRP 1", "provider_type": "hrp"],
                    ["recruiter_id": "22222222-2222-4222-8222-222222222222", "display_name": "Vendor A", "provider_type": "vendor"]
                ]
            ]
        ])
        XCTAssertFalse(legacyOptions.supportsCollaborators)
        XCTAssertTrue(legacyOptions.catalogCollaborators.isEmpty)
        XCTAssertEqual(legacyOptions.catalogRecruiters.count, 2)
    }

    @MainActor
    func testCollaboratorFullProfilePayloadSourceSwitchingAndDraftPersistence() async throws {
        let client = makeMockHttpClient()
        let service = DirectEntryService(httpClient: client)
        let hrpRecruiter1 = "11111111-1111-4111-8111-111111111111"
        let hrpRecruiter2 = "33333333-3333-4333-8333-333333333333"
        let vendorRecruiter = "22222222-2222-4222-8222-222222222222"

        service.setLoadedCatalog(DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án A")],
            catalogRecruiters: [
                DirectEntryCatalogRecruiter(recruiterId: hrpRecruiter1, displayName: "NVTD Một", providerType: "hrp"),
                DirectEntryCatalogRecruiter(recruiterId: hrpRecruiter2, displayName: "NVTD Hai", providerType: "hrp"),
                DirectEntryCatalogRecruiter(recruiterId: vendorRecruiter, displayName: "Vendor A", providerType: "vendor")
            ],
            catalogCollaborators: [
                DirectEntryCatalogCollaborator(collaboratorId: "ctv_hoa", displayName: "Chị Hoa CTV", active: true),
                DirectEntryCatalogCollaborator(collaboratorId: "ctv_nam", displayName: "Anh Nam CTV", active: true)
            ],
            supportsCollaborators: true
        ))

        // 1. `.hrpDirect` omits `collaborator_id` completely (never sends NSNull on create)
        let hrpDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn A",
            soCccd: "034099001122",
            duAn: "Dự án A",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: hrpRecruiter1,
            nguoiTuyen: "NVTD Một"
        )
        let hrpPayload = service.buildFullProfileEntryPayload(hrpDraft)
        XCTAssertEqual(hrpPayload["provider_type"] as? String, "hrp")
        XCTAssertEqual(hrpPayload["recruiter_id"] as? String, hrpRecruiter1)
        XCTAssertFalse(hrpPayload.keys.contains("collaborator_id"), "HRP direct create payload must omit collaborator_id")

        // 2. `.vendor` omits `collaborator_id` completely
        let vendorDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn B",
            soCccd: "034099002233",
            duAn: "Dự án A",
            providerType: "vendor",
            sourceMode: .vendor,
            recruiterId: vendorRecruiter,
            nguoiTuyen: "Vendor A"
        )
        let vendorPayload = service.buildFullProfileEntryPayload(vendorDraft)
        XCTAssertEqual(vendorPayload["provider_type"] as? String, "vendor")
        XCTAssertEqual(vendorPayload["recruiter_id"] as? String, vendorRecruiter)
        XCTAssertFalse(vendorPayload.keys.contains("collaborator_id"), "Vendor create payload must omit collaborator_id")

        // 3. `.ctv` sends `provider_type: "hrp"`, `recruiter_id`, and `collaborator_id` + M:N pairing
        let ctvDraftA = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn C",
            soCccd: "034099003344",
            duAn: "Dự án A",
            providerType: "hrp",
            sourceMode: .ctv,
            collaboratorId: "ctv_hoa",
            collaboratorDisplayName: "Chị Hoa CTV",
            recruiterId: hrpRecruiter1,
            nguoiTuyen: "NVTD Một"
        )
        let ctvDraftB = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn D",
            soCccd: "034099004455",
            duAn: "Dự án A",
            providerType: "hrp",
            sourceMode: .ctv,
            collaboratorId: "ctv_hoa",
            collaboratorDisplayName: "Chị Hoa CTV",
            recruiterId: hrpRecruiter2,
            nguoiTuyen: "NVTD Hai"
        )
        let ctvPayloadA = service.buildFullProfileEntryPayload(ctvDraftA)
        let ctvPayloadB = service.buildFullProfileEntryPayload(ctvDraftB)
        XCTAssertEqual(ctvPayloadA["provider_type"] as? String, "hrp")
        XCTAssertEqual(ctvPayloadA["recruiter_id"] as? String, hrpRecruiter1)
        XCTAssertEqual(ctvPayloadA["collaborator_id"] as? String, "ctv_hoa")
        XCTAssertEqual(ctvPayloadB["recruiter_id"] as? String, hrpRecruiter2)
        XCTAssertEqual(ctvPayloadB["collaborator_id"] as? String, "ctv_hoa")

        // 4. Switching sourceMode preserves/clears recruiter & CTV cleanly
        var switched = ctvDraftA
        switched.switchSourceMode(to: .hrpDirect)
        XCTAssertEqual(switched.effectiveSourceMode, .hrpDirect)
        XCTAssertEqual(switched.collaboratorId, "")
        XCTAssertEqual(switched.collaboratorDisplayName, "")
        XCTAssertEqual(switched.recruiterId, hrpRecruiter1, "Switching .ctv -> .hrpDirect must preserve HRP recruiter")

        switched.switchSourceMode(to: .ctv)
        XCTAssertEqual(switched.recruiterId, hrpRecruiter1, "Switching .hrpDirect -> .ctv must preserve HRP recruiter")
        switched.collaboratorId = "ctv_nam"
        switched.collaboratorDisplayName = "Anh Nam CTV"
        switched.switchSourceMode(to: .vendor)
        XCTAssertEqual(switched.collaboratorId, "")
        XCTAssertEqual(switched.recruiterId, "", "Switching .ctv -> .vendor must clear incompatible HRP recruiter")

        // 5. Draft persistence across tabs & ViewModel re-hydration
        let suiteName = "com.aistudio.minibi.drafttest.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.ctvrepo.\(UUID().uuidString)"))
        let vm1 = MiniBiViewModel(repository: repo, directEntryService: service, draftStoreDefaults: testDefaults)
        let user = MiniBiUser(id: "u-ctv-1", username: "nvtd.ctv", fullName: "NVTD", permissions: ["submission_create", "entry_create", "entry_read"], allowedWorkerTabs: ["all"])
        vm1.onAuthenticatedSessionEstablished(user: user)
        vm1.navigateTo(.newEntry)
        let rowId = try XCTUnwrap(vm1.newWorkerDraftRows.first?.rowId)
        vm1.updateNewWorkerDraftRow(rowId: rowId) { row in
            row.switchSourceMode(to: .ctv)
            row.projectId = "proj-1"
            row.duAn = "Dự án A"
            row.recruiterId = hrpRecruiter1
            row.nguoiTuyen = "NVTD Một"
            row.collaboratorId = "ctv_hoa"
            row.collaboratorDisplayName = "Chị Hoa CTV"
            row.soCccd = "034099003344"
        }
        vm1.navigateTo(.dashboard)
        vm1.navigateTo(.newEntry)
        XCTAssertEqual(vm1.newWorkerDraftRows.first?.effectiveSourceMode, .ctv)
        XCTAssertEqual(vm1.newWorkerDraftRows.first?.collaboratorId, "ctv_hoa")

        // Restore into fresh ViewModel instance
        let vm2 = MiniBiViewModel(repository: repo, directEntryService: service, draftStoreDefaults: testDefaults)
        vm2.onAuthenticatedSessionEstablished(user: user)
        XCTAssertEqual(vm2.newWorkerDraftRows.first?.effectiveSourceMode, .ctv)
        XCTAssertEqual(vm2.newWorkerDraftRows.first?.collaboratorId, "ctv_hoa")
        XCTAssertEqual(vm2.newWorkerDraftRows.first?.collaboratorDisplayName, "Chị Hoa CTV")

        await vm1.performLogout()
        await vm2.performLogout()
    }

    @MainActor
    func testCollaboratorSubmitBatchBlocksLegacy404And400FallbackAndPreservesDraft() async throws {
        DirectEntryService.resetCapabilityCache()
        defer { DirectEntryService.resetCapabilityCache() }
        MockURLProtocol.resetRecordedUrls()
        var statusToReturn = 404
        var bodyToReturn = #"{"ok":false,"error":"NOT_FOUND"}"#

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            // Simulate legacy production server where Phase 4 `/worker-profiles/*` is not yet deployed (404)
            if url.path.hasPrefix("/api/direct-entry/worker-profiles") {
                let resp = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(#"{"ok":false,"error":"NOT_FOUND"}"#.utf8))
            }
            if url.path == "/api/direct-entry/check-duplicates" {
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(#"{"ok":true,"duplicates":[]}"#.utf8))
            }
            if url.path == "/api/direct-entry/batches/full-profile" {
                let resp = HTTPURLResponse(url: url, statusCode: statusToReturn, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(bodyToReturn.utf8))
            }
            if url.path == "/api/direct-entry/batches" {
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (resp, Data(#"{"ok":true,"batch_id":99}"#.utf8))
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(#"{"ok":true,"items":[]}"#.utf8))
        }

        let suiteName = "com.aistudio.minibi.ctvsubmit.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let client = makeMockHttpClient()
        let service = DirectEntryService(httpClient: client)
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.ctvsubmitrepo.\(UUID().uuidString)"))

        // 1. Catalog lacks collaborators (`supportsCollaborators == false`) + 404 on full-profile -> block legacy fallback
        service.setLoadedCatalog(DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án A")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: "11111111-1111-4111-8111-111111111111", displayName: "NVTD", providerType: "hrp")],
            supportsCollaborators: false
        ))

        let vm = MiniBiViewModel(repository: repo, directEntryService: service, draftStoreDefaults: testDefaults)
        vm.currentUser = MiniBiUser(id: "u-sub", username: "nvtd", fullName: "NVTD", permissions: ["submission_create", "entry_create", "entry_read"])
        vm.isAuthenticated = true
        let att = LocalAttachmentItem(fileName: "portrait.jpg", mimeType: "image/jpeg", data: Data([0xFF, 0xD8, 0xFF]))
        let rowId = vm.newWorkerDraftRows[0].rowId
        vm.updateNewWorkerDraftRow(rowId: rowId) { row in
            row.projectId = "proj-1"
            row.duAn = "Dự án A"
            row.switchSourceMode(to: .ctv)
            row.recruiterId = "11111111-1111-4111-8111-111111111111"
            row.nguoiTuyen = "NVTD"
            row.collaboratorId = "ctv_hoa"
            row.collaboratorDisplayName = "Chị Hoa CTV"
            row.soCccd = "034099005566"
            row.hoTen = "Lê Thị E"
            row.portraitFile = att
        }

        await vm.lookupDirectEntryDraftCccd(rowId: rowId)
        await vm.submitNewWorkerDraftBatch(confirmedDuplicates: false)
        XCTAssertFalse(vm.isSubmittingNewWorkers)
        XCTAssertTrue(vm.bannerIsError)
        XCTAssertEqual(vm.bannerMessage, "Máy chủ hiện tại chưa hỗ trợ ghi nhận nguồn Cộng tác viên (CTV). Hồ sơ và lựa chọn đã nhập vẫn được giữ nguyên.")
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.hasSuffix("/api/direct-entry/batches") }), "Legacy /batches fallback MUST be blocked when batch has CTV")
        XCTAssertEqual(vm.newWorkerDraftRows.count, 1)
        XCTAssertEqual(vm.newWorkerDraftRows[0].collaboratorId, "ctv_hoa")
        XCTAssertEqual(vm.newWorkerDraftRows[0].portraitFile, att)

        // 2. 400 BATCH_INVALID when `!supportsCollaborators` -> also blocked cleanly & keeps draft
        MockURLProtocol.resetRecordedUrls()
        statusToReturn = 400
        bodyToReturn = #"{"ok":false,"error":{"code":"BATCH_INVALID","message":"Unknown collaborator_id"}}"#
        await vm.submitNewWorkerDraftBatch(confirmedDuplicates: true)
        XCTAssertEqual(vm.bannerMessage, "Máy chủ hiện tại chưa hỗ trợ ghi nhận nguồn Cộng tác viên (CTV). Hồ sơ và lựa chọn đã nhập vẫn được giữ nguyên.")
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.hasSuffix("/api/direct-entry/batches") }))
        XCTAssertEqual(vm.newWorkerDraftRows[0].collaboratorId, "ctv_hoa")

        // 3. Non-CTV batch (`.hrpDirect`) on 404 still falls back to `/api/direct-entry/batches`
        MockURLProtocol.resetRecordedUrls()
        statusToReturn = 404
        bodyToReturn = #"{"ok":false,"error":"NOT_FOUND"}"#
        let hrpOnlyDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Trần Văn F",
            soCccd: "034099006677",
            duAn: "Dự án A",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: "11111111-1111-4111-8111-111111111111",
            nguoiTuyen: "NVTD"
        )
        let nonCtvRes = await service.submitBatch(drafts: [hrpOnlyDraft])
        if case .failure = nonCtvRes {
            XCTFail("Expected non-CTV 404 to fall back to legacy /api/direct-entry/batches")
        }
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.hasSuffix("/api/direct-entry/batches") }))
    }

    func testCollaboratorPrivilegedEditPatchAndWorkerDirectoryFilter() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(#"{"ok":true,"items":[],"total":0,"has_more":false}"#.utf8))
        }

        let client = makeMockHttpClient()
        let service = DirectEntryService(httpClient: client)
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.ctvedit.\(UUID().uuidString)"))
        let hrpRecId = "11111111-1111-4111-8111-111111111111"
        let vendorRecId = "22222222-2222-4222-8222-222222222222"

        service.setLoadedCatalog(DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án A")],
            catalogRecruiters: [
                DirectEntryCatalogRecruiter(recruiterId: hrpRecId, displayName: "NVTD HRP", providerType: "hrp"),
                DirectEntryCatalogRecruiter(recruiterId: vendorRecId, displayName: "Vendor A", providerType: "vendor")
            ],
            catalogCollaborators: [
                DirectEntryCatalogCollaborator(collaboratorId: "ctv_old", displayName: "CTV Đã Ngừng", active: false),
                DirectEntryCatalogCollaborator(collaboratorId: "ctv_new", displayName: "CTV Mới", active: true)
            ],
            supportsCollaborators: true
        ))

        // 1. Parse WorkerEntryDetail with historical inactive CTV
        let detail = DirectEntryService.parseWorkerEntryDetail([
            "entry": [
                "entry_id": "entry-ctv-1",
                "version": 2,
                "employee_code": "hrp-1126-000111",
                "display_name": "Phạm Văn CTV",
                "project_id": "proj-1",
                "project_display": "Dự án A",
                "first_work_date": "2026-11-20",
                "recruiter_id": hrpRecId,
                "recruiter_display": "NVTD HRP",
                "provider_type": "hrp",
                "collaborator_id": "ctv_old",
                "collaborator_display_name": "CTV Đã Ngừng",
                "labor_type": "SEASONAL",
                "labor_type_display": "Thời vụ",
                "employment_status": ["status": "ON", "effective_date": "2026-11-20", "version": 1],
                "worker_details": [
                    "display_name": "Phạm Văn CTV",
                    "phone": ["state": "provided", "value": "0901112223"]
                ]
            ]
        ])
        XCTAssertEqual(detail.resolvedSourceMode, .ctv)
        XCTAssertEqual(detail.sourceDisplayLabel, "CTV")
        XCTAssertEqual(detail.resolvedCollaboratorDisplay, "CTV Đã Ngừng")

        var form = DirectEntryService.buildDirectEditFormInput(from: detail)
        XCTAssertEqual(form.sourceMode, .ctv)
        XCTAssertEqual(form.collaboratorId, "ctv_old")
        XCTAssertEqual(form.collaboratorDisplayName, "CTV Đã Ngừng")

        // 2. Edit unrelated field (phone) while keeping inactive historical CTV -> validation passes & patch OMITS collaborator_id
        form.phone = "0909888777"
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: detail, input: form).isEmpty)
        let phoneOnlyPatch = DirectEntryService.buildDirectEditPatch(baseline: detail, input: form)
        XCTAssertFalse(phoneOnlyPatch.keys.contains("collaborator_id"), "Unchanged historical CTV must omit collaborator_id from patch")
        let phoneJsonData = try JSONSerialization.data(withJSONObject: phoneOnlyPatch)
        let phoneJsonStr = String(data: phoneJsonData, encoding: .utf8) ?? ""
        XCTAssertFalse(phoneJsonStr.contains("collaborator_id"))

        // 3. Switch `.ctv -> .hrpDirect` -> serializes `"collaborator_id":null`
        var toHrpForm = DirectEntryService.buildDirectEditFormInput(from: detail)
        toHrpForm.switchSourceMode(to: .hrpDirect)
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: detail, input: toHrpForm).isEmpty)
        let toHrpPatch = DirectEntryService.buildDirectEditPatch(baseline: detail, input: toHrpForm)
        XCTAssertTrue(toHrpPatch["collaborator_id"] is NSNull)
        let toHrpJsonData = try JSONSerialization.data(withJSONObject: toHrpPatch)
        let toHrpJsonStr = String(data: toHrpJsonData, encoding: .utf8) ?? ""
        XCTAssertTrue(toHrpJsonStr.contains(#""collaborator_id":null"#))

        // 4. Switch `.ctv -> .vendor` -> clears CTV (`null`) and updates `recruiter_id`
        var toVendorForm = DirectEntryService.buildDirectEditFormInput(from: detail)
        toVendorForm.switchSourceMode(to: .vendor)
        toVendorForm.recruiterId = vendorRecId
        toVendorForm.recruiterDisplay = "Vendor A"
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: detail, input: toVendorForm).isEmpty)
        let toVendorPatch = DirectEntryService.buildDirectEditPatch(baseline: detail, input: toVendorForm)
        XCTAssertTrue(toVendorPatch["collaborator_id"] is NSNull)
        XCTAssertEqual(toVendorPatch["recruiter_id"] as? String, vendorRecId)

        // 5. Switch to another active CTV -> sends new `collaborator_id`
        var newCtvForm = DirectEntryService.buildDirectEditFormInput(from: detail)
        newCtvForm.collaboratorId = "ctv_new"
        newCtvForm.collaboratorDisplayName = "CTV Mới"
        let newCtvPatch = DirectEntryService.buildDirectEditPatch(baseline: detail, input: newCtvForm)
        XCTAssertEqual(newCtvPatch["collaborator_id"] as? String, "ctv_new")

        // 6. WorkerItem display rules (Vendor, CTV with fallback ID, HRP)
        let vendorWorker = MiniBiRepository.parseWorkerItem([
            "entry_id": "w-v", "provider_type": "vendor", "collaborator_id": NSNull()
        ])
        let ctvFallbackWorker = MiniBiRepository.parseWorkerItem([
            "entry_id": "w-c", "provider_type": "hrp", "collaborator_id": "ctv_unknown_inactive"
        ])
        let hrpWorker = MiniBiRepository.parseWorkerItem([
            "entry_id": "w-h", "provider_type": "hrp"
        ])
        XCTAssertEqual(vendorWorker.sourceDisplayLabel, "Vendor")
        XCTAssertEqual(ctvFallbackWorker.sourceDisplayLabel, "CTV")
        XCTAssertEqual(ctvFallbackWorker.resolvedCollaboratorDisplay, "ctv_unknown_inactive")
        XCTAssertEqual(hrpWorker.sourceDisplayLabel, "HRP")

        // 7. `fetchWorkers` source filter query param (`hrp_direct`, `hrp_ctv`, `vendor`, omitted for `.all`)
        MockURLProtocol.resetRecordedUrls()
        _ = await repo.fetchWorkers(scope: "all", providerType: "")
        _ = await repo.fetchWorkers(scope: "all", providerType: "hrp_direct")
        _ = await repo.fetchWorkers(scope: "all", providerType: "hrp_ctv")
        _ = await repo.fetchWorkers(scope: "all", providerType: "vendor")
        let recorded = MockURLProtocol.recordedUrls().filter { $0.contains("/api/direct-entry/workers") }
        XCTAssertEqual(recorded.count, 4)
        XCTAssertFalse(recorded[0].contains("provider_type="))
        XCTAssertTrue(recorded[1].contains("provider_type=hrp_direct"))
        XCTAssertTrue(recorded[2].contains("provider_type=hrp_ctv"))
        XCTAssertTrue(recorded[3].contains("provider_type=vendor"))
    }

    // MARK: - Partner Account Tests (PR #62)

    @MainActor
    func testLoginPayload_HRP_NoLoginMode() async throws {
        // BREAKING #1 (v1.1.7): HRP login ALWAYS sends explicit "login_mode": "hrp"
        var capturedBody: [String: Any]? = nil
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            if req.url?.path == "/api/auth/login",
               let data = req.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                capturedBody = json
            }
            let url = req.url!
            let body = "{\"ok\":true,\"actor\":{\"app_user_id\":\"hrp-uid\",\"display_name\":\"HRP User\"}}"
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }
        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.partnertest1.\(UUID().uuidString)"))
        _ = await repo.login(identifier: "hrp@example.com", password: "pass123")
        XCTAssertNotNil(capturedBody, "Login body must be captured")
        XCTAssertEqual(capturedBody?["email"] as? String, "hrp@example.com")
        XCTAssertNotNil(capturedBody?["password"])
        XCTAssertEqual(capturedBody?["login_mode"] as? String, "hrp", "v1.1.7 login must ALWAYS send login_mode: hrp")
    }

    @MainActor
    func testLoginPayload_Partner_HasLoginMode() async throws {
        // BREAKING #1 (v1.1.7): Partner portal is closed — even if legacy loginMode:"partner" is passed, wire payload forces "login_mode": "hrp"
        var capturedBody: [String: Any]? = nil
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            if req.url?.path == "/api/auth/login",
               let data = req.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                capturedBody = json
            }
            let url = req.url!
            let body = "{\"ok\":true,\"actor\":{\"app_user_id\":\"vendor-uid\",\"display_name\":\"Vendor A\",\"partner_account\":{\"partner_kind\":\"VENDOR\",\"partner_code\":\"VND001\",\"account_state\":\"ACTIVE\",\"must_change_password\":false}}}"
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }
        let client = makeMockHttpClient()
        let repo = MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.partnertest2.\(UUID().uuidString)"))
        _ = await repo.login(identifier: "VND001", password: "pass123", loginMode: "partner")
        XCTAssertEqual(capturedBody?["login_mode"] as? String, "hrp", "Partner login mode is closed; client must force login_mode: hrp")
        XCTAssertEqual(capturedBody?["email"] as? String, "VND001")
    }

    func testParsePartnerAccount_Present() throws {
        // parsePartnerAccount must decode all fields correctly
        let raw: [String: Any] = [
            "partner_kind": "VENDOR",
            "partner_code": "VND-ABC",
            "account_state": "ACTIVE",
            "must_change_password": true
        ]
        let pa = MiniBiRepository.parsePartnerAccount(raw)
        XCTAssertNotNil(pa)
        XCTAssertEqual(pa?.partnerKind, "VENDOR")
        XCTAssertEqual(pa?.partnerCode, "VND-ABC")
        XCTAssertEqual(pa?.accountState, "ACTIVE")
        XCTAssertEqual(pa?.mustChangePassword, true)
        XCTAssertTrue(pa?.isVendor == true)
        XCTAssertFalse(pa?.isCollaborator == true)
    }

    func testParsePartnerAccount_Absent() throws {
        // parsePartnerAccount must return nil when field is absent (HRP staff)
        XCTAssertNil(MiniBiRepository.parsePartnerAccount(nil))
        XCTAssertNil(MiniBiRepository.parsePartnerAccount(NSNull()))
        XCTAssertNil(MiniBiRepository.parsePartnerAccount(["partner_kind": ""] as [String: Any]))
    }

    func testPartnerRouting_Vendor() throws {
        // Vendor user: isPartner, isVendorPartner, NOT isCollaboratorPartner
        let pa = PartnerAccount(partnerKind: "VENDOR", partnerCode: "V001", accountState: "ACTIVE", mustChangePassword: false)
        let user = MiniBiUser(id: "v1", username: "v1", fullName: "Vendor One", partnerAccount: pa)
        XCTAssertTrue(user.isPartner)
        XCTAssertTrue(user.isVendorPartner)
        XCTAssertFalse(user.isCollaboratorPartner)
        XCTAssertTrue(pa.isVendor)
        XCTAssertFalse(pa.isCollaborator)
    }

    func testPartnerRouting_Collaborator() throws {
        // CTV user: isPartner, isCollaboratorPartner, NOT isVendorPartner
        let pa = PartnerAccount(partnerKind: "COLLABORATOR", partnerCode: "CTV001", accountState: "ACTIVE", mustChangePassword: false)
        let user = MiniBiUser(id: "c1", username: "c1", fullName: "CTV One", partnerAccount: pa)
        XCTAssertTrue(user.isPartner)
        XCTAssertFalse(user.isVendorPartner)
        XCTAssertTrue(user.isCollaboratorPartner)
        XCTAssertFalse(pa.isVendor)
        XCTAssertTrue(pa.isCollaborator)
    }

    @MainActor
    func testProfilePatch_VersionConflict() async throws {
        // PATCH /api/partner/profile with 409 → must surface VERSION_CONFLICT path
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let statusCode = req.url?.path == "/api/partner/profile" && req.httpMethod == "PATCH" ? 409 : 200
            let body = statusCode == 409
                ? "{\"error\":{\"code\":\"VERSION_CONFLICT\",\"message\":\"Version mismatch\"}}"
                : "{\"ok\":true}"
            let resp = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data(body.utf8))
        }
        let client = makeMockHttpClient()
        let body: [String: Any] = ["display_name": "New Name", "address": "HCM", "phone": "09000", "expected_version": 1, "idempotency_key": UUID().uuidString]
        let response = await client.request(method: "PATCH", path: "/api/partner/profile", jsonBody: body)
        XCTAssertEqual(response.statusCode, 409)
        XCTAssertFalse(response.isSuccess)
        XCTAssertEqual(response.errorCode, "VERSION_CONFLICT")
    }

    @MainActor
    func testChangePassword_BodyShape() async throws {
        // POST /api/auth/change-password → body must have exactly currentPassword, newPassword, confirmPassword
        var capturedBody: [String: Any]? = nil
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            if req.url?.path == "/api/auth/change-password",
               let data = req.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                capturedBody = json
            }
            let url = req.url!
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            return (resp, Data("{\"ok\":true}".utf8))
        }
        let client = makeMockHttpClient()
        let body: [String: Any] = ["currentPassword": "old123", "newPassword": "newpass1", "confirmPassword": "newpass1"]
        _ = await client.request(method: "POST", path: "/api/auth/change-password", jsonBody: body)
        XCTAssertEqual(capturedBody?["currentPassword"] as? String, "old123")
        XCTAssertEqual(capturedBody?["newPassword"] as? String, "newpass1")
        XCTAssertEqual(capturedBody?["confirmPassword"] as? String, "newpass1")
        XCTAssertEqual(capturedBody?.keys.count, 3, "Change-password body must have exactly 3 keys")
    }

    // MARK: - Partner Portal Unified Shell Header & Role-Specific Footer Tests (PR #9)

    @MainActor
    private func makeIsolatedAppContext(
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
    private func makeIsolatedPartnerTestContext(baseUrl: String? = nil) -> (
        client: BackendHttpClient,
        repository: MiniBiRepository,
        viewModel: MiniBiViewModel,
        reminderManager: TaskReminderManager,
        cleanup: () -> Void
    ) {
        let ctx = makeIsolatedAppContext(scopePrefix: "partner.shell", useMockPublicJobsService: false, baseUrl: baseUrl)
        return (ctx.client, ctx.repository, ctx.viewModel, ctx.reminderManager, ctx.cleanup)
    }

    func testPartnerPortalTabs_VendorCTVAndHrpParity() throws {
        let vendorUser = MiniBiUser(
            id: "partner-vendor-1",
            username: "vnd001",
            fullName: "Công ty TNHH Vendor A",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VND001",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let vendorTabs = PartnerPortalTab.resolveTabs(for: vendorUser)
        XCTAssertEqual(vendorTabs, [.overview, .workers, .finance, .recruitment, .account])
        XCTAssertEqual(
            vendorTabs.map(\.titleVi),
            ["Tổng quan", "Nhân sự", "Tài chính", "Tin tuyển dụng", "Tài khoản"]
        )
        XCTAssertEqual(PartnerPortalTab.resolveDefaultTab(for: vendorUser), .overview)

        let expectedIcons: [(PartnerPortalTab, String, String)] = [
            (.overview, "chart.bar.fill", "chart.bar"),
            (.workers, "person.3.fill", "person.3"),
            (.finance, "banknote.fill", "banknote"),
            (.recruitment, "megaphone.fill", "megaphone"),
            (.account, "person.crop.circle.fill", "person.crop.circle")
        ]
        for (tab, filledIcon, outlineIcon) in expectedIcons {
            XCTAssertEqual(tab.tabIconName(isSelected: true), filledIcon)
            XCTAssertEqual(tab.tabIconName(isSelected: false), outlineIcon)
        }

        let ctvUser = MiniBiUser(
            id: "partner-ctv-1",
            username: "ctv001",
            fullName: "Nguyễn Văn CTV",
            partnerAccount: PartnerAccount(
                partnerKind: "COLLABORATOR",
                partnerCode: "CTV001",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let ctvTabs = PartnerPortalTab.resolveTabs(for: ctvUser)
        XCTAssertEqual(ctvTabs, [.recruitment, .account])
        XCTAssertEqual(ctvTabs.map(\.titleVi), ["Tin tuyển dụng", "Tài khoản"])
        XCTAssertEqual(PartnerPortalTab.resolveDefaultTab(for: ctvUser), .recruitment)
        XCTAssertFalse(ctvTabs.contains(.overview))
        XCTAssertFalse(ctvTabs.contains(.workers))
        XCTAssertFalse(ctvTabs.contains(.finance))

        let hrpUser = MiniBiUser(
            id: "hrp-user-1",
            username: "hrp.user",
            fullName: "Nhân sự HRP",
            permissions: ["entry_create", "submission_create", "entry_read", "entry_own"],
            allowedWorkerTabs: ["managed", "recruited"],
            partnerAccount: nil
        )
        XCTAssertEqual(PartnerPortalTab.resolveTabs(for: hrpUser), [])
        XCTAssertEqual(PartnerPortalTab.resolveTabs(for: nil), [])
        XCTAssertEqual(
            MiniBiNavDestination.resolveMainNavigationDestinations(for: hrpUser),
            [.dashboard, .workReports, .attendance, .workers, .recruitment]
        )
        XCTAssertEqual(MiniBiNavDestination.resolveDefaultDestination(for: hrpUser), .attendance)
        XCTAssertEqual(MiniBiNavDestination.resolveMainNavigationDestinations(for: vendorUser), [.partnerPortal])
        XCTAssertEqual(MiniBiNavDestination.resolveMainNavigationDestinations(for: ctvUser), [.partnerPortal])
        XCTAssertEqual(MiniBiNavDestination.resolveDefaultDestination(for: vendorUser), .partnerPortal)
        XCTAssertEqual(MiniBiNavDestination.resolveDefaultDestination(for: ctvUser), .partnerPortal)
    }

    @MainActor
    func testPartnerHeaderPreservedAcrossTabsAndSubSections() throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedPartnerTestContext()
        defer {
            ctx.cleanup()
            MockURLProtocol.resetRecordedUrls()
        }
        let viewModel = ctx.viewModel

        let vendorWithName = MiniBiUser(
            id: "vendor-hdr-1",
            username: "vnd001",
            fullName: "Công ty TNHH An Phát",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VND001",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let vendorNoName = MiniBiUser(
            id: "vendor-hdr-2",
            username: "vnd002",
            fullName: "   ",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VND002",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let hrpHandleFallback = MiniBiUser(
            id: "hrp-hdr-1",
            username: "hrp.handle",
            fullName: "",
            permissions: ["entry_read"],
            partnerAccount: nil
        )

        XCTAssertEqual(vendorWithName.topBarDisplayName, "Công ty TNHH An Phát")
        XCTAssertEqual(vendorNoName.topBarDisplayName, "VND002")
        XCTAssertEqual(hrpHandleFallback.topBarDisplayName, "hrp.handle")

        // BREAKING #1 (v1.1.7): Partner/CTV sessions are fail-closed on establishment and return to Login with AUTH_LOGIN_MODE_MISMATCH
        let expectedClosureMessage = BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"]

        viewModel.onAuthenticatedSessionEstablished(user: vendorWithName)
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertNil(viewModel.currentUser)
        XCTAssertEqual(viewModel.loginErrorMessage, expectedClosureMessage)

        viewModel.onAuthenticatedSessionEstablished(user: vendorNoName)
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertNil(viewModel.currentUser)
        XCTAssertEqual(viewModel.loginErrorMessage, expectedClosureMessage)

        let ctvUser = MiniBiUser(
            id: "ctv-hdr-1",
            username: "ctv001",
            fullName: "CTV Trần Thị Hoa",
            partnerAccount: PartnerAccount(
                partnerKind: "COLLABORATOR",
                partnerCode: "CTV001",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        viewModel.onAuthenticatedSessionEstablished(user: ctvUser)
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertNil(viewModel.currentUser)
        XCTAssertEqual(viewModel.loginErrorMessage, expectedClosureMessage)

        // Verify HRP contrast keeps bulletin + reminder top bar controls visible and brand badge intact
        viewModel.currentUser = hrpHandleFallback
        viewModel.isAuthenticated = true
        XCTAssertTrue(viewModel.shouldShowTopBarBulletinAndReminder)
        XCTAssertEqual(viewModel.environmentConfig.appBrandBadgeText, "BI")
        XCTAssertEqual(viewModel.headerUserDisplayName, "hrp.handle")
    }

    @MainActor
    func testPartnerSessionIsolation_NoInternalHrpApiCalls() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/auth/login" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"actor":{"app_user_id":"vendor-iso-1","username":"vnd_iso","display_name":"vnd_iso","partner_account":{"partner_kind":"VENDOR","partner_code":"VND-ISO","account_state":"ACTIVE","must_change_password":false}}}"#
                )
            }
            if path == "/api/auth/session" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"actor":{"app_user_id":"ctv-iso-1","username":"ctv_iso","display_name":"ctv_iso","partner_account":{"partner_kind":"COLLABORATOR","partner_code":"CTV-ISO","account_state":"ACTIVE","must_change_password":false}}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let isoBaseUrl = "https://partner-iso-\(UUID().uuidString.prefix(8).lowercased()).test"
        let ctx = makeIsolatedPartnerTestContext(baseUrl: isoBaseUrl)
        defer {
            ctx.cleanup()
            MockURLProtocol.resetRecordedUrls()
        }
        let repo = ctx.repository
        let viewModel = ctx.viewModel

        let forbiddenPrefixes = [
            "/api/home/",
            "/api/hrp-profiles/",
            "/api/crm/",
            "/api/direct-entry/",
            "/api/attendance/",
            "/api/work-reports/",
            "/api/bulletins",
            "/api/notifications",
            "/api/leave/",
            "/api/recruitment-posts",
            "/api/reporting/",
            "/api/salary-advance/"
        ]

        // 1. Repository login + fetchCurrentUser for Partner actors hit ONLY auth endpoints (and force login_mode: "hrp")
        let loginRes = await repo.login(identifier: "VND-ISO", password: "secret", loginMode: "partner")
        guard case .success(let vendorUser, _) = loginRes else {
            XCTFail("Expected repository login parsing to succeed")
            return
        }
        XCTAssertTrue(vendorUser.isVendorPartner)

        let sessionRes = await repo.fetchCurrentUser()
        guard case .success(let ctvUser, _) = sessionRes else {
            XCTFail("Expected repository session parsing to succeed")
            return
        }
        XCTAssertTrue(ctvUser.isCollaboratorPartner)

        let repoUrls = Self.recordedUrls(forBaseUrl: isoBaseUrl)
        XCTAssertEqual(repoUrls.count, 2, "Expected 2 auth requests on \(isoBaseUrl); got \(repoUrls)")
        XCTAssertTrue(repoUrls.contains(where: { $0.contains("/api/auth/login") }))
        XCTAssertTrue(repoUrls.contains(where: { $0.contains("/api/auth/session") }))
        for prefix in forbiddenPrefixes {
            XCTAssertFalse(
                repoUrls.contains(where: { $0.contains(prefix) }),
                "Partner auth/session must NEVER call internal endpoint \(prefix); got \(repoUrls)"
            )
        }

        // 2. BREAKING #1: MiniBiViewModel fails closed on Partner session — best-effort /api/auth/logout ONLY, 0 internal/home/crm calls
        MockURLProtocol.resetRecordedUrls()
        viewModel.onAuthenticatedSessionEstablished(user: vendorUser)
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertNil(viewModel.currentUser)
        XCTAssertEqual(viewModel.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])
        viewModel.reloadBulletins(notifyNewItems: true)
        await viewModel.refreshNotifications()
        viewModel.openBulletinFromNotification(bulletinId: "b-test-1")
        await viewModel.loadRecruitmentPosts(reset: true)
        await viewModel.loadHomeSummary()
        await viewModel.loadCrmAccess()
        try await Task.sleep(nanoseconds: 150_000_000)

        let vmUrls = Self.recordedUrls(forBaseUrl: isoBaseUrl)
        for prefix in forbiddenPrefixes {
            XCTAssertFalse(
                vmUrls.contains(where: { $0.contains(prefix) }),
                "Rejected Partner session must NEVER call internal/home/crm endpoint \(prefix); got \(vmUrls)"
            )
        }
        XCTAssertTrue(vmUrls.allSatisfy { $0.contains("/api/auth/logout") }, "Only best-effort /api/auth/logout may fire; got \(vmUrls)")
        XCTAssertEqual(viewModel.bulletinUnreadTotal, 0)
        XCTAssertTrue(viewModel.notifications.isEmpty)
        XCTAssertEqual(viewModel.unreadNotificationCount, 0)
        XCTAssertFalse(viewModel.isBulletinSheetPresented)
        XCTAssertEqual(ctx.reminderManager.lastSyncedAppBadgeCount, 0)

        // 3. Repeat fail-closed isolation check for CTV session
        MockURLProtocol.resetRecordedUrls()
        viewModel.onAuthenticatedSessionEstablished(user: ctvUser)
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertNil(viewModel.currentUser)
        viewModel.reloadBulletins(notifyNewItems: true)
        await viewModel.refreshNotifications()
        await viewModel.loadRecruitmentPosts(reset: true)
        await viewModel.loadHomeSummary()
        await viewModel.loadCrmAccess()
        try await Task.sleep(nanoseconds: 100_000_000)

        let ctvVmUrls = Self.recordedUrls(forBaseUrl: isoBaseUrl)
        for prefix in forbiddenPrefixes {
            XCTAssertFalse(
                ctvVmUrls.contains(where: { $0.contains(prefix) }),
                "Rejected CTV Partner session must NEVER call internal/home/crm endpoint \(prefix); got \(ctvVmUrls)"
            )
        }
        XCTAssertTrue(ctvVmUrls.allSatisfy { $0.contains("/api/auth/logout") }, "Only best-effort /api/auth/logout may fire; got \(ctvVmUrls)")
    }

    // MARK: - Public Jobs Portal & Quick Apply Tests (PR #63)

    private static func makePublicJobJson(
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

    @MainActor
    func testPublicJobsListAndDetailParsing() async throws {
        // 1. Contract constants & query builder rules
        XCTAssertEqual(PublicJobsPortalContract.defaultBaseUrl, "https://vieclammienbac.com.vn")
        XCTAssertEqual(PublicJobsPortalContract.defaultPageSize, 12)
        XCTAssertEqual(PublicJobsPortalContract.maxPageSize, 50)
        XCTAssertEqual(PublicJobsPortalContract.schemaVersion, 1)

        let defaultQuery = PublicJobsQuery()
        XCTAssertFalse(defaultQuery.hasActiveFilters)
        let defaultItems = defaultQuery.buildQueryItems()
        XCTAssertEqual(defaultItems.map(\.name), ["sort", "page", "page_size"])
        XCTAssertEqual(defaultItems.first(where: { $0.name == "sort" })?.value, "updated_desc")
        XCTAssertEqual(defaultItems.first(where: { $0.name == "page" })?.value, "1")
        XCTAssertEqual(defaultItems.first(where: { $0.name == "page_size" })?.value, "12")

        let emptyAndHighClamp = PublicJobsQuery(
            q: "   ",
            provinceCode: "",
            industrialParkCode: nil,
            laborTypeKey: "  ",
            shiftPattern: "",
            genderRequirement: nil,
            salaryAdvanceAvailableOnly: false,
            sort: .updatedDesc,
            page: 0,
            pageSize: 999
        )
        XCTAssertFalse(emptyAndHighClamp.hasActiveFilters)
        let clampedItems = emptyAndHighClamp.buildQueryItems()
        XCTAssertEqual(Set(clampedItems.map(\.name)).count, clampedItems.count, "Query keys must never duplicate")
        for omittedKey in ["q", "province_code", "industrial_park_code", "labor_type_key", "shift_pattern", "gender_requirement", "salary_advance_available"] {
            XCTAssertFalse(clampedItems.contains(where: { $0.name == omittedKey }), "Empty/disabled key '\(omittedKey)' must be omitted")
        }
        XCTAssertEqual(clampedItems.first(where: { $0.name == "page" })?.value, "1")
        XCTAssertEqual(clampedItems.first(where: { $0.name == "page_size" })?.value, "50")

        let lowClampItems = PublicJobsQuery(page: -4, pageSize: -10).buildQueryItems()
        XCTAssertEqual(lowClampItems.first(where: { $0.name == "page" })?.value, "1")
        XCTAssertEqual(lowClampItems.first(where: { $0.name == "page_size" })?.value, "1")

        let filteredQuery = PublicJobsQuery(
            q: "  Luxshare  ",
            provinceCode: "BAC_GIANG",
            industrialParkCode: "KCN_QUANG_CHAU",
            laborTypeKey: "THOI_VU",
            shiftPattern: "TWO_SHIFTS",
            genderRequirement: "ANY",
            salaryAdvanceAvailableOnly: true,
            sort: .publishedDesc,
            page: 2,
            pageSize: 20
        )
        XCTAssertTrue(filteredQuery.hasActiveFilters)
        let filteredItems = filteredQuery.buildQueryItems()
        XCTAssertEqual(Set(filteredItems.map(\.name)).count, filteredItems.count)
        let filteredMap = Dictionary(uniqueKeysWithValues: filteredItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(filteredMap["q"], "Luxshare")
        XCTAssertEqual(filteredMap["province_code"], "BAC_GIANG")
        XCTAssertEqual(filteredMap["industrial_park_code"], "KCN_QUANG_CHAU")
        XCTAssertEqual(filteredMap["labor_type_key"], "THOI_VU")
        XCTAssertEqual(filteredMap["shift_pattern"], "TWO_SHIFTS")
        XCTAssertEqual(filteredMap["gender_requirement"], "ANY")
        XCTAssertEqual(filteredMap["salary_advance_available"], "true")
        XCTAssertEqual(filteredMap["sort"], "published_desc")
        XCTAssertEqual(filteredMap["page"], "2")
        XCTAssertEqual(filteredMap["page_size"], "20")

        // 2. Parse GET /api/public/jobs response (items, pagination, facets)
        let job1Json = Self.makePublicJobJson(
            id: "pub-1",
            briefId: "11111111-2222-4333-8444-555555555601",
            publicSlug: "luxshare-quang-chau",
            customerName: "Công ty TNHH Luxshare ICT",
            salaryAdvanceAvailable: true
        )
        let job2Json = Self.makePublicJobJson(
            id: "pub-2",
            briefId: "11111111-2222-4333-8444-555555555602",
            publicSlug: "goertek-que-vo",
            customerName: "Công ty TNHH Goertek Vina",
            provinceCode: "BAC_NINH",
            provinceName: "Bắc Ninh",
            industrialParkCode: "KCN_QUE_VO",
            industrialParkName: "KCN Quế Võ",
            salaryAdvanceAvailable: false
        )
        let listPage1Json = """
        {
          "schema_version": 1,
          "items": [\(job1Json), \(job2Json)],
          "pagination": {
            "page": 1,
            "page_size": 12,
            "total_count": 15,
            "total_pages": 2
          },
          "facets": {
            "total_published_count": 15,
            "provinces": [
              {"province_code": "BAC_GIANG", "display_name": "Bắc Giang", "job_count": 9},
              {"province_code": "BAC_NINH", "display_name": "Bắc Ninh", "job_count": 6}
            ],
            "industrial_parks": [
              {"industrial_park_code": "KCN_QUANG_CHAU", "province_code": "BAC_GIANG", "display_name": "KCN Quang Châu", "job_count": 9},
              {"industrial_park_code": "KCN_QUE_VO", "province_code": "BAC_NINH", "display_name": "KCN Quế Võ", "job_count": 6}
            ],
            "labor_types": [
              {"labor_type_key": "THOI_VU", "display_name": "Thời vụ", "job_count": 11},
              {"labor_type_key": "CHINH_THUC", "display_name": "Chính thức", "job_count": 4}
            ]
          }
        }
        """
        let parsedList = try PublicJobsPortalService.parseJobsListResponse(Data(listPage1Json.utf8))
        XCTAssertEqual(parsedList.schemaVersion, 1)
        XCTAssertEqual(parsedList.items.count, 2)
        XCTAssertEqual(parsedList.items[0].id, "luxshare-quang-chau")
        XCTAssertEqual(parsedList.items[0].itemId, "pub-1")
        XCTAssertEqual(parsedList.items[0].location.provinceCode, "BAC_GIANG")
        XCTAssertEqual(parsedList.items[0].location.industrialParkName, "KCN Quang Châu")
        XCTAssertEqual(parsedList.items[0].general.customerName, "Công ty TNHH Luxshare ICT")
        XCTAssertEqual(parsedList.items[0].general.laborTypes.map(\.laborTypeKey), ["THOI_VU", "CHINH_THUC"])
        XCTAssertEqual(parsedList.items[0].candidate.genderLabel, "Nam/Nữ")
        XCTAssertEqual(parsedList.items[0].compensation.averageIncomeMinVnd, "9000000")
        XCTAssertEqual(parsedList.items[0].compensation.averageIncomeMaxVnd, "14000000")
        XCTAssertTrue(parsedList.items[0].compensation.salaryAdvanceAvailable)
        XCTAssertFalse(parsedList.items[1].compensation.salaryAdvanceAvailable)
        XCTAssertTrue(parsedList.items[0].documents.requireOtherDocuments)
        XCTAssertEqual(parsedList.items[0].documents.otherDocumentsText, "Mang bút bi xanh")

        XCTAssertEqual(parsedList.pagination.page, 1)
        XCTAssertEqual(parsedList.pagination.pageSize, 12)
        XCTAssertEqual(parsedList.pagination.totalCount, 15)
        XCTAssertEqual(parsedList.pagination.totalPages, 2)
        XCTAssertTrue(parsedList.pagination.hasMore)
        XCTAssertFalse(PublicJobsPagination(page: 2, pageSize: 12, totalCount: 15, totalPages: 2).hasMore)

        XCTAssertEqual(parsedList.facets.totalPublishedCount, 15)
        XCTAssertEqual(parsedList.facets.provinces.count, 2)
        XCTAssertEqual(parsedList.facets.provinces[0].formattedLabel, "Bắc Giang (9)")
        XCTAssertEqual(parsedList.facets.industrialParks.count, 2)
        XCTAssertEqual(parsedList.facets.industrialParks[1].provinceCode, "BAC_NINH")
        XCTAssertEqual(parsedList.facets.laborTypes.count, 2)
        XCTAssertEqual(parsedList.facets.laborTypes[0].formattedLabel, "Thời vụ (11)")

        // 3. Parse GET /api/public/jobs/{slug} canonical & alias responses
        let canonicalDetailJson = """
        {
          "schema_version": 1,
          "match_status": "FOUND_CANONICAL",
          "canonical_slug": "luxshare-quang-chau",
          "item": \(job1Json),
          "related_items": [\(job2Json)]
        }
        """
        let canonicalDetail = try PublicJobsPortalService.parseJobDetailResponse(Data(canonicalDetailJson.utf8))
        XCTAssertEqual(canonicalDetail.schemaVersion, 1)
        XCTAssertEqual(canonicalDetail.matchStatus, "FOUND_CANONICAL")
        XCTAssertEqual(canonicalDetail.canonicalSlug, "luxshare-quang-chau")
        XCTAssertEqual(canonicalDetail.item.publicSlug, "luxshare-quang-chau")
        XCTAssertEqual(canonicalDetail.relatedItems.count, 1)
        XCTAssertEqual(canonicalDetail.relatedItems[0].publicSlug, "goertek-que-vo")

        let aliasDetailJson = """
        {
          "schema_version": 1,
          "match_status": "FOUND_ALIAS",
          "canonical_slug": "luxshare-quang-chau-canonical",
          "item": \(Self.makePublicJobJson(id: "pub-1", briefId: "11111111-2222-4333-8444-555555555601", publicSlug: "luxshare-quang-chau-canonical", customerName: "Công ty TNHH Luxshare ICT")),
          "related_items": [\(job2Json)]
        }
        """
        let aliasDetail = try PublicJobsPortalService.parseJobDetailResponse(Data(aliasDetailJson.utf8))
        XCTAssertEqual(aliasDetail.matchStatus, "FOUND_ALIAS")
        XCTAssertEqual(aliasDetail.canonicalSlug, "luxshare-quang-chau-canonical")
        XCTAssertEqual(aliasDetail.item.publicSlug, "luxshare-quang-chau-canonical")
        XCTAssertEqual(aliasDetail.relatedItems.count, 1)

        // 4. End-to-end ViewModel list/load-more/alias detail fetch via MockURLProtocol
        MockURLProtocol.resetRecordedUrls()
        defer {
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/public/jobs" {
                return Self.makeJsonResponse(req, statusCode: 200, json: listPage1Json)
            }
            if path == "/api/public/jobs/luxshare-old-alias" {
                return Self.makeJsonResponse(req, statusCode: 200, json: aliasDetailJson)
            }
            return Self.makeJsonResponse(req, statusCode: 404, json: #"{"error":{"code":"NOT_FOUND"}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "public.jobs.parsing", useMockPublicJobsService: true)
        defer { ctx.cleanup() }

        await ctx.viewModel.loadPublicJobs(reset: true)
        XCTAssertEqual(ctx.viewModel.publicJobs.count, 2)
        XCTAssertEqual(ctx.viewModel.publicJobsFacets?.totalPublishedCount, 15)
        XCTAssertNil(ctx.viewModel.publicJobsError)

        await ctx.viewModel.openPublicJobDetail(slug: "luxshare-old-alias")
        XCTAssertEqual(ctx.viewModel.selectedPublicJobDetail?.matchStatus, "FOUND_ALIAS")
        XCTAssertEqual(ctx.viewModel.selectedPublicJobSlug, "luxshare-quang-chau-canonical")
        XCTAssertEqual(ctx.viewModel.selectedPublicJobDetail?.relatedItems.count, 1)

        let recorded = MockURLProtocol.recordedUrls()
        let recordedListUrl = recorded.first(where: { $0.hasPrefix("https://vieclammienbac.com.vn/api/public/jobs?") })
        XCTAssertNotNil(recordedListUrl)
        if let recordedListUrl, let comps = URLComponents(string: recordedListUrl) {
            let includeItems = (comps.queryItems ?? []).filter { $0.name == "include_contact" }
            XCTAssertEqual(includeItems.count, 1)
            XCTAssertEqual(includeItems.first?.value, "true")
        }
        XCTAssertTrue(recorded.contains("https://vieclammienbac.com.vn/api/public/jobs/luxshare-old-alias?include_contact=true"))
        XCTAssertFalse(recorded.contains(where: { $0.contains("/api/recruitment-posts") }))
    }

    func testPublicJobsIncludeContactAndForbiddenInternalKeys() throws {
        // 1. Forbidden internal keys contract
        XCTAssertTrue(PublicJobsPortalService.forbiddenInternalKeys.contains("manager_phone"))
        XCTAssertTrue(PublicJobsPortalService.forbiddenInternalKeys.contains("manager_name"))

        // 2. Both list and detail URL builders include strict literal include_contact=true once; apply does not
        let suiteName = "hrp.test.public.jobs.contact.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = PublicJobsPortalService(defaults: defaults)

        let listUrl = try XCTUnwrap(service.buildJobsListUrl())
        let listInclude = (URLComponents(url: listUrl, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .filter { $0.name == "include_contact" }
        XCTAssertEqual(listInclude.count, 1)
        XCTAssertEqual(listInclude.first?.value, "true")

        let filteredListUrl = try XCTUnwrap(service.buildJobsListUrl(query: PublicJobsQuery(q: "Foxconn", page: 2)))
        let filteredItems = URLComponents(url: filteredListUrl, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(filteredItems.filter { $0.name == "include_contact" }.map(\.value), ["true"])
        XCTAssertEqual(filteredItems.first(where: { $0.name == "q" })?.value, "Foxconn")

        let detailUrl = try XCTUnwrap(service.buildJobDetailUrl(slug: "foxconn-quang-chau"))
        XCTAssertEqual(detailUrl.absoluteString, "https://vieclammienbac.com.vn/api/public/jobs/foxconn-quang-chau?include_contact=true")
        XCTAssertNil(service.buildJobDetailUrl(slug: "   "))

        let applyUrl = try XCTUnwrap(service.buildQuickApplyUrl(slug: "foxconn-quang-chau"))
        XCTAssertNil(URLComponents(url: applyUrl, resolvingAgainstBaseURL: false)?.queryItems)

        // 3. Helper to build mutable job JSON objects
        func baseJobDict(slug: String = "luxshare-1") throws -> [String: Any] {
            let raw = Self.makePublicJobJson(
                id: "pub-\(slug)",
                briefId: "11111111-2222-4333-8444-555555555699",
                publicSlug: slug,
                customerName: "Công ty TNHH Luxshare"
            )
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        }

        func encodeList(_ items: [[String: Any]]) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["schema_version": 1, "items": items])
        }

        func encodeDetail(item: [String: Any], related: [[String: Any]] = []) throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                "match_status": "FOUND_CANONICAL",
                "canonical_slug": item["public_slug"] ?? "",
                "item": item,
                "related_items": related
            ])
        }

        // 4. Forward-compat: absent, null, blank, or non-string contact_* fields yield nil
        let legacyJob = try baseJobDict(slug: "legacy")
        var nullContactJob = try baseJobDict(slug: "null-contact")
        nullContactJob["contact_phone"] = NSNull()
        nullContactJob["contact_name"] = "   "
        nullContactJob["contact_role"] = NSNull()
        nullContactJob["future_additive_flag"] = true

        var nonStringContactJob = try baseJobDict(slug: "non-string-contact")
        nonStringContactJob["contact_phone"] = true
        nonStringContactJob["contact_name"] = 123
        nonStringContactJob["contact_role"] = false

        var blankPhoneJob = try baseJobDict(slug: "blank-phone")
        blankPhoneJob["contact_phone"] = "   "

        let legacyList = try PublicJobsPortalService.parseJobsListResponse(
            encodeList([legacyJob, nullContactJob, nonStringContactJob, blankPhoneJob])
        )
        for item in legacyList.items {
            XCTAssertNil(item.contactPhone)
            XCTAssertNil(item.contactName)
            XCTAssertNil(item.contactRole)
            XCTAssertNil(item.contactPhoneDisplay)
            XCTAssertNil(item.dialableContactPhoneUrl)
            XCTAssertEqual(item.contactDisplayLabel, "Liên hệ")
        }

        // 5. Strict shared dialablePhoneUrl allowlist (tel:)
        let rejectedPhones: [String?] = [
            nil,
            "",
            "   ",
            RecruitmentPostContract.unprovidedLabel,
            "0912***678",
            "0912•••678",
            "0912xxx678",
            "0912XXX678",
            "+84+912345678",
            "0912 345 678 / 0987 654 321",
            "0912345678 ext 12",
            "0912３45678",
            "0912#345678",
            "0912\n345678",
            "12",
            "12345",
            "+12345"
        ]
        for raw in rejectedPhones {
            XCTAssertNil(RecruitmentPostContract.dialablePhoneUrl(from: raw), "Expected nil for \(String(describing: raw))")
        }
        XCTAssertEqual(RecruitmentPostContract.dialablePhoneUrl(from: "123456")?.absoluteString, "tel:123456")
        XCTAssertEqual(RecruitmentPostContract.dialablePhoneUrl(from: "+84 912-345.678")?.absoluteString, "tel:+84912345678")
        XCTAssertEqual(RecruitmentPostContract.dialablePhoneUrl(from: "(0211) 221\u{00A0}6999\t")?.absoluteString, "tel:02112216999")

        // 6. Parse additive contact_* fields, role/name labels, and tel: URL sanitization
        var pmJob = try baseJobDict(slug: "pm")
        pmJob["contact_phone"] = "0964 984 866"
        pmJob["contact_name"] = "Nguyễn Văn A"
        pmJob["contact_role"] = "PROJECT_MANAGER"

        var posterNamed = try baseJobDict(slug: "poster-named")
        posterNamed["contact_phone"] = "+84 988.111-222"
        posterNamed["contact_name"] = "Trần Thị B"
        posterNamed["contact_role"] = "POSTER"

        var posterUnnamed = try baseJobDict(slug: "poster-unnamed")
        posterUnnamed["contact_phone"] = "0988***222"
        posterUnnamed["contact_role"] = "POSTER"

        var contactFallback = try baseJobDict(slug: "contact-fallback")
        contactFallback["contact_phone"] = "0912345678"
        contactFallback["contact_role"] = "CONTACT"

        var pmUnnamed = try baseJobDict(slug: "pm-unnamed")
        pmUnnamed["contact_phone"] = "0912345679"
        pmUnnamed["contact_role"] = "PROJECT_MANAGER"

        var unknownRoleNamed = try baseJobDict(slug: "unknown-role")
        unknownRoleNamed["contact_phone"] = "---"
        unknownRoleNamed["contact_name"] = "Lê C"
        unknownRoleNamed["contact_role"] = "FUTURE_ROLE"

        let parsedContacts = try PublicJobsPortalService.parseJobsListResponse(
            encodeList([pmJob, posterNamed, posterUnnamed, contactFallback, pmUnnamed, unknownRoleNamed])
        )
        XCTAssertEqual(parsedContacts.items[0].contactPhone, "0964 984 866")
        XCTAssertEqual(parsedContacts.items[0].contactName, "Nguyễn Văn A")
        XCTAssertEqual(parsedContacts.items[0].contactRole, "PROJECT_MANAGER")
        XCTAssertEqual(parsedContacts.items[0].contactDisplayLabel, "QLDA · Nguyễn Văn A")
        XCTAssertEqual(parsedContacts.items[0].dialableContactPhoneUrl?.absoluteString, "tel:0964984866")

        XCTAssertEqual(parsedContacts.items[1].contactDisplayLabel, "Trần Thị B")
        XCTAssertEqual(parsedContacts.items[1].dialableContactPhoneUrl?.absoluteString, "tel:+84988111222")

        XCTAssertEqual(parsedContacts.items[2].contactDisplayLabel, "Người đăng tin")
        XCTAssertEqual(parsedContacts.items[2].contactPhoneDisplay, "0988***222")
        XCTAssertNil(parsedContacts.items[2].dialableContactPhoneUrl, "Masked phone must never produce a tel: link")

        XCTAssertEqual(parsedContacts.items[3].contactDisplayLabel, "Liên hệ")
        XCTAssertEqual(parsedContacts.items[3].dialableContactPhoneUrl?.absoluteString, "tel:0912345678")

        XCTAssertEqual(parsedContacts.items[4].contactDisplayLabel, "QLDA")
        XCTAssertEqual(parsedContacts.items[5].contactDisplayLabel, "Lê C")
        XCTAssertNil(parsedContacts.items[5].dialableContactPhoneUrl)

        let parsedDetail = try PublicJobsPortalService.parseJobDetailResponse(encodeDetail(item: pmJob, related: [posterNamed]))
        XCTAssertEqual(parsedDetail.item.contactPhone, "0964 984 866")
        XCTAssertEqual(parsedDetail.item.contactDisplayLabel, "QLDA · Nguyễn Văn A")
        XCTAssertEqual(parsedDetail.relatedItems.first?.contactDisplayLabel, "Trần Thị B")

        // 7. Reject forbidden internal keys (case-insensitive) anywhere in root/data/facets/pagination/item/related_items
        for forbiddenKey in ["manager_phone", "manager_name", "MANAGER_PHONE", "Manager_Name"] {
            var leakedTop = pmJob
            leakedTop[forbiddenKey] = "secret"
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobsListResponse(encodeList([leakedTop])))
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobDetailResponse(encodeDetail(item: leakedTop)))

            var leakedNull = try baseJobDict(slug: "leaked-null")
            leakedNull[forbiddenKey] = NSNull()
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobsListResponse(encodeList([leakedNull])))

            var leakedGeneral = pmJob
            var gen = try XCTUnwrap(leakedGeneral["general"] as? [String: Any])
            gen[forbiddenKey] = "0900000000"
            leakedGeneral["general"] = gen
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobsListResponse(encodeList([leakedGeneral])))
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobDetailResponse(encodeDetail(item: pmJob, related: [leakedGeneral])))

            let leakedRootList = try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                forbiddenKey: "0900",
                "items": [pmJob]
            ])
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobsListResponse(leakedRootList))

            let leakedDataList = try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                "data": ["items": [pmJob], forbiddenKey: "0900"]
            ])
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobsListResponse(leakedDataList))

            let leakedFacetsList = try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                "items": [pmJob],
                "facets": ["total_published_count": 1, forbiddenKey: "0900"]
            ])
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobsListResponse(leakedFacetsList))

            let leakedPaginationList = try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                "items": [pmJob],
                "pagination": ["page": 1, forbiddenKey: "0900"]
            ])
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobsListResponse(leakedPaginationList))

            let leakedRootDetail = try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                forbiddenKey: "0900",
                "item": pmJob
            ])
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobDetailResponse(leakedRootDetail))

            let leakedDataDetail = try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                "data": ["item": pmJob, forbiddenKey: "0900"]
            ])
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobDetailResponse(leakedDataDetail))

            let leakedNestedRelatedDetail = try JSONSerialization.data(withJSONObject: [
                "schema_version": 1,
                "item": pmJob,
                "related_items": [[[forbiddenKey: "0900"]]]
            ])
            XCTAssertThrowsError(try PublicJobsPortalService.parseJobDetailResponse(leakedNestedRelatedDetail))
        }
    }

    func testPublicQuickApplyValidationAndPhoneNormalization() throws {
        // 1. Applicant name normalization
        let validNames: [(raw: String, expected: String)] = [
            ("  Nguyễn   Văn   A  ", "Nguyễn Văn A"),
            ("  Trần    Thị   B ", "Trần Thị B"),
            ("An", "An"),
            (String(repeating: "a", count: 120), String(repeating: "a", count: 120))
        ]
        for (raw, expected) in validNames {
            XCTAssertEqual(
                PublicQuickApplyContract.normalizeApplicantName(raw),
                expected,
                "Expected valid normalized name for '\(raw)'"
            )
        }

        let invalidNames = [
            "",
            "   ",
            "A",
            String(repeating: "a", count: 121),
            "Nguyễn\tVăn A",
            "Nguyễn\nVăn A",
            "Nguyễn\0Văn A",
            "Nguyễn\rVăn A",
            "Nguyễn\u{007F}Văn A"
        ]
        for raw in invalidNames {
            XCTAssertNil(
                PublicQuickApplyContract.normalizeApplicantName(raw),
                "Expected invalid name to be rejected: \(raw.debugDescription)"
            )
        }

        // 2. Vietnam phone normalization (^0[0-9]{9,10}$)
        let validPhones: [(raw: String, expected: String)] = [
            ("0964 984 866", "0964984866"),
            ("+84 964.984-866", "0964984866"),
            ("84964984866", "0964984866"),
            ("0211 221.6999", "02112216999"),
            ("+841234567890", "01234567890"),
            ("841234567890", "01234567890")
        ]
        let vnPhoneRegex = try NSRegularExpression(pattern: "^0[0-9]{9,10}$")
        for (raw, expected) in validPhones {
            let normalized = PublicQuickApplyContract.normalizeVietnamPhone(raw)
            XCTAssertEqual(normalized, expected, "Expected normalized phone for '\(raw)'")
            if let normalized {
                let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
                XCTAssertNotNil(vnPhoneRegex.firstMatch(in: normalized, options: [], range: range))
            }
        }

        let invalidPhones = [
            "",
            "   ",
            "12345",
            "84123",
            "+84123",
            "096498486",
            "096498486612",
            "096498486a",
            "0964\n984866",
            "0964\0984866"
        ]
        for raw in invalidPhones {
            XCTAssertNil(
                PublicQuickApplyContract.normalizeVietnamPhone(raw),
                "Expected invalid phone to be rejected: \(raw.debugDescription)"
            )
        }

        // 3. Idempotency key validation & body encoder errors
        XCTAssertTrue(PublicQuickApplyContract.isValidIdempotencyKey("abcDEF1234._:-xy"))
        XCTAssertFalse(PublicQuickApplyContract.isValidIdempotencyKey("short-key-15chr"))
        XCTAssertFalse(PublicQuickApplyContract.isValidIdempotencyKey(String(repeating: "k", count: 129)))
        XCTAssertFalse(PublicQuickApplyContract.isValidIdempotencyKey("invalid key with spaces!"))

        XCTAssertThrowsError(
            try PublicQuickApplyContract.makeQuickApplyBodyData(
                name: "A",
                phone: "0964984866",
                idempotencyKey: "valid-idempotency-key-1234"
            )
        ) { error in
            XCTAssertEqual((error as? PublicQuickApplyError)?.field, "applicant_name")
        }

        XCTAssertThrowsError(
            try PublicQuickApplyContract.makeQuickApplyBodyData(
                name: "Nguyễn Văn A",
                phone: "12345",
                idempotencyKey: "valid-idempotency-key-1234"
            )
        ) { error in
            XCTAssertEqual((error as? PublicQuickApplyError)?.field, "applicant_phone")
        }

        XCTAssertThrowsError(
            try PublicQuickApplyContract.makeQuickApplyBodyData(
                name: "Nguyễn Văn A",
                phone: "0964984866",
                idempotencyKey: "bad"
            )
        ) { error in
            XCTAssertEqual((error as? PublicQuickApplyError)?.field, "idempotency_key")
        }
    }

    @MainActor
    func testPublicQuickApplyPayloadIdempotencyAndCookieIsolation() async throws {
        // 1. Ephemeral session configuration must never store or transmit cookies
        let config = PublicJobsPortalService.makeEphemeralSessionConfiguration()
        XCTAssertFalse(config.httpShouldSetCookies)
        XCTAssertNil(config.httpCookieStorage)
        XCTAssertNil(config.urlCredentialStorage)
        XCTAssertEqual(config.requestCachePolicy, .reloadIgnoringLocalCacheData)

        let ctx = makeIsolatedAppContext(scopePrefix: "public.jobs.apply", useMockPublicJobsService: true)
        defer { ctx.cleanup() }

        // Seed both BI KeychainCookieStore and HTTPCookieStorage.shared to verify strict isolation
        if let biCookie = HTTPCookie(properties: [
            .domain: "bi.hrpartner.vn",
            .path: "/",
            .name: "hrp_session",
            .value: "secret-bi-token",
            .secure: "TRUE"
        ]) {
            ctx.repository.httpClient.cookieStore.saveCookies([biCookie], for: URL(string: "https://bi.hrpartner.vn")!)
        }
        if let portalCookie = HTTPCookie(properties: [
            .domain: "vieclammienbac.com.vn",
            .path: "/",
            .name: "bi_session_leak_check",
            .value: "should-never-be-sent",
            .secure: "TRUE"
        ]) {
            HTTPCookieStorage.shared.setCookie(portalCookie)
        }
        defer {
            if let portalUrl = URL(string: "https://vieclammienbac.com.vn"),
               let cookies = HTTPCookieStorage.shared.cookies(for: portalUrl) {
                for cookie in cookies where cookie.name == "bi_session_leak_check" {
                    HTTPCookieStorage.shared.deleteCookie(cookie)
                }
            }
        }

        final class MockApplyState: @unchecked Sendable {
            private let lock = NSLock()
            private var outcomes: [(statusCode: Int, headers: [String: String], body: String)] = []
            private(set) var handleCookiesFlags: [Bool] = []

            func enqueue(statusCode: Int, headers: [String: String] = ["Content-Type": "application/json"], body: String) {
                lock.lock()
                outcomes.append((statusCode, headers, body))
                lock.unlock()
            }

            func nextOutcome(handleCookies: Bool) -> (statusCode: Int, headers: [String: String], body: String) {
                lock.lock()
                defer { lock.unlock() }
                handleCookiesFlags.append(handleCookies)
                if !outcomes.isEmpty {
                    return outcomes.removeFirst()
                }
                return (201, ["Content-Type": "application/json"], #"{"status":"ACCEPTED","application_id":"app-fallback","submitted_at":"2026-11-30T11:00:00Z","idempotent_replay":false}"#)
            }
        }

        let mockState = MockApplyState()
        mockState.enqueue(
            statusCode: 503,
            body: #"{"error":{"code":"PUBLIC_JOBS_UNAVAILABLE","message":"Service temporarily unavailable"}}"#
        )
        mockState.enqueue(
            statusCode: 201,
            body: #"{"ok":true,"data":{"status":"ACCEPTED","application_id":"app-created-201","submitted_at":"2026-11-30T11:00:00Z","idempotent_replay":false}}"#
        )

        MockURLProtocol.resetRecordedUrls()
        defer {
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }
        MockURLProtocol.requestHandler = { req in
            let url = req.url ?? URL(string: "https://vieclammienbac.com.vn")!
            let next = mockState.nextOutcome(handleCookies: req.httpShouldHandleCookies)
            let resp = HTTPURLResponse(
                url: url,
                statusCode: next.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: next.headers
            )!
            return (resp, Data(next.body.utf8))
        }

        let job1 = PublicJobItem(
            itemId: "pub-1",
            briefId: "11111111-2222-4333-8444-555555555601",
            publicSlug: "luxshare-quang-chau",
            location: PublicJobLocation(
                provinceCode: "BAC_GIANG",
                provinceName: "Bắc Giang",
                industrialParkCode: "KCN_QUANG_CHAU",
                industrialParkName: "KCN Quang Châu"
            ),
            general: PublicJobGeneral(
                customerName: "Công ty TNHH Luxshare ICT",
                jobDescription: "Lắp ráp linh kiện"
            ),
            candidate: PublicJobCandidate(),
            compensation: RecruitmentPostCompensationSection(),
            documents: RecruitmentPostDocumentsSection()
        )
        let job2 = PublicJobItem(
            itemId: "pub-2",
            briefId: "11111111-2222-4333-8444-555555555602",
            publicSlug: "goertek-que-vo",
            location: PublicJobLocation(
                provinceCode: "BAC_NINH",
                provinceName: "Bắc Ninh",
                industrialParkCode: "KCN_QUE_VO",
                industrialParkName: "KCN Quế Võ"
            ),
            general: PublicJobGeneral(
                customerName: "Công ty TNHH Goertek Vina",
                jobDescription: "Kiểm tra ngoại quan"
            ),
            candidate: PublicJobCandidate(),
            compensation: RecruitmentPostCompensationSection(),
            documents: RecruitmentPostDocumentsSection()
        )

        // 2. Submit -> 503 failure -> Retry keeps EXACT SAME Idempotency-Key & 3-key JSON body
        let vm = ctx.viewModel
        vm.openQuickApply(for: job1)
        vm.quickApplyApplicantName = "  Nguyễn   Văn   A  "
        vm.quickApplyApplicantPhone = "+84 964.984-866"

        await vm.submitQuickApply()
        XCTAssertNil(vm.quickApplyResult)
        XCTAssertNotNil(vm.quickApplyErrorMessage)
        XCTAssertFalse(vm.isSubmittingQuickApply)

        await vm.submitQuickApply()
        XCTAssertEqual(vm.quickApplyResult?.status, "ACCEPTED")
        XCTAssertEqual(vm.quickApplyResult?.applicationId, "app-created-201")
        XCTAssertEqual(vm.quickApplyResult?.idempotentReplay, false)
        XCTAssertNil(vm.quickApplyErrorMessage)

        let postRequests = MockURLProtocol.recordedRequests()
        XCTAssertEqual(postRequests.count, 2)
        XCTAssertEqual(mockState.handleCookiesFlags, [false, false])

        let keyPattern = try NSRegularExpression(pattern: "^[A-Za-z0-9._:-]{16,128}$")
        var recordedHeaderKeys: [String] = []
        var recordedBodyKeys: [String] = []
        for req in postRequests {
            XCTAssertEqual(req.method, "POST")
            XCTAssertEqual(req.url, "https://vieclammienbac.com.vn/api/public/jobs/luxshare-quang-chau/apply")
            XCTAssertFalse(req.url.contains("/api/recruitment-posts"))
            XCTAssertFalse(
                req.headers.keys.contains(where: { $0.lowercased() == "cookie" }),
                "Public apply request must NEVER send Cookie header: \(req.headers)"
            )

            let bodyObj = try XCTUnwrap(
                JSONSerialization.jsonObject(with: Data(req.bodyString.utf8)) as? [String: Any]
            )
            XCTAssertEqual(
                Set(bodyObj.keys),
                ["applicant_name", "applicant_phone", "idempotency_key"],
                "Quick apply payload must contain STRICTLY 3 keys"
            )
            XCTAssertEqual(bodyObj["applicant_name"] as? String, "Nguyễn Văn A")
            XCTAssertEqual(bodyObj["applicant_phone"] as? String, "0964984866")

            let bodyKey = try XCTUnwrap(bodyObj["idempotency_key"] as? String)
            let headerKey = try XCTUnwrap(
                req.headers.first(where: { $0.key.lowercased() == "idempotency-key" })?.value
            )
            XCTAssertEqual(headerKey, bodyKey)
            let keyRange = NSRange(headerKey.startIndex..<headerKey.endIndex, in: headerKey)
            XCTAssertNotNil(keyPattern.firstMatch(in: headerKey, options: [], range: keyRange))

            recordedHeaderKeys.append(headerKey)
            recordedBodyKeys.append(bodyKey)
        }
        XCTAssertEqual(recordedHeaderKeys[0], recordedHeaderKeys[1], "Retry after 503 must reuse exact Idempotency-Key header")
        XCTAssertEqual(recordedBodyKeys[0], recordedBodyKeys[1], "Retry after 503 must reuse exact idempotency_key body")

        let firstKey = recordedHeaderKeys[0]

        // 3. Editing name, editing phone, changing job slug, or closing/reopening generates a NEW key
        vm.quickApplyApplicantName = "Nguyễn Văn B"
        let editedNameKey = vm.resolvedQuickApplyIdempotencyKeyForCurrentDraft()
        XCTAssertNotEqual(editedNameKey, firstKey)

        vm.quickApplyApplicantPhone = "0988777666"
        let editedPhoneKey = vm.resolvedQuickApplyIdempotencyKeyForCurrentDraft()
        XCTAssertNotEqual(editedPhoneKey, editedNameKey)

        vm.closeQuickApply()
        vm.openQuickApply(for: job1)
        vm.quickApplyApplicantName = "  Nguyễn   Văn   A  "
        vm.quickApplyApplicantPhone = "+84 964.984-866"
        let reopenedKey = vm.resolvedQuickApplyIdempotencyKeyForCurrentDraft()
        XCTAssertNotEqual(reopenedKey, firstKey)

        vm.openQuickApply(for: job2)
        vm.quickApplyApplicantName = "  Nguyễn   Văn   A  "
        vm.quickApplyApplicantPhone = "+84 964.984-866"
        let switchedJobKey = vm.resolvedQuickApplyIdempotencyKeyForCurrentDraft()
        XCTAssertNotEqual(switchedJobKey, reopenedKey)

        var tracker = PublicQuickApplyIdempotencyTracker()
        let tKey1 = tracker.resolveKey(forSlug: "job-a", name: "  Nguyễn   Văn   A ", phone: "0964 984 866")
        let tKey2 = tracker.resolveKey(forSlug: "job-a", name: "Nguyễn Văn A", phone: "+84964984866")
        XCTAssertEqual(tKey1, tKey2, "Equivalent normalized draft for same slug must preserve key")
        let tKeyDiffSlug = tracker.resolveKey(forSlug: "job-b", name: "Nguyễn Văn A", phone: "0964984866")
        XCTAssertNotEqual(tKeyDiffSlug, tKey1)
        tracker.resetForNewSession()
        let tKeyAfterReset = tracker.resolveKey(forSlug: "job-b", name: "Nguyễn Văn A", phone: "0964984866")
        XCTAssertNotEqual(tKeyAfterReset, tKeyDiffSlug)

        // 4. Error mapping (404, 422, 429 JSON + Retry-After header) and 200 replay vs 201
        mockState.enqueue(
            statusCode: 404,
            body: #"{"error":{"code":"APPLICATION_JOB_UNAVAILABLE","message":"Job closed"}}"#
        )
        mockState.enqueue(
            statusCode: 422,
            body: #"{"error":{"code":"APPLICATION_VALIDATION_FAILED","field":"applicant_phone","message":"Invalid phone"}}"#
        )
        mockState.enqueue(
            statusCode: 429,
            body: #"{"error":{"code":"RATE_LIMITED","retry_after_seconds":45,"message":"Too many requests"}}"#
        )
        mockState.enqueue(
            statusCode: 429,
            headers: ["Content-Type": "application/json", "Retry-After": "90"],
            body: #"{"error":{"code":"RATE_LIMITED","message":"Rate limited"}}"#
        )
        mockState.enqueue(
            statusCode: 200,
            body: #"{"status":"ACCEPTED","application_id":"app-replay-200","submitted_at":"2026-11-30T11:01:00Z","idempotent_replay":true}"#
        )
        mockState.enqueue(
            statusCode: 201,
            body: #"{"status":"ACCEPTED","application_id":"app-new-201","submitted_at":"2026-11-30T11:02:00Z","idempotent_replay":false}"#
        )

        let svc = ctx.publicJobsService
        do {
            _ = try await svc.submitQuickApply(
                slug: "closed-job",
                applicantName: "Nguyễn Văn A",
                applicantPhone: "0964984866",
                idempotencyKey: "key-test-404-00001"
            )
            XCTFail("Expected 404 APPLICATION_JOB_UNAVAILABLE error")
        } catch let err as PublicQuickApplyError {
            XCTAssertEqual(err.statusCode, 404)
            XCTAssertEqual(err.code, "APPLICATION_JOB_UNAVAILABLE")
        }

        do {
            _ = try await svc.submitQuickApply(
                slug: "luxshare-quang-chau",
                applicantName: "Nguyễn Văn A",
                applicantPhone: "0964984866",
                idempotencyKey: "key-test-422-00002"
            )
            XCTFail("Expected 422 APPLICATION_VALIDATION_FAILED error")
        } catch let err as PublicQuickApplyError {
            XCTAssertEqual(err.statusCode, 422)
            XCTAssertEqual(err.code, "APPLICATION_VALIDATION_FAILED")
            XCTAssertEqual(err.field, "applicant_phone")
        }

        do {
            _ = try await svc.submitQuickApply(
                slug: "luxshare-quang-chau",
                applicantName: "Nguyễn Văn A",
                applicantPhone: "0964984866",
                idempotencyKey: "key-test-429-00003"
            )
            XCTFail("Expected 429 RATE_LIMITED error")
        } catch let err as PublicQuickApplyError {
            XCTAssertEqual(err.statusCode, 429)
            XCTAssertEqual(err.code, "RATE_LIMITED")
            XCTAssertEqual(err.retryAfterSeconds, 45)
        }

        do {
            _ = try await svc.submitQuickApply(
                slug: "luxshare-quang-chau",
                applicantName: "Nguyễn Văn A",
                applicantPhone: "0964984866",
                idempotencyKey: "key-test-429-00004"
            )
            XCTFail("Expected 429 RATE_LIMITED Retry-After header error")
        } catch let err as PublicQuickApplyError {
            XCTAssertEqual(err.statusCode, 429)
            XCTAssertEqual(err.code, "RATE_LIMITED")
            XCTAssertEqual(err.retryAfterSeconds, 90)
        }

        let replayResp = try await svc.submitQuickApply(
            slug: "luxshare-quang-chau",
            applicantName: "Nguyễn Văn A",
            applicantPhone: "0964984866",
            idempotencyKey: "key-test-200-00005"
        )
        XCTAssertEqual(replayResp.status, "ACCEPTED")
        XCTAssertEqual(replayResp.applicationId, "app-replay-200")
        XCTAssertTrue(replayResp.idempotentReplay)

        let createdResp = try await svc.submitQuickApply(
            slug: "luxshare-quang-chau",
            applicantName: "Nguyễn Văn A",
            applicantPhone: "0964984866",
            idempotencyKey: "key-test-201-00006"
        )
        XCTAssertEqual(createdResp.status, "ACCEPTED")
        XCTAssertEqual(createdResp.applicationId, "app-new-201")
        XCTAssertFalse(createdResp.idempotentReplay)
    }

    @MainActor
    func testPublicJobsNavigationPreLoginPartnerAndHrp() async throws {
        MockURLProtocol.resetRecordedUrls()
        defer {
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }
        MockURLProtocol.requestHandler = { req in
            Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "public.jobs.nav", useMockPublicJobsService: true)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel

        // 1. Unauthenticated app entry opens directly into LoginScreen with strictly HRP-only login (Partner/CTV closed in v1.1.7)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertNil(vm.pendingLoginMode)
        XCTAssertEqual(LoginAccountType.allCases, [.hrp])
        XCTAssertEqual(LoginAccountType.allCases.map(\.rawValue), ["HRP"])
        XCTAssertFalse(LoginAccountType.allCases.map(\.rawValue).contains("Vendor / CTV"))
        XCTAssertFalse(LoginAccountType.allCases.map(\.rawValue).contains("NLĐ"))

        // 2. HrpCompanyProfileData matches company-profile.ts verbatim
        XCTAssertEqual(HrpCompanyProfileData.taxCode, "2500754513")
        XCTAssertEqual(HrpCompanyProfileData.hotlines.map(\.display), ["0211 2216999", "0964 984 866"])
        XCTAssertEqual(HrpCompanyProfileData.hotlines.map(\.tel), ["02112216999", "0964984866"])
        XCTAssertEqual(HrpCompanyProfileData.email, "nhanluchrp@gmail.com")
        XCTAssertEqual(HrpCompanyProfileData.website, "https://hrpvietnam.com/")
        XCTAssertEqual(HrpCompanyProfileData.mapUrl, "https://www.google.com/maps?q=21.314035,105.680883")
        XCTAssertEqual(
            HrpCompanyProfileData.aboutSections.map(\.title),
            [
                "HRP Việt Nam – Kết nối doanh nghiệp và người lao động",
                "Sàn Việc Làm Miền Bắc"
            ]
        )
        XCTAssertEqual(HrpCompanyProfileData.aboutSections.flatMap(\.paragraphs).count, 6)
        XCTAssertEqual(HrpCompanyProfileData.services.count, 5)

        // 3. BREAKING #1: Partner Vendor & CTV sessions fail closed and return to unauthenticated LoginScreen
        let vendorUser = MiniBiUser(
            id: "partner-vendor-pr63",
            username: "vnd063",
            fullName: "Vendor PR63",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VND063",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        vm.onAuthenticatedSessionEstablished(user: vendorUser)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])

        let ctvUser = MiniBiUser(
            id: "partner-ctv-pr63",
            username: "ctv063",
            fullName: "CTV PR63",
            partnerAccount: PartnerAccount(
                partnerKind: "COLLABORATOR",
                partnerCode: "CTV063",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        vm.onAuthenticatedSessionEstablished(user: ctvUser)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])

        // 4. HRP internal destinations remain 100% unchanged
        let hrpUser = MiniBiUser(
            id: "hrp-pr63",
            username: "hrp.user",
            fullName: "Nhân sự HRP",
            permissions: ["entry_create", "submission_create", "entry_read", "entry_own"],
            allowedWorkerTabs: ["managed", "recruited"],
            partnerAccount: nil
        )
        XCTAssertEqual(
            MiniBiNavDestination.resolveMainNavigationDestinations(for: hrpUser),
            [.dashboard, .workReports, .attendance, .workers, .recruitment]
        )
        XCTAssertEqual(MiniBiNavDestination.resolveDefaultDestination(for: hrpUser), .attendance)
        vm.onAuthenticatedSessionEstablished(user: hrpUser)
        XCTAssertEqual(vm.currentDestination, .attendance)
        XCTAssertEqual(vm.visiblePartnerTabs, [])
        XCTAssertTrue(vm.shouldShowTopBarBulletinAndReminder)
        await vm.performLogout()
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
    }

    // MARK: - Partner Vendor Finance Ledger Tests (BI PR #65)

    func testPartnerFinanceMoneyFormattingAndHugeNumbers() throws {
        // 1. Canonical valid signed VND minor-unit integers (pure-String grouping, no Int64/Double/Decimal loss)
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd("1500000"), "1.500.000 ₫")
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd("-1500000"), "-1.500.000 ₫")
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd("0"), "0 ₫")
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd("1"), "1 ₫")
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd("999"), "999 ₫")
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd("1000"), "1.000 ₫")
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd("-1000"), "-1.000 ₫")

        // Huge integers exceeding Int64.max (9_223_372_036_854_775_807 — 19 digits)
        XCTAssertEqual(
            PartnerFinanceContract.formatMinorVnd("99999999999999999999"),
            "99.999.999.999.999.999.999 ₫"
        )
        XCTAssertEqual(
            PartnerFinanceContract.formatMinorVnd("-123456789012345678901"),
            "-123.456.789.012.345.678.901 ₫"
        )
        XCTAssertEqual(
            PartnerFinanceContract.formatMinorVnd("123456789012345678901234567890"),
            "123.456.789.012.345.678.901.234.567.890 ₫"
        )

        XCTAssertTrue(PartnerFinanceContract.isValidSignedMoneyString("0"))
        XCTAssertTrue(PartnerFinanceContract.isValidSignedMoneyString("99999999999999999999"))
        XCTAssertTrue(PartnerFinanceContract.isValidSignedMoneyString("-123456789012345678901"))
        XCTAssertTrue(PartnerFinanceContract.isValidNonNegativeMoneyString("0"))
        XCTAssertTrue(PartnerFinanceContract.isValidNonNegativeMoneyString("99999999999999999999"))
        XCTAssertFalse(PartnerFinanceContract.isValidNonNegativeMoneyString("-1"))
        XCTAssertFalse(PartnerFinanceContract.isValidNonNegativeMoneyString("-123456789012345678901"))

        // 2. Invalid / malformed inputs must safely render em-dash ("—")
        XCTAssertEqual(PartnerFinanceContract.formatMinorVnd(nil), "—")
        let invalidMoneyInputs = [
            "",
            "   ",
            "abc",
            "12.34",
            "-0",
            "01",
            "-01",
            "+1000",
            "-",
            "1,500,000",
            " 1500000",
            "1500000 "
        ]
        for raw in invalidMoneyInputs {
            XCTAssertFalse(
                PartnerFinanceContract.isValidSignedMoneyString(raw),
                "Expected invalid signed money string: '\(raw)'"
            )
            XCTAssertEqual(
                PartnerFinanceContract.formatMinorVnd(raw),
                "—",
                "Expected '—' for malformed money input: '\(raw)'"
            )
        }
    }

    @MainActor
    func testPartnerFinanceQueryBuilderAndFilterReset() async throws {
        let explicitlyForbiddenKeys: Set<String> = [
            "vendor_id",
            "app_user_id",
            "auth_subject",
            "partner_id",
            "collaborator_id",
            "accountant_user_id",
            "x-vendor-id"
        ]
        let allForbiddenKeys = explicitlyForbiddenKeys.union(PartnerFinanceContract.forbiddenAuthorityQueryKeys)

        func assertValidQueryItems(
            _ items: [URLQueryItem],
            allowedKeys: Set<String>,
            file: StaticString = #filePath,
            line: UInt = #line
        ) {
            var seen = Set<String>()
            for item in items {
                let lowerKey = item.name.lowercased()
                XCTAssertTrue(allowedKeys.contains(item.name), "Unexpected query key '\(item.name)'", file: file, line: line)
                XCTAssertFalse(allForbiddenKeys.contains(lowerKey), "Forbidden identity query key '\(item.name)'", file: file, line: line)
                XCTAssertFalse(seen.contains(lowerKey), "Duplicate query key '\(item.name)'", file: file, line: line)
                seen.insert(lowerKey)
                let val = item.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                XCTAssertFalse(val.isEmpty, "Empty query value for key '\(item.name)'", file: file, line: line)
            }
        }

        // 1. Overview query builder
        let overviewDefault = PartnerFinanceContract.buildOverviewQueryItems(projectId: nil, contractType: .all)
        XCTAssertTrue(overviewDefault.isEmpty)
        let overviewWhitespace = PartnerFinanceContract.buildOverviewQueryItems(projectId: "   ", contractType: .all)
        XCTAssertTrue(overviewWhitespace.isEmpty)

        let overviewFiltered = PartnerFinanceContract.buildOverviewQueryItems(projectId: " proj-01 ", contractType: .seasonal)
        assertValidQueryItems(overviewFiltered, allowedKeys: ["project_id", "contract_type"])
        XCTAssertEqual(overviewFiltered.map(\.name), ["project_id", "contract_type"])
        XCTAssertEqual(overviewFiltered.map(\.value), ["proj-01", "SEASONAL"])

        // 2. Transactions query builder
        let txDefault = PartnerFinanceContract.buildTransactionsQueryItems(
            projectId: "",
            contractType: .all,
            month: "bad-month",
            category: .all,
            page: 0,
            pageSize: 999
        )
        assertValidQueryItems(txDefault, allowedKeys: ["project_id", "contract_type", "month", "category", "page", "page_size"])
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: txDefault.map { ($0.name, $0.value ?? "") }), [
            "page": "1",
            "page_size": "100"
        ])

        let txFiltered = PartnerFinanceContract.buildTransactionsQueryItems(
            projectId: "proj-02",
            contractType: .official,
            month: "2026-11",
            category: .reversal,
            page: 3,
            pageSize: 25
        )
        assertValidQueryItems(txFiltered, allowedKeys: ["project_id", "contract_type", "month", "category", "page", "page_size"])
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: txFiltered.map { ($0.name, $0.value ?? "") }), [
            "project_id": "proj-02",
            "contract_type": "OFFICIAL",
            "month": "2026-11",
            "category": "REVERSAL",
            "page": "3",
            "page_size": "25"
        ])

        // 3. Monthly query builder
        let monthlyFiltered = PartnerFinanceContract.buildMonthlyQueryItems(
            month: "2026-11",
            projectId: "proj-03",
            contractType: .unclassified
        )
        assertValidQueryItems(monthlyFiltered, allowedKeys: ["month", "project_id", "contract_type"])
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: monthlyFiltered.map { ($0.name, $0.value ?? "") }), [
            "month": "2026-11",
            "project_id": "proj-03",
            "contract_type": "UNCLASSIFIED"
        ])

        let monthlyInvalidMonth = PartnerFinanceContract.buildMonthlyQueryItems(
            month: "2026-99",
            projectId: " ",
            contractType: .all
        )
        assertValidQueryItems(monthlyInvalidMonth, allowedKeys: ["month"])
        XCTAssertEqual(monthlyInvalidMonth.count, 1)
        XCTAssertEqual(monthlyInvalidMonth.first?.value, PartnerFinanceContract.currentHcmYearMonth())

        // 4. Footer & sub-tab labels
        XCTAssertEqual(PartnerPortalTab.finance.titleVi, "Tài chính")
        XCTAssertEqual(PartnerFinanceSubTab.overview.titleVi, "Công nợ hiện tại")
        XCTAssertEqual(PartnerFinanceSubTab.transactions.titleVi, "Lịch sử giao dịch")
        XCTAssertEqual(PartnerFinanceSubTab.monthly.titleVi, "Báo cáo tháng")

        // 5. Filter changes on MiniBiViewModel must reset partnerFinanceTransactionPage back to 1
        MockURLProtocol.resetRecordedUrls()
        defer {
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }
        MockURLProtocol.requestHandler = { req in
            let url = req.url ?? URL(string: "https://bi.hrpartner.vn")!
            let path = url.path
            let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let requestedPage = Int(queryItems.first(where: { $0.name == "page" })?.value ?? "1") ?? 1
            if path == PartnerFinanceContract.transactionsPath {
                let json = """
                {
                  "ok": true,
                  "transactions": {
                    "filters": {"project_id": null, "contract_type": "all", "month": null, "category": "all"},
                    "pagination": {"page": \(requestedPage), "page_size": 25, "total_count": 100, "total_pages": 4},
                    "items": []
                  }
                }
                """
                return Self.makeJsonResponse(req, statusCode: 200, json: json)
            }
            if path == PartnerFinanceContract.overviewPath {
                let json = """
                {
                  "ok": true,
                  "overview": {
                    "authorization_date": "2026-11-30",
                    "vendor": {"vendor_id": "vnd-filter-1", "display_name": "Vendor Filter Test"},
                    "filters": {"project_id": null, "contract_type": "all"},
                    "summary": {
                      "payable_minor": "0",
                      "sub_ledger_advance_minor": "0",
                      "shared_advance_balance_minor": "0",
                      "shared_advance_movement_count": 0,
                      "sub_ledger_count": 0,
                      "has_any_ledger": false
                    },
                    "sub_ledgers": [],
                    "available_projects": []
                  }
                }
                """
                return Self.makeJsonResponse(req, statusCode: 200, json: json)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "partner.finance.filters")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel

        let vendorUser = MiniBiUser(
            id: "partner-vendor-filter-test",
            username: "vndfilter",
            fullName: "Vendor Filter Test",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VNDFLT",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        // BREAKING #1: partner session establishment fails closed; set direct state to exercise finance filter reset contract
        vm.onAuthenticatedSessionEstablished(user: vendorUser)
        XCTAssertFalse(vm.isAuthenticated)
        vm.currentUser = vendorUser
        vm.isAuthenticated = true
        vm.selectedPartnerFinanceSubTab = .transactions

        await vm.loadPartnerFinanceTransactions(page: 3, force: true)
        XCTAssertEqual(vm.partnerFinanceTransactionPage, 3)

        await vm.setPartnerFinanceProjectFilter("proj-alpha")
        XCTAssertEqual(vm.partnerFinanceTransactionPage, 1)
        XCTAssertEqual(vm.partnerFinanceProjectId, "proj-alpha")

        vm.partnerFinanceTransactionPage = 4
        await vm.setPartnerFinanceContractTypeFilter(.seasonal)
        XCTAssertEqual(vm.partnerFinanceTransactionPage, 1)
        XCTAssertEqual(vm.partnerFinanceContractType, .seasonal)

        vm.partnerFinanceTransactionPage = 3
        await vm.setPartnerFinanceTransactionMonth("2026-11")
        XCTAssertEqual(vm.partnerFinanceTransactionPage, 1)
        XCTAssertEqual(vm.partnerFinanceTransactionMonth, "2026-11")

        vm.partnerFinanceTransactionPage = 2
        await vm.setPartnerFinanceTransactionCategory(.payment)
        XCTAssertEqual(vm.partnerFinanceTransactionPage, 1)
        XCTAssertEqual(vm.partnerFinanceTransactionCategory, .payment)

        // Verify all outgoing HTTP requests carried ZERO forbidden identity params or headers
        let financeRequests = MockURLProtocol.recordedRequests().filter { $0.url.contains("/api/partner/finance") }
        XCTAssertFalse(financeRequests.isEmpty)
        for req in financeRequests {
            let comps = URLComponents(string: req.url)
            let qItems = comps?.queryItems ?? []
            for item in qItems {
                XCTAssertFalse(
                    allForbiddenKeys.contains(item.name.lowercased()),
                    "Outgoing finance URL emitted forbidden identity query param '\(item.name)': \(req.url)"
                )
            }
            for headerKey in req.headers.keys {
                XCTAssertFalse(
                    allForbiddenKeys.contains(headerKey.lowercased()),
                    "Outgoing finance request emitted forbidden identity header '\(headerKey)'"
                )
            }
        }
    }

    func testPartnerFinanceParsingOverviewTransactionsAndMonthly() throws {
        let hugePayable = "99999999999999999999"
        let hugeSubLedgerAdvance = "123456789012345678901"
        let hugeNegativeSharedAdvance = "-98765432109876543210"

        func decodeJsonDict(_ json: String) throws -> [String: Any] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8), options: []) as? [String: Any])
        }

        // 1. Overview parse (3 separate summary KPIs, PROJECT_ACCOUNTANT + LEGACY_UNALLOCATED, active & inactive available_projects, huge *_minor)
        let overviewJson = """
        {
          "ok": true,
          "overview": {
            "authorization_date": "2026-11-30",
            "vendor": {
              "vendor_id": "vnd-001",
              "display_name": "Công ty TNHH Vendor A"
            },
            "filters": {
              "project_id": null,
              "contract_type": "all"
            },
            "summary": {
              "payable_minor": "\(hugePayable)",
              "sub_ledger_advance_minor": "\(hugeSubLedgerAdvance)",
              "shared_advance_balance_minor": "\(hugeNegativeSharedAdvance)",
              "shared_advance_movement_count": 4,
              "sub_ledger_count": 2,
              "has_any_ledger": true
            },
            "sub_ledgers": [
              {
                "book_key": "proj-active:SEASONAL",
                "ledger_scope": "PROJECT_ACCOUNTANT",
                "project_id": "proj-active",
                "project_display_name": "Dự án Luxshare",
                "project_active": true,
                "contract_type": "SEASONAL",
                "current_balance_minor": "\(hugePayable)",
                "balance_direction": "PAYABLE",
                "payable_minor": "\(hugePayable)",
                "advance_minor": "0",
                "entry_count": 12,
                "has_opening_entry": true,
                "latest_effective_date": "2026-11-28"
              },
              {
                "book_key": "legacy:unallocated",
                "ledger_scope": "LEGACY_UNALLOCATED",
                "project_id": null,
                "project_display_name": null,
                "project_active": false,
                "contract_type": "UNCLASSIFIED",
                "current_balance_minor": "-\(hugeSubLedgerAdvance)",
                "balance_direction": "ADVANCE",
                "payable_minor": "0",
                "advance_minor": "\(hugeSubLedgerAdvance)",
                "entry_count": 3,
                "has_opening_entry": false,
                "latest_effective_date": "2026-10-15"
              }
            ],
            "available_projects": [
              {
                "project_id": "proj-active",
                "display_name": "Dự án Luxshare",
                "active": true
              },
              {
                "project_id": "proj-closed",
                "display_name": "Dự án Goertek (Đã đóng)",
                "active": false
              }
            ]
          }
        }
        """
        let overviewRoot = try decodeJsonDict(overviewJson)

        let parsedOverview = try PartnerFinanceContract.parseOverviewResponse(overviewRoot)
        XCTAssertEqual(parsedOverview.authorizationDate, "2026-11-30")
        XCTAssertEqual(parsedOverview.vendor.vendorId, "vnd-001")
        XCTAssertEqual(parsedOverview.vendor.displayName, "Công ty TNHH Vendor A")
        XCTAssertEqual(parsedOverview.summary.payableMinor, hugePayable)
        XCTAssertEqual(parsedOverview.summary.subLedgerAdvanceMinor, hugeSubLedgerAdvance)
        XCTAssertEqual(parsedOverview.summary.sharedAdvanceBalanceMinor, hugeNegativeSharedAdvance)
        XCTAssertEqual(parsedOverview.summary.sharedAdvanceMovementCount, 4)
        XCTAssertEqual(parsedOverview.summary.subLedgerCount, 2)
        XCTAssertTrue(parsedOverview.summary.hasAnyLedger)

        XCTAssertEqual(parsedOverview.subLedgers.count, 2)
        XCTAssertEqual(parsedOverview.subLedgers[0].ledgerScope, .projectAccountant)
        XCTAssertEqual(parsedOverview.subLedgers[0].projectActive, true)
        XCTAssertEqual(parsedOverview.subLedgers[0].balanceDirection, .payable)
        XCTAssertEqual(parsedOverview.subLedgers[0].currentBalanceMinor, hugePayable)
        XCTAssertEqual(parsedOverview.subLedgers[1].ledgerScope, .legacyUnallocated)
        XCTAssertEqual(parsedOverview.subLedgers[1].projectActive, false)
        XCTAssertEqual(parsedOverview.subLedgers[1].balanceDirection, .advance)
        XCTAssertEqual(parsedOverview.subLedgers[1].advanceMinor, hugeSubLedgerAdvance)

        XCTAssertEqual(parsedOverview.availableProjects.count, 2)
        XCTAssertEqual(parsedOverview.availableProjects[0].active, true)
        XCTAssertEqual(parsedOverview.availableProjects[1].projectId, "proj-closed")
        XCTAssertEqual(parsedOverview.availableProjects[1].active, false)

        // 2. Transactions parse (SUB_LEDGER + SHARED_ADVANCE, is_reversed, reversed_document_no, REVERSAL, pagination)
        let transactionsJson = """
        {
          "ok": true,
          "transactions": {
            "filters": {
              "project_id": "proj-active",
              "contract_type": "SEASONAL",
              "month": "2026-11",
              "category": "all"
            },
            "pagination": {
              "page": 2,
              "page_size": 25,
              "total_count": 53,
              "total_pages": 3
            },
            "items": [
              {
                "transaction_id": "tx-001",
                "source_kind": "SUB_LEDGER",
                "ledger_scope": "PROJECT_ACCOUNTANT",
                "effective_date": "2026-11-20",
                "document_no": "CT-2026-001",
                "project_id": "proj-active",
                "project_display_name": "Dự án Luxshare",
                "contract_type": "SEASONAL",
                "transaction_type": "PAYABLE_OBLIGATION",
                "transaction_category": "OBLIGATION",
                "amount_minor": "\(hugePayable)",
                "balance_delta_minor": "\(hugePayable)",
                "balance_after_minor": "\(hugePayable)",
                "is_reversed": true,
                "reversed_document_no": "REV-2026-001",
                "created_at": "2026-11-20T09:00:00Z"
              },
              {
                "transaction_id": "tx-002",
                "source_kind": "SUB_LEDGER",
                "ledger_scope": "PROJECT_ACCOUNTANT",
                "effective_date": "2026-11-21",
                "document_no": "REV-2026-001",
                "project_id": "proj-active",
                "project_display_name": "Dự án Luxshare",
                "contract_type": "SEASONAL",
                "transaction_type": "ENTRY_REVERSAL",
                "transaction_category": "REVERSAL",
                "amount_minor": "\(hugePayable)",
                "balance_delta_minor": "-\(hugePayable)",
                "balance_after_minor": "0",
                "is_reversed": false,
                "reversed_document_no": "CT-2026-001",
                "created_at": "2026-11-21T10:15:00Z"
              },
              {
                "transaction_id": "tx-003",
                "source_kind": "SHARED_ADVANCE",
                "ledger_scope": "SHARED_ADVANCE",
                "effective_date": "2026-11-22",
                "document_no": "TU-2026-009",
                "project_id": null,
                "project_display_name": null,
                "contract_type": null,
                "transaction_type": "SHARED_ADVANCE_DISBURSEMENT",
                "transaction_category": "ADVANCE",
                "amount_minor": "5000000",
                "balance_delta_minor": "-5000000",
                "balance_after_minor": "-5000000",
                "is_reversed": false,
                "reversed_document_no": null,
                "created_at": "2026-11-22T14:00:00Z"
              }
            ]
          }
        }
        """
        let transactionsRoot = try decodeJsonDict(transactionsJson)

        let parsedTransactions = try PartnerFinanceContract.parseTransactionsResponse(transactionsRoot)
        XCTAssertEqual(parsedTransactions.filters.projectId, "proj-active")
        XCTAssertEqual(parsedTransactions.filters.contractType, .seasonal)
        XCTAssertEqual(parsedTransactions.filters.month, "2026-11")
        XCTAssertEqual(parsedTransactions.pagination.page, 2)
        XCTAssertEqual(parsedTransactions.pagination.pageSize, 25)
        XCTAssertEqual(parsedTransactions.pagination.totalCount, 53)
        XCTAssertEqual(parsedTransactions.pagination.totalPages, 3)
        XCTAssertTrue(parsedTransactions.pagination.hasPrevious)
        XCTAssertTrue(parsedTransactions.pagination.hasNext)
        XCTAssertEqual(parsedTransactions.items.count, 3)

        XCTAssertEqual(parsedTransactions.items[0].sourceKind, .subLedger)
        XCTAssertEqual(parsedTransactions.items[0].ledgerScope, .projectAccountant)
        XCTAssertTrue(parsedTransactions.items[0].isReversed)
        XCTAssertEqual(parsedTransactions.items[0].reversedDocumentNo, "REV-2026-001")
        XCTAssertEqual(parsedTransactions.items[0].amountMinor, hugePayable)

        XCTAssertEqual(parsedTransactions.items[1].transactionCategory, "REVERSAL")
        XCTAssertEqual(parsedTransactions.items[1].reversedDocumentNo, "CT-2026-001")
        XCTAssertEqual(parsedTransactions.items[1].balanceDeltaMinor, "-\(hugePayable)")

        XCTAssertEqual(parsedTransactions.items[2].sourceKind, .sharedAdvance)
        XCTAssertEqual(parsedTransactions.items[2].ledgerScope, .sharedAdvance)
        XCTAssertNil(parsedTransactions.items[2].projectId)
        XCTAssertEqual(parsedTransactions.items[2].balanceAfterMinor, "-5000000")

        // 3. Monthly report parse (totals, rows with project_active == false, non-empty legacy_rows)
        let monthlyJson = """
        {
          "ok": true,
          "report": {
            "authorization_date": "2026-11-30",
            "vendor": {
              "vendor_id": "vnd-001",
              "display_name": "Công ty TNHH Vendor A"
            },
            "filters": {
              "month": "2026-11",
              "project_id": null,
              "contract_type": "all"
            },
            "totals": {
              "sub_ledger_count": 2,
              "balance_before_month_payable_minor": "\(hugePayable)",
              "balance_before_month_advance_minor": "0",
              "opening_payable_in_month_minor": "1000000",
              "opening_advance_in_month_minor": "0",
              "opening_payable_minor": "\(hugePayable)",
              "opening_advance_minor": "0",
              "obligations_in_month_minor": "5000000",
              "paid_in_month_minor": "2000000",
              "advanced_in_month_minor": "500000",
              "advance_offset_in_month_minor": "0",
              "paid_and_advanced_in_month_minor": "2500000",
              "closing_payable_minor": "\(hugePayable)",
              "closing_advance_minor": "0"
            },
            "rows": [
              {
                "book_key": "proj-closed:OFFICIAL",
                "project_id": "proj-closed",
                "project_display_name": "Dự án Goertek (Đã đóng)",
                "project_active": false,
                "contract_type": "OFFICIAL",
                "balance_before_month_minor": "\(hugePayable)",
                "opening_payable_in_month_minor": "0",
                "opening_advance_in_month_minor": "0",
                "opening_payable_minor": "\(hugePayable)",
                "opening_advance_minor": "0",
                "obligations_in_month_minor": "5000000",
                "paid_in_month_minor": "2000000",
                "advanced_in_month_minor": "500000",
                "advance_offset_in_month_minor": "0",
                "paid_and_advanced_in_month_minor": "2500000",
                "net_change_in_month_minor": "2500000",
                "closing_balance_minor": "\(hugePayable)",
                "closing_direction": "PAYABLE",
                "closing_payable_minor": "\(hugePayable)",
                "closing_advance_minor": "0",
                "current_balance_minor": "\(hugePayable)",
                "in_month_entry_count": 4,
                "total_entry_count": 19
              }
            ],
            "legacy_rows": [
              {
                "book_key": "legacy:unallocated",
                "balance_before_month_minor": "-1500000",
                "obligations_in_month_minor": "0",
                "paid_and_advanced_in_month_minor": "500000",
                "closing_balance_minor": "-2000000",
                "closing_direction": "ADVANCE",
                "in_month_entry_count": 1
              }
            ]
          }
        }
        """
        let monthlyRoot = try decodeJsonDict(monthlyJson)

        let parsedMonthly = try PartnerFinanceContract.parseMonthlyReportResponse(monthlyRoot)
        XCTAssertEqual(parsedMonthly.filters.month, "2026-11")
        XCTAssertEqual(parsedMonthly.totals.subLedgerCount, 2)
        XCTAssertEqual(parsedMonthly.totals.closingPayableMinor, hugePayable)
        XCTAssertEqual(parsedMonthly.rows.count, 1)
        XCTAssertEqual(parsedMonthly.rows[0].projectId, "proj-closed")
        XCTAssertFalse(parsedMonthly.rows[0].projectActive)
        XCTAssertEqual(parsedMonthly.rows[0].closingDirection, .payable)
        XCTAssertEqual(parsedMonthly.legacyRows.count, 1)
        XCTAssertEqual(parsedMonthly.legacyRows[0].id, "legacy:unallocated")
        XCTAssertEqual(parsedMonthly.legacyRows[0].closingBalanceMinor, "-2000000")
        XCTAssertEqual(parsedMonthly.legacyRows[0].closingDirection, .advance)
        XCTAssertEqual(parsedMonthly.legacyRows[0].inMonthEntryCount, 1)

        // 4. Forbidden PII keys MUST be rejected by every parser (top-level & nested)
        let forbiddenPiiKeys = [
            "accountant_user_id",
            "auth_subject",
            "responsible_accountant_display_name"
        ]
        for piiKey in forbiddenPiiKeys {
            var poisonedOverview = overviewRoot
            var nestedOverview = try XCTUnwrap(poisonedOverview["overview"] as? [String: Any])
            var subLedgers = try XCTUnwrap(nestedOverview["sub_ledgers"] as? [[String: Any]])
            subLedgers[0][piiKey] = "leaked-value"
            nestedOverview["sub_ledgers"] = subLedgers
            poisonedOverview["overview"] = nestedOverview
            XCTAssertThrowsError(try PartnerFinanceContract.parseOverviewResponse(poisonedOverview)) { error in
                XCTAssertEqual(error as? PartnerFinanceParseError, .forbiddenPiiField)
            }

            var poisonedTx = transactionsRoot
            var nestedTx = try XCTUnwrap(poisonedTx["transactions"] as? [String: Any])
            var txItems = try XCTUnwrap(nestedTx["items"] as? [[String: Any]])
            txItems[0][piiKey] = "leaked-value"
            nestedTx["items"] = txItems
            poisonedTx["transactions"] = nestedTx
            XCTAssertThrowsError(try PartnerFinanceContract.parseTransactionsResponse(poisonedTx)) { error in
                XCTAssertEqual(error as? PartnerFinanceParseError, .forbiddenPiiField)
            }

            var poisonedMonthly = monthlyRoot
            var nestedReport = try XCTUnwrap(poisonedMonthly["report"] as? [String: Any])
            var reportRows = try XCTUnwrap(nestedReport["rows"] as? [[String: Any]])
            reportRows[0][piiKey] = "leaked-value"
            nestedReport["rows"] = reportRows
            poisonedMonthly["report"] = nestedReport
            XCTAssertThrowsError(try PartnerFinanceContract.parseMonthlyReportResponse(poisonedMonthly)) { error in
                XCTAssertEqual(error as? PartnerFinanceParseError, .forbiddenPiiField)
            }
        }
    }

    @MainActor
    func testPartnerFinanceErrorsStaleResponsesIsolationAndRoleGates() async throws {
        final class MockFinanceRouter: @unchecked Sendable {
            private let lock = NSLock()
            private var nextOverviewOverride: (statusCode: Int, body: String)?
            private var activeVendorId: String = "vnd-A"
            private var activeVendorName: String = "Vendor A"

            static func makeOverviewJson(
                vendorId: String,
                displayName: String,
                projectId: String? = nil,
                payableMinor: String = "1500000",
                hasAnyLedger: Bool = true
            ) -> String {
                let projectIdJson = projectId.map { "\"\($0)\"" } ?? "null"
                let projectsJson = hasAnyLedger
                    ? """
                      [{"project_id":"proj-1","display_name":"Dự án 1","active":true}]
                      """
                    : "[]"
                let subLedgersJson = hasAnyLedger
                    ? """
                      [{
                        "book_key":"proj-1:SEASONAL",
                        "ledger_scope":"PROJECT_ACCOUNTANT",
                        "project_id":"proj-1",
                        "project_display_name":"Dự án 1",
                        "project_active":true,
                        "contract_type":"SEASONAL",
                        "current_balance_minor":"\(payableMinor)",
                        "balance_direction":"PAYABLE",
                        "payable_minor":"\(payableMinor)",
                        "advance_minor":"0",
                        "entry_count":2,
                        "has_opening_entry":false,
                        "latest_effective_date":"2026-11-30"
                      }]
                      """
                    : "[]"
                return """
                {
                  "ok": true,
                  "overview": {
                    "authorization_date": "2026-11-30",
                    "vendor": {"vendor_id": "\(vendorId)", "display_name": "\(displayName)"},
                    "filters": {"project_id": \(projectIdJson), "contract_type": "all"},
                    "summary": {
                      "payable_minor": "\(payableMinor)",
                      "sub_ledger_advance_minor": "0",
                      "shared_advance_balance_minor": "0",
                      "shared_advance_movement_count": 0,
                      "sub_ledger_count": \(hasAnyLedger ? 1 : 0),
                      "has_any_ledger": \(hasAnyLedger ? "true" : "false")
                    },
                    "sub_ledgers": \(subLedgersJson),
                    "available_projects": \(projectsJson)
                  }
                }
                """
            }

            static func makeTransactionsJson(docNo: String = "CT-001") -> String {
                """
                {
                  "ok": true,
                  "transactions": {
                    "filters": {"project_id": null, "contract_type": "all", "month": null, "category": "all"},
                    "pagination": {"page": 1, "page_size": 25, "total_count": 1, "total_pages": 1},
                    "items": [{
                      "transaction_id": "tx-\(docNo)",
                      "source_kind": "SUB_LEDGER",
                      "ledger_scope": "PROJECT_ACCOUNTANT",
                      "effective_date": "2026-11-30",
                      "document_no": "\(docNo)",
                      "project_id": "proj-1",
                      "project_display_name": "Dự án 1",
                      "contract_type": "SEASONAL",
                      "transaction_type": "PAYABLE_OBLIGATION",
                      "transaction_category": "OBLIGATION",
                      "amount_minor": "1500000",
                      "balance_delta_minor": "1500000",
                      "balance_after_minor": "1500000",
                      "is_reversed": false,
                      "reversed_document_no": null,
                      "created_at": "2026-11-30T08:00:00Z"
                    }]
                  }
                }
                """
            }

            static func makeMonthlyJson(vendorId: String, displayName: String) -> String {
                """
                {
                  "ok": true,
                  "report": {
                    "authorization_date": "2026-11-30",
                    "vendor": {"vendor_id": "\(vendorId)", "display_name": "\(displayName)"},
                    "filters": {"month": "2026-11", "project_id": null, "contract_type": "all"},
                    "totals": {
                      "sub_ledger_count": 1,
                      "balance_before_month_payable_minor": "0",
                      "balance_before_month_advance_minor": "0",
                      "opening_payable_in_month_minor": "0",
                      "opening_advance_in_month_minor": "0",
                      "opening_payable_minor": "0",
                      "opening_advance_minor": "0",
                      "obligations_in_month_minor": "1500000",
                      "paid_in_month_minor": "0",
                      "advanced_in_month_minor": "0",
                      "advance_offset_in_month_minor": "0",
                      "paid_and_advanced_in_month_minor": "0",
                      "closing_payable_minor": "1500000",
                      "closing_advance_minor": "0"
                    },
                    "rows": [],
                    "legacy_rows": []
                  }
                }
                """
            }

            func setNextOverviewOverride(statusCode: Int, body: String) {
                lock.lock()
                nextOverviewOverride = (statusCode, body)
                lock.unlock()
            }

            func setActiveVendor(id: String, name: String) {
                lock.lock()
                activeVendorId = id
                activeVendorName = name
                lock.unlock()
            }

            func consumeOverviewOverride() -> (statusCode: Int, body: String)? {
                lock.lock()
                defer { lock.unlock() }
                let value = nextOverviewOverride
                nextOverviewOverride = nil
                return value
            }

            func currentVendor() -> (id: String, name: String) {
                lock.lock()
                defer { lock.unlock() }
                return (activeVendorId, activeVendorName)
            }
        }

        let router = MockFinanceRouter()

        MockURLProtocol.resetRecordedUrls()
        defer {
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.pathDelaySec = [:]
            MockURLProtocol.resetRecordedUrls()
        }
        MockURLProtocol.requestHandler = { req in
            let url = req.url ?? URL(string: "https://bi.hrpartner.vn")!
            let path = url.path
            let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let vendor = router.currentVendor()

            if path == PartnerFinanceContract.overviewPath {
                if let override = router.consumeOverviewOverride() {
                    return Self.makeJsonResponse(req, statusCode: override.statusCode, json: override.body)
                }
                let projId = queryItems.first(where: { $0.name == "project_id" })?.value
                let payable = (projId == "proj-slow") ? "1110000" : ((projId == "proj-fast") ? "2220000" : "1500000")
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: MockFinanceRouter.makeOverviewJson(
                        vendorId: vendor.id,
                        displayName: vendor.name,
                        projectId: projId,
                        payableMinor: payable,
                        hasAnyLedger: true
                    )
                )
            }
            if path == PartnerFinanceContract.transactionsPath {
                return Self.makeJsonResponse(req, statusCode: 200, json: MockFinanceRouter.makeTransactionsJson(docNo: vendor.id))
            }
            if path == PartnerFinanceContract.monthlyPath {
                return Self.makeJsonResponse(req, statusCode: 200, json: MockFinanceRouter.makeMonthlyJson(vendorId: vendor.id, displayName: vendor.name))
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[],"groups":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "partner.finance.security")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel

        let vendorA = MiniBiUser(
            id: "partner-vendor-A",
            username: "vndA",
            fullName: "Vendor A",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VNDA",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let vendorB = MiniBiUser(
            id: "partner-vendor-B",
            username: "vndB",
            fullName: "Vendor B",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VNDB",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let ctvUser = MiniBiUser(
            id: "partner-ctv-1",
            username: "ctv001",
            fullName: "CTV 001",
            partnerAccount: PartnerAccount(
                partnerKind: "COLLABORATOR",
                partnerCode: "CTV001",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let hrpUser = MiniBiUser(
            id: "hrp-staff-1",
            username: "hrp.staff",
            fullName: "Nhân sự HRP",
            permissions: ["entry_read", "entry_own"],
            allowedWorkerTabs: ["managed"],
            partnerAccount: nil
        )

        // --- 1. Role gates: Unauthenticated guest, CTV, and HRP staff ---
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertFalse(vm.canAccessPartnerFinance)
        MockURLProtocol.resetRecordedUrls()
        await vm.loadPartnerFinanceOverview(force: true)
        await vm.loadPartnerFinanceTransactions(page: 1, force: true)
        await vm.loadPartnerFinanceMonthlyReport(force: true)
        XCTAssertTrue(
            MockURLProtocol.recordedUrls().filter { $0.contains("/api/partner/finance") }.isEmpty,
            "Unauthenticated guest must fire ZERO /api/partner/finance* requests"
        )

        vm.onAuthenticatedSessionEstablished(user: ctvUser)
        XCTAssertFalse(vm.canAccessPartnerFinance)
        MockURLProtocol.resetRecordedUrls()
        await vm.loadPartnerFinanceOverview(force: true)
        await vm.loadPartnerFinanceTransactions(page: 1, force: true)
        await vm.loadPartnerFinanceMonthlyReport(force: true)
        XCTAssertTrue(
            MockURLProtocol.recordedUrls().filter { $0.contains("/api/partner/finance") }.isEmpty,
            "CTV (COLLABORATOR) must fire ZERO /api/partner/finance* requests"
        )

        vm.onAuthenticatedSessionEstablished(user: hrpUser)
        XCTAssertFalse(vm.canAccessPartnerFinance)
        MockURLProtocol.resetRecordedUrls()
        await vm.loadPartnerFinanceOverview(force: true)
        await vm.loadPartnerFinanceTransactions(page: 1, force: true)
        await vm.loadPartnerFinanceMonthlyReport(force: true)
        XCTAssertTrue(
            MockURLProtocol.recordedUrls().filter { $0.contains("/api/partner/finance") }.isEmpty,
            "HRP staff must fire ZERO /api/partner/finance* requests"
        )

        // --- 2. 401 UNAUTHENTICATED wipes financial state, resets auth, sets expired-session message ---
        router.setActiveVendor(id: "vnd-A", name: "Vendor A")
        vm.onAuthenticatedSessionEstablished(user: vendorA)
        XCTAssertFalse(vm.isAuthenticated, "BREAKING #1: Partner session establishment must fail closed")
        vm.currentUser = vendorA
        vm.isAuthenticated = true
        XCTAssertTrue(vm.canAccessPartnerFinance)
        await vm.loadPartnerFinanceOverview(force: true)
        await vm.loadPartnerFinanceTransactions(page: 1, force: true)
        await vm.loadPartnerFinanceMonthlyReport(force: true)
        XCTAssertEqual(vm.partnerFinanceOverview?.vendor.vendorId, "vnd-A")
        XCTAssertNotNil(vm.partnerFinanceTransactionsPage)
        XCTAssertNotNil(vm.partnerFinanceMonthlyReport)
        XCTAssertFalse(vm.partnerFinanceAvailableProjects.isEmpty)

        router.setNextOverviewOverride(
            statusCode: 401,
            body: #"{"ok":false,"error":{"code":"UNAUTHENTICATED","message":"Session expired"}}"#
        )
        await vm.loadPartnerFinanceOverview(force: true)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertNil(vm.partnerFinanceOverview)
        XCTAssertNil(vm.partnerFinanceTransactionsPage)
        XCTAssertNil(vm.partnerFinanceMonthlyReport)
        XCTAssertTrue(vm.partnerFinanceAvailableProjects.isEmpty)
        XCTAssertEqual(vm.loginErrorMessage, "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.")

        // --- 3. 403 (PARTNER_FORBIDDEN / ACCOUNT_PENDING_ACTIVATION), 404 (NOT_FOUND), 503 (PARTNER_UNAVAILABLE) vs 200 Empty ---
        vm.currentUser = vendorA
        vm.isAuthenticated = true

        router.setNextOverviewOverride(
            statusCode: 403,
            body: #"{"ok":false,"error":{"code":"PARTNER_FORBIDDEN","message":"Forbidden"}}"#
        )
        await vm.loadPartnerFinanceOverview(force: true)
        XCTAssertTrue(vm.isAuthenticated)
        XCTAssertNotNil(vm.partnerFinanceOverviewError)
        XCTAssertEqual(vm.partnerFinanceOverviewErrorKind, .forbidden)
        XCTAssertNil(vm.partnerFinanceOverview)

        router.setNextOverviewOverride(
            statusCode: 403,
            body: #"{"ok":false,"error":{"code":"ACCOUNT_PENDING_ACTIVATION","message":"Pending"}}"#
        )
        await vm.loadPartnerFinanceOverview(force: true)
        XCTAssertNotNil(vm.partnerFinanceOverviewError)
        XCTAssertEqual(vm.partnerFinanceOverviewErrorKind, .forbidden)
        XCTAssertTrue(vm.partnerFinanceOverviewError?.contains("chờ kích hoạt") == true)

        router.setNextOverviewOverride(
            statusCode: 404,
            body: #"{"ok":false,"error":{"code":"NOT_FOUND","message":"Not found"}}"#
        )
        await vm.loadPartnerFinanceOverview(force: true)
        XCTAssertNotNil(vm.partnerFinanceOverviewError)
        XCTAssertEqual(vm.partnerFinanceOverviewErrorKind, .notFound)

        router.setNextOverviewOverride(
            statusCode: 503,
            body: #"{"ok":false,"error":{"code":"PARTNER_UNAVAILABLE","message":"Temporarily unavailable"}}"#
        )
        await vm.loadPartnerFinanceOverview(force: true)
        XCTAssertNotNil(vm.partnerFinanceOverviewError)
        XCTAssertEqual(vm.partnerFinanceOverviewErrorKind, .unavailable)

        // 200 Empty state (distinct from every error state)
        router.setNextOverviewOverride(
            statusCode: 200,
            body: MockFinanceRouter.makeOverviewJson(vendorId: "vnd-A", displayName: "Vendor A", payableMinor: "0", hasAnyLedger: false)
        )
        await vm.loadPartnerFinanceOverview(force: true)
        XCTAssertNil(vm.partnerFinanceOverviewError)
        XCTAssertNil(vm.partnerFinanceOverviewErrorKind)
        XCTAssertEqual(vm.partnerFinanceOverview?.summary.hasAnyLedger, false)
        XCTAssertTrue(vm.hasLoadedPartnerFinanceOverview)

        // --- 4. Stale response cancellation / discard ---
        // 4a: Slow filter A vs fast filter B -> late A response MUST NEVER overwrite B
        MockURLProtocol.pathDelaySec = ["project_id=proj-slow": 0.25]
        let slowFilterTask = Task { @MainActor in
            await vm.setPartnerFinanceProjectFilter("proj-slow")
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        await vm.setPartnerFinanceProjectFilter("proj-fast")
        XCTAssertEqual(vm.partnerFinanceOverview?.filters.projectId, "proj-fast")
        XCTAssertEqual(vm.partnerFinanceOverview?.summary.payableMinor, "2220000")

        await slowFilterTask.value
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(vm.partnerFinanceOverview?.filters.projectId, "proj-fast")
        XCTAssertEqual(vm.partnerFinanceOverview?.summary.payableMinor, "2220000")

        // 4b: Slow filter request in flight when logout occurs -> late response MUST NEVER repopulate state
        let slowBeforeLogoutTask = Task { @MainActor in
            await vm.setPartnerFinanceProjectFilter("proj-slow")
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        await vm.performLogout()
        await slowBeforeLogoutTask.value
        try await Task.sleep(nanoseconds: 300_000_000)
        MockURLProtocol.pathDelaySec = [:]
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertNil(vm.partnerFinanceOverview)
        XCTAssertTrue(vm.partnerFinanceAvailableProjects.isEmpty)

        // --- 5. Vendor A -> Vendor B isolation & logout cleanup ---
        router.setActiveVendor(id: "vnd-A", name: "Vendor A")
        vm.currentUser = vendorA
        vm.isAuthenticated = true
        await vm.loadPartnerFinanceOverview(force: true)
        await vm.loadPartnerFinanceTransactions(page: 1, force: true)
        await vm.loadPartnerFinanceMonthlyReport(force: true)
        XCTAssertEqual(vm.partnerFinanceOverview?.vendor.vendorId, "vnd-A")
        XCTAssertEqual(vm.partnerFinanceTransactionsPage?.items.first?.documentNo, "vnd-A")
        XCTAssertEqual(vm.partnerFinanceMonthlyReport?.vendor.vendorId, "vnd-A")
        XCTAssertFalse(vm.partnerFinanceAvailableProjects.isEmpty)

        // Switching to Vendor B via onAuthenticatedSessionEstablished fails closed and immediately wipes ALL Vendor A financial models
        router.setActiveVendor(id: "vnd-B", name: "Vendor B")
        vm.onAuthenticatedSessionEstablished(user: vendorB)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.partnerFinanceOverview)
        XCTAssertNil(vm.partnerFinanceTransactionsPage)
        XCTAssertNil(vm.partnerFinanceMonthlyReport)
        XCTAssertTrue(vm.partnerFinanceAvailableProjects.isEmpty)
        XCTAssertFalse(vm.hasLoadedPartnerFinanceOverview)
        XCTAssertFalse(vm.hasLoadedPartnerFinanceTransactions)
        XCTAssertFalse(vm.hasLoadedPartnerFinanceMonthly)

        // Load Vendor B, then performLogout() wipes ALL Vendor B financial models cleanly
        vm.currentUser = vendorB
        vm.isAuthenticated = true
        await vm.loadPartnerFinanceOverview(force: true)
        XCTAssertEqual(vm.partnerFinanceOverview?.vendor.vendorId, "vnd-B")
        await vm.performLogout()
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.partnerFinanceOverview)
        XCTAssertNil(vm.partnerFinanceTransactionsPage)
        XCTAssertNil(vm.partnerFinanceMonthlyReport)
        XCTAssertTrue(vm.partnerFinanceAvailableProjects.isEmpty)
        XCTAssertNil(vm.partnerFinanceProjectId)
        XCTAssertEqual(vm.partnerFinanceContractType, .all)
        XCTAssertEqual(vm.partnerFinanceTransactionPage, 1)
    }

    @MainActor
    func testSavedLoginAccountsSeparatedBetweenHrpAndPartner() async throws {
        // 1. BREAKING #1 (v1.1.7): HRP bucket preserves up to 5 accounts; Partner saves are refused and .partner bucket is always empty
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.savedsep.\(UUID().uuidString)")
        let repo = MiniBiRepository(httpClient: makeMockHttpClient(), keychain: keychain)

        for idx in 1...6 {
            repo.saveLoginAccount(
                identifier: "shared_0\(idx)",
                password: "hrp_pass_\(idx)",
                displayName: "HRP User \(idx)",
                role: "Nhân sự",
                accountKind: .hrp
            )
            repo.saveLoginAccount(
                identifier: "shared_0\(idx)",
                password: "vnd_pass_\(idx)",
                displayName: "Vendor \(idx)",
                role: "Vendor",
                accountKind: .partner
            )
        }

        let hrpAccounts = repo.getSavedLoginAccounts(accountKind: .hrp)
        let partnerAccounts = repo.getSavedLoginAccounts(accountKind: .partner)
        XCTAssertEqual(hrpAccounts.count, 5)
        XCTAssertTrue(partnerAccounts.isEmpty, "Partner accounts must never be saved or returned after v1.1.7 closure")
        XCTAssertTrue(hrpAccounts.allSatisfy { $0.accountKind == .hrp && $0.password.hasPrefix("hrp_pass_") })
        XCTAssertFalse(hrpAccounts.contains { $0.identifier == "shared_01" })

        // Deleting from .partner does not affect HRP accounts
        repo.removeSavedLoginAccount(identifier: "shared_06", accountKind: .partner)
        XCTAssertTrue(repo.getSavedLoginAccounts(accountKind: .partner).isEmpty)
        XCTAssertEqual(repo.getSavedLoginAccounts(accountKind: .hrp).count, 5)
        XCTAssertTrue(repo.getSavedLoginAccounts(accountKind: .hrp).contains { $0.identifier == "shared_06" })

        let hrpSameId = try XCTUnwrap(repo.getSavedLoginAccounts(accountKind: .hrp).first(where: { $0.identifier == "shared_05" }))
        XCTAssertEqual(hrpSameId.id, "hrp::shared_05")

        // 2. Legacy Partner entries (Vendor/CTV/accountType:"PARTNER" + saved_partner_login_accounts_v1) are filtered out & purged
        let legacyKeychain = KeychainStore(serviceName: "com.aistudio.minibi.legacysep.\(UUID().uuidString)")
        let legacyPayload: [[String: Any]] = [
            ["identifier": "vnd_legacy", "password": "p1", "displayName": "Vendor Cũ", "role": "Vendor", "updatedAtEpochMs": 300],
            ["identifier": "ctv_legacy", "password": "p2", "displayName": "CTV Cũ", "role": "CTV", "updatedAtEpochMs": 200],
            ["identifier": "partner_typed", "password": "p3", "displayName": "Partner Typed", "role": "Nhân sự", "accountType": "PARTNER", "updatedAtEpochMs": 150],
            ["identifier": "hrp_explicit", "password": "p4", "displayName": "HRP Chính", "role": "Nhân sự", "updatedAtEpochMs": 100, "accountKind": "hrp"]
        ]
        legacyKeychain.setData(try JSONSerialization.data(withJSONObject: legacyPayload), forKey: "saved_login_accounts_v1")
        let legacyPartnerBucket: [[String: Any]] = [
            ["identifier": "vnd_bucket", "password": "p9", "displayName": "Vendor Bucket", "role": "Vendor", "accountKind": "partner", "updatedAtEpochMs": 400]
        ]
        legacyKeychain.setData(try JSONSerialization.data(withJSONObject: legacyPartnerBucket), forKey: "saved_partner_login_accounts_v1")
        let legacyRepo = MiniBiRepository(httpClient: makeMockHttpClient(), keychain: legacyKeychain)

        XCTAssertTrue(legacyRepo.getSavedLoginAccounts(accountKind: .partner).isEmpty)
        let remainingHrp = legacyRepo.getSavedLoginAccounts(accountKind: .hrp)
        XCTAssertEqual(remainingHrp.map(\.identifier), ["hrp_explicit"])
        XCTAssertNil(legacyKeychain.getData(forKey: "saved_partner_login_accounts_v1"), "Legacy partner Keychain bucket must be purged")

        // Attempting to save a .partner account with the same identifier must NOT overwrite or touch hrp_explicit
        legacyRepo.saveLoginAccount(
            identifier: "hrp_explicit",
            password: "p4_partner",
            displayName: "Vendor Same Code",
            role: "Vendor",
            accountKind: .partner
        )
        let postRefusalHrp = legacyRepo.getSavedLoginAccounts(accountKind: .hrp)
        XCTAssertEqual(postRefusalHrp.map(\.identifier), ["hrp_explicit"])
        XCTAssertEqual(postRefusalHrp.first?.password, "p4")

        // 3. ViewModel end-to-end: Login always sends login_mode:"hrp", rejects partner actors fail-closed, blocks saved .partner quick-login
        var capturedLoginBodies: [[String: Any]] = []
        var forcePartnerActorOnNextLogin = false
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/auth/login" {
                var parsedBody: [String: Any] = [:]
                if let data = req.httpBody,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    parsedBody = json
                    capturedLoginBodies.append(json)
                }
                let email = (parsedBody["email"] as? String) ?? ""
                if forcePartnerActorOnNextLogin {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {"ok":true,"actor":{"app_user_id":"partner-\(email)","username":"\(email)","display_name":"Đối tác \(email)","partner_account":{"partner_kind":"VENDOR","partner_code":"\(email)","account_state":"ACTIVE","must_change_password":false}}}
                        """
                    )
                } else {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {"ok":true,"actor":{"app_user_id":"hrp-\(email)","username":"\(email)","display_name":"Nhân viên \(email)","role":"USER","role_label":"Nhân sự","permissions":["entry_create","attendance_read"],"allowed_worker_tabs":["managed"]}}
                        """
                    )
                }
            }
            if path == "/api/auth/logout" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "saved.login.sep", useMockPublicJobsService: true)
        defer {
            ctx.cleanup()
            MockURLProtocol.resetRecordedUrls()
        }
        let vm = ctx.viewModel

        XCTAssertEqual(LoginAccountType.allCases, [.hrp])
        XCTAssertEqual(LoginAccountType.hrp.savedAccountKind, .hrp)

        // Login HRP -> sends login_mode:"hrp" and stores in HRP bucket
        vm.rememberLoginChecked = true
        vm.loginIdentifierInput = "hrp.user01"
        vm.loginPasswordInput = "hrpSecret1"
        await vm.performLogin()
        XCTAssertTrue(vm.isAuthenticated)
        XCTAssertEqual(vm.savedAccounts(for: .hrp).map(\.identifier), ["hrp.user01"])
        XCTAssertTrue(vm.savedAccounts(for: .partner).isEmpty)
        XCTAssertEqual(capturedLoginBodies.last?["login_mode"] as? String, "hrp")

        await vm.performLogout()
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.pendingLoginMode)
        XCTAssertEqual(vm.loginIdentifierInput, "hrp.user01")

        // Server returning partner_account during login -> fail-closed, NOT saved, AUTH_LOGIN_MODE_MISMATCH
        forcePartnerActorOnNextLogin = true
        vm.loginIdentifierInput = "VND001"
        vm.loginPasswordInput = "vndSecret1"
        await vm.performLogin()
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertEqual(capturedLoginBodies.last?["login_mode"] as? String, "hrp")
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])
        XCTAssertTrue(vm.savedAccounts(for: .partner).isEmpty)
        XCTAssertEqual(vm.savedAccounts(for: .hrp).map(\.identifier), ["hrp.user01"])
        forcePartnerActorOnNextLogin = false

        // Quick-login using saved HRP account -> sends login_mode:"hrp" and succeeds
        let savedHrp = try XCTUnwrap(vm.savedAccounts(for: .hrp).first)
        await vm.quickLoginWithSavedAccount(savedHrp)
        XCTAssertTrue(vm.isAuthenticated)
        XCTAssertFalse(vm.currentUser?.isPartner ?? true)
        XCTAssertEqual(capturedLoginBodies.last?["login_mode"] as? String, "hrp")
        await vm.performLogout()

        // Quick-login with a legacy .partner account -> refused client-side with 0 login requests
        let loginCountBefore = capturedLoginBodies.count
        let legacyPartnerSaved = SavedLoginAccount(
            identifier: "VND001",
            password: "vndSecret1",
            displayName: "Vendor Cũ",
            role: "Vendor",
            updatedAtEpochMs: 123,
            accountKind: .partner
        )
        await vm.quickLoginWithSavedAccount(legacyPartnerSaved)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertEqual(capturedLoginBodies.count, loginCountBefore)
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])
        XCTAssertEqual(vm.savedAccounts(for: .hrp).map(\.identifier), ["hrp.user01"])
    }

    // MARK: - Batch 2 Dashboard Overview Performance & Unified Overview Seam Tests

    @MainActor
    func testDashboardOverviewLazyTeamReportAndTwoPhasePeriodLoad() async throws {
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.pathDelaySec = [
            "/api/reporting/team-report": 0.12
        ]
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let query = url.query ?? ""
            if path == "/api/reporting/overview" {
                return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false,"error":"NOT_FOUND"}"#)
            }
            if path == "/api/reporting/workforce-deep" {
                let isFiltered = query.contains("from=")
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "workforce": {
                        "as_of_date": "2026-12-02",
                        "snapshot": {
                          "eligible_episode_total": 200,
                          "on_count": 150,
                          "off_count": 30,
                          "unconfirmed_count": 20
                        },
                        "balance": {
                          "applicable": \(isFiltered ? "true" : "false"),
                          "new_episodes_in_period": {"total": 25},
                          "by_status": {
                            "on": {"total_inflow_count": 20, "net_change": 15},
                            "off": {"total_inflow_count": 5},
                            "unconfirmed": {"total_inflow_count": 0}
                          }
                        },
                        "dimensions": {
                          "by_team": {
                            "buckets": [
                              {"key": "team_1", "display": "Nhóm Tuyển dụng 1", "eligible_episode_count": 120, "on_count": 90, "off_count": 20, "unconfirmed_count": 10}
                            ]
                          },
                          "by_project": {
                            "buckets": [
                              {"key": "proj_1", "display": "Dự án A", "eligible_episode_count": 200, "on_count": 150, "off_count": 30, "unconfirmed_count": 20}
                            ]
                          }
                        }
                      }
                    }
                    """
                )
            }
            if path == "/api/admin/catalog/teams" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"items":[{"team_id":"team_1","team_code":"TEAM1","display_name":"Nhóm Tuyển dụng 1"}]}"#
                )
            }
            if path == "/api/reporting/team-report" {
                let queryStr = url.query ?? ""
                if queryStr.contains("bucket_key=unknown") {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "bucket": {"key": "unknown", "display": "Chưa gán nhóm"},
                          "report": {"recruitedTotal": 0, "byDate": {}},
                          "detail": {"rows": [], "has_more": false}
                        }
                        """
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "bucket": {"key": "team:TEAM1", "display": "Nhóm Tuyển dụng 1"},
                      "report": {
                        "recruitedTotal": 25,
                        "byDate": {"2026-12-01": 15, "2026-12-02": 10},
                        "byProject": [{"key": "proj_1", "display": "Dự án A", "recruitedCount": 25}],
                        "byRecruiter": [{"key": "rec_1", "display": "Tuyển A", "recruitedCount": 25}],
                        "byProvider": [{"key": "hrp_ctv", "display": "CTV", "recruitedCount": 25}]
                      },
                      "detail": {"rows": [], "has_more": false}
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }
        defer {
            MockURLProtocol.pathDelaySec = [:]
            MockURLProtocol.resetRecordedUrls()
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "dash.perf.lazy")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "admin-perf-1",
            username: "admin.perf",
            fullName: "Admin Perf",
            permissions: ["entry_admin", "team_master_manage"],
            allowedWorkerTabs: ["all"],
            scopes: [ActorScopeGrant(kind: "all", reference: nil)]
        )
        vm.isAuthenticated = true
        vm.selectedDashboardSubTab = .overview
        vm.applyDatePreset(.all, reload: false)

        // 1. Opening `.overview` fetches ONLY overview probe (404) + workforce-deep; NEVER eagerly fetches team-report or catalog/teams
        await vm.loadDashboardData(force: true)
        XCTAssertFalse(vm.isLoadingDashboard)
        XCTAssertTrue(vm.hasLoadedDashboardInSession)
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 200)
        XCTAssertNil(vm.selectedTeamReport, "team-report must NOT be eagerly loaded while user is on .overview")

        let urlsAfterOverview = MockURLProtocol.recordedUrls()
        XCTAssertFalse(urlsAfterOverview.contains(where: { $0.contains("/api/reporting/team-report") }))
        XCTAssertFalse(urlsAfterOverview.contains(where: { $0.contains("/api/admin/catalog/teams") }))
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.source, "workforce_deep")
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.secondaryWaitMs, 0)

        // 2. Switching to `.teamReport` lazy-loads team-report + catalog/teams and updates secondary timing
        vm.selectDashboardSubTab(.teamReport)
        await vm.ensureSelectedTeamReportLoaded()
        XCTAssertEqual(vm.selectedTeamReport?.totalRecruited, 25)
        XCTAssertGreaterThan(vm.lastDashboardPerfMeasurement?.secondaryWaitMs ?? 0, 0)
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/reporting/team-report") }))
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/admin/catalog/teams") }))

        // 3. Filtering period while back on `.overview`: Phase 1 finishes with balance KPIs (25) IMMEDIATELY before Phase 2 finishes
        MockURLProtocol.resetRecordedUrls()
        vm.selectDashboardSubTab(.overview)
        vm.filterStartDate = "2026-12-01"
        vm.filterEndDate = "2026-12-02"
        await vm.loadDashboardData(force: true)
        XCTAssertFalse(vm.isLoadingDashboard)
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 25)
        XCTAssertEqual(vm.generalOverviewSnapshot?.workingCount, 20)
        XCTAssertEqual(vm.generalOverviewSnapshot?.leftCount, 5)

        await vm.awaitDashboardSecondaryTasksForTesting()
        XCTAssertEqual(vm.generalOverviewSnapshot?.activeHiringDays, 2)
        XCTAssertEqual(vm.generalOverviewSnapshot?.peakDailyCount, 15)
        XCTAssertEqual(vm.generalOverviewSnapshot?.byProvider.first?.display, "CTV")
    }

    @MainActor
    func testScopedDashboardInMemoryCacheEntryIdDedupeAndSessionWipe() async throws {
        var fetchWorkersCalls = 0
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            if path == "/api/reporting/overview" {
                return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false,"error":"NOT_FOUND"}"#)
            }
            if path == "/api/direct-entry/workers" {
                fetchWorkersCalls += 1
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
                df.dateFormat = "yyyy-MM-dd"
                let todayIso = df.string(from: Date())
                // Deliberately two distinct workers (`entry-1`, `entry-2`) sharing the same fallback `ma_nld` ("SHARED_CODE"),
                // plus `hrp_ctv` provider_type to verify entry_id dedupe and CTV classification.
                let body = """
                {
                  "ok": true,
                  "items": [
                    {
                      "entry_id": "entry-uuid-1",
                      "ma_nld": "SHARED_CODE",
                      "ho_ten": "CTV Worker",
                      "du_an": "Dự án Alpha",
                      "nguoi_tuyen": "Leader A",
                      "ngay_vao_lam": "\(todayIso)",
                      "employment_status_code": "ON",
                      "nganh_nghe": "Thời vụ",
                      "provider_type": "hrp_ctv",
                      "collaborator_id": "ctv-001",
                      "team_id": "team_1",
                      "team_display": "Nhóm 1"
                    },
                    {
                      "entry_id": "entry-uuid-2",
                      "ma_nld": "SHARED_CODE",
                      "ho_ten": "Old Direct Worker",
                      "du_an": "Dự án Alpha",
                      "nguoi_tuyen": "Leader A",
                      "ngay_vao_lam": "2020-01-10",
                      "employment_status_code": "OFF",
                      "nganh_nghe": "Chính thức",
                      "provider_type": "hrp_direct",
                      "team_id": "team_1",
                      "team_display": "Nhóm 1"
                    }
                  ],
                  "total": 2,
                  "page": 1,
                  "total_pages": 1,
                  "has_more": false
                }
                """
                return Self.makeJsonResponse(req, statusCode: 200, json: body)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }
        defer { MockURLProtocol.resetRecordedUrls() }

        let ctx = makeIsolatedAppContext(scopePrefix: "dash.perf.scoped")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "scoped-perf-1",
            username: "leader.scoped",
            fullName: "Leader Scoped",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["team", "recruited"],
            scopes: [
                ActorScopeGrant(kind: "team", reference: "team_1"),
                ActorScopeGrant(kind: "recruited", reference: nil)
            ]
        )
        vm.isAuthenticated = true
        vm.applyDatePreset(.all, reload: false)

        // 1. Initial load: dedupes strictly by explicit `entry_id` (both workers kept despite shared ma_nld) + separates CTV
        await vm.loadDashboardData(force: true)
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 2)
        XCTAssertEqual(vm.generalOverviewSnapshot?.byProvider.map(\.display).sorted(), ["CTV", "Nội bộ HRP"])
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.source, "scoped_workers")
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.pagesLoaded, 2)
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.hitPageCap, false)
        let networkCallsAfterFirstLoad = fetchWorkersCalls
        XCTAssertEqual(networkCallsAfterFirstLoad, 2) // 1 page for team + 1 page for recruited

        // 2. Switching date preset `.thisMonth` MUST hit in-memory cache: ZERO HTTP requests!
        MockURLProtocol.resetRecordedUrls()
        vm.applyDatePreset(.thisMonth, reload: false)
        await vm.loadDashboardData(force: true, invalidateScopedCache: false)
        XCTAssertEqual(fetchWorkersCalls, networkCallsAfterFirstLoad, "Preset change must use in-memory cache with 0 fetchWorkers calls")
        XCTAssertTrue(MockURLProtocol.recordedUrls().isEmpty, "Overview probe must also be skipped when host marked unavailable")
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 1)
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.source, "scoped_cache")
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.httpRequestCount, 0)

        // 3. Logout wipes in-memory cache completely; logging back in re-fetches from server
        await vm.performLogout()
        XCTAssertNil(vm.lastDashboardPerfMeasurement)
        vm.onAuthenticatedSessionEstablished(user: MiniBiUser(
            id: "scoped-perf-1",
            username: "leader.scoped",
            fullName: "Leader Scoped",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["team", "recruited"],
            scopes: [
                ActorScopeGrant(kind: "team", reference: "team_1"),
                ActorScopeGrant(kind: "recruited", reference: nil)
            ]
        ))
        await vm.loadDashboardData(force: true)
        XCTAssertGreaterThan(fetchWorkersCalls, networkCallsAfterFirstLoad)
    }

    @MainActor
    func testReportingOverviewApiContractEmptyStateForbidden403AndFallback404() async throws {
        var scenario = "valid"
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/reporting/overview" {
                switch scenario {
                case "valid":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "data": {
                            "meta": {
                              "as_of_date": "2026-11-25",
                              "from_date": "2026-11-01",
                              "to_date": "2026-11-25",
                              "is_period_filtered": true,
                              "provider": "all",
                              "audience_kind": "team",
                              "granted_scopes": ["team", "managed", "recruited"]
                            },
                            "kpi": {
                              "hired_in_period_count": 20,
                              "scope_counts": {
                                "all": null,
                                "team": 14,
                                "managed": 10,
                                "recruited": 8
                              },
                              "eligible_episode_total": 48,
                              "working_count": 36,
                              "waiting_count": 4,
                              "left_count": 8,
                              "unknown_count": 0,
                              "future_episode_count": 2,
                              "working_rate_pct": 75.0,
                              "retention_7d": {
                                "checkpoint_days": 7,
                                "cohort_episode_total": 42,
                                "matured_count": 35,
                                "immature_count": 7,
                                "retained_count": 28,
                                "exited_count": 7,
                                "rate_pct": 80.0
                              }
                            },
                            "period_balance": {
                              "applicable": true,
                              "reason": null,
                              "from_date": "2026-11-01",
                              "to_date": "2026-11-25",
                              "opening_as_of_date": "2026-10-31",
                              "closing_as_of_date": "2026-11-25",
                              "opening_eligible_total": 28,
                              "new_episode_total": 20,
                              "transition_inflow_total": 6,
                              "transition_outflow_total": 6,
                              "net_eligible_change": 20,
                              "closing_eligible_total": 48,
                              "by_status": {
                                "on": {
                                  "opening_count": 22,
                                  "new_episode_inflow_count": 14,
                                  "transition_inflow_count": 3,
                                  "outflow_count": 3,
                                  "net_change": 14,
                                  "closing_count": 36
                                },
                                "unconfirmed": {
                                  "opening_count": 1,
                                  "new_episode_inflow_count": 6,
                                  "transition_inflow_count": 0,
                                  "outflow_count": 3,
                                  "net_change": 3,
                                  "closing_count": 4
                                },
                                "off": {
                                  "opening_count": 5,
                                  "new_episode_inflow_count": 0,
                                  "transition_inflow_count": 3,
                                  "outflow_count": 0,
                                  "net_change": 3,
                                  "closing_count": 8
                                },
                                "unknown": {
                                  "opening_count": 0,
                                  "new_episode_inflow_count": 0,
                                  "transition_inflow_count": 0,
                                  "outflow_count": 0,
                                  "net_change": 0,
                                  "closing_count": 0
                                }
                              }
                            },
                            "hiring_pace": {
                              "total_hired": 20,
                              "period_days": 25,
                              "active_days_count": 4,
                              "avg_daily_count": 0.8,
                              "peak_daily_count": 7,
                              "peak_date": "2026-11-08",
                              "daily_series": [
                                { "date": "2026-11-03", "count": 4 },
                                { "date": "2026-11-08", "count": 7 },
                                { "date": "2026-11-15", "count": 5 },
                                { "date": "2026-11-21", "count": 4 }
                              ]
                            },
                            "breakdowns": {
                              "by_channel": [
                                { "key": "hrp_direct", "display": "HRP Trực tiếp", "count": 10, "share_pct": 50.0 },
                                { "key": "hrp_ctv", "display": "HRP CTV", "count": 6, "share_pct": 30.0 },
                                { "key": "vendor", "display": "Vendor", "count": 4, "share_pct": 20.0 }
                              ],
                              "by_project": [
                                { "project_id": "PRJ_ALPHA", "key": "prj_alpha", "display": "Dự án Alpha", "count": 12, "share_pct": 60.0 },
                                { "project_id": "PRJ_BETA", "key": "prj_beta", "display": "Dự án Beta", "count": 8, "share_pct": 40.0 }
                              ],
                              "by_team": [
                                {
                                  "team_id": "10000000-0000-4000-8000-000000000011",
                                  "key": "team_tuyen_dung_1",
                                  "display": "Nhóm Tuyển dụng 1",
                                  "active": true,
                                  "count": 14,
                                  "share_pct": 70.0
                                },
                                {
                                  "team_id": null,
                                  "key": "unknown",
                                  "display": "Chưa phân nhóm / Không xác định",
                                  "active": null,
                                  "count": 6,
                                  "share_pct": 30.0
                                }
                              ],
                              "by_recruiter": [
                                {
                                  "recruiter_id": "20000000-0000-4000-8000-000000000021",
                                  "key": "nguyen_van_a",
                                  "display": "Nguyễn Văn A",
                                  "count": 12,
                                  "share_pct": 60.0
                                },
                                {
                                  "recruiter_id": "20000000-0000-4000-8000-000000000022",
                                  "key": "tran_thi_b",
                                  "display": "Trần Thị B",
                                  "count": 8,
                                  "share_pct": 40.0
                                }
                              ],
                              "by_employment": [
                                { "key": "thời vụ", "display": "Thời vụ", "count": 14, "share_pct": 70.0 },
                                { "key": "chính thức", "display": "Chính thức", "count": 6, "share_pct": 30.0 }
                              ]
                            }
                          }
                        }
                        """
                    )
                case "all_time_ungranted_fallback":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "data": {
                            "meta": {
                              "as_of_date": "2026-11-25",
                              "from_date": null,
                              "to_date": null,
                              "is_period_filtered": false,
                              "provider": "all",
                              "audience_kind": "own",
                              "granted_scopes": ["recruited"]
                            },
                            "kpi": {
                              "hired_in_period_count": 12,
                              "scope_counts": {
                                "all": null,
                                "team": null,
                                "managed": null,
                                "recruited": 12
                              },
                              "eligible_episode_total": 12,
                              "working_count": 10,
                              "waiting_count": 1,
                              "left_count": 1,
                              "working_rate_pct": 83.3,
                              "retention_7d": {
                                "checkpoint_days": 7,
                                "cohort_episode_total": 10,
                                "matured_count": 0,
                                "immature_count": 10,
                                "retained_count": 0,
                                "exited_count": 0,
                                "rate_pct": null
                              }
                            },
                            "period_balance": {
                              "applicable": false,
                              "reason": "all_time",
                              "from_date": null,
                              "to_date": null
                            },
                            "hiring_pace": {
                              "total_hired": 12,
                              "period_days": null,
                              "active_days_count": 2,
                              "avg_daily_count": null,
                              "peak_daily_count": 8,
                              "peak_date": "2026-11-10",
                              "daily_series": []
                            },
                            "breakdowns": {
                              "by_channel": [],
                              "by_project": [
                                {"project_id": "UNKNOWN", "key": "unknown", "display": "Chưa phân dự án", "count": 10, "share_pct": 83.3},
                                {"project_id": "P2", "key": "p2", "display": "Dự án 2", "count": 2, "share_pct": 16.7}
                              ],
                              "by_team": [],
                              "by_recruiter": [],
                              "by_employment": []
                            }
                          }
                        }
                        """
                    )
                case "empty":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "data": {
                            "meta": {
                              "as_of_date": "2026-11-25",
                              "from_date": null,
                              "to_date": null,
                              "is_period_filtered": false,
                              "provider": "all",
                              "audience_kind": "own",
                              "granted_scopes": ["recruited"]
                            },
                            "kpi": {
                              "hired_in_period_count": 0,
                              "scope_counts": {
                                "all": null,
                                "team": null,
                                "managed": null,
                                "recruited": 0
                              },
                              "eligible_episode_total": 0,
                              "working_count": 0,
                              "waiting_count": 0,
                              "left_count": 0,
                              "working_rate_pct": null,
                              "retention_7d": {
                                "checkpoint_days": 7,
                                "cohort_episode_total": 0,
                                "matured_count": 0,
                                "immature_count": 0,
                                "retained_count": 0,
                                "exited_count": 0,
                                "rate_pct": null
                              }
                            },
                            "period_balance": {
                              "applicable": false,
                              "reason": "all_time",
                              "from_date": null,
                              "to_date": null
                            },
                            "hiring_pace": {
                              "total_hired": 0,
                              "period_days": null,
                              "active_days_count": 0,
                              "avg_daily_count": null,
                              "peak_daily_count": 0,
                              "peak_date": null,
                              "daily_series": []
                            },
                            "breakdowns": {
                              "by_channel": [],
                              "by_project": [],
                              "by_team": [],
                              "by_recruiter": [],
                              "by_employment": []
                            }
                          }
                        }
                        """
                    )
                case "forbidden":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 403,
                        json: #"{"ok":false,"code":"REPORTING_OVERVIEW_DENIED","error":"Quyền báo cáo đã bị thu hồi"}"#
                    )
                default:
                    return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false,"error":"NOT_FOUND"}"#)
                }
            }
            if path == "/api/direct-entry/workers" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[],"total":0,"has_more":false}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }
        defer { MockURLProtocol.resetRecordedUrls() }

        let ctx = makeIsolatedAppContext(scopePrefix: "dash.perf.overview.seam")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "overview-user-1",
            username: "leader.overview",
            fullName: "Leader Overview",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["team", "managed", "recruited"],
            scopes: [ActorScopeGrant(kind: "team", reference: "team_1")]
        )
        vm.isAuthenticated = true

        // 1. Verbatim BI PR #72 fixture (period filtered)
        scenario = "valid"
        vm.filterStartDate = "2026-11-01"
        vm.filterEndDate = "2026-11-25"
        await vm.loadDashboardData(force: true, invalidateScopedCache: true)
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.source, "overview_api")
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.httpRequestCount, 1)
        XCTAssertEqual(vm.generalOverviewSnapshot?.asOfDate, "2026-11-25")
        XCTAssertEqual(vm.generalOverviewSnapshot?.periodFromDate, "2026-11-01")
        XCTAssertEqual(vm.generalOverviewSnapshot?.periodToDate, "2026-11-25")
        XCTAssertEqual(vm.generalOverviewSnapshot?.isPeriodFiltered, true)
        XCTAssertEqual(vm.generalOverviewSnapshot?.providerFilter, "all")
        XCTAssertEqual(vm.generalOverviewSnapshot?.audienceKind, "team")
        XCTAssertEqual(vm.generalOverviewSnapshot?.allowedScopes, ["team", "managed", "recruited"])
        XCTAssertNil(vm.generalOverviewSnapshot?.dedupeKey)
        XCTAssertTrue(vm.canViewTeamReport)

        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 48)
        XCTAssertEqual(vm.generalOverviewSnapshot?.hiredInPeriodCount, 20)
        XCTAssertEqual(vm.generalOverviewSnapshot?.workingCount, 36)
        XCTAssertEqual(vm.generalOverviewSnapshot?.waitingCount, 4)
        XCTAssertEqual(vm.generalOverviewSnapshot?.leftCount, 8)
        XCTAssertEqual(vm.generalOverviewSnapshot?.workingRatePct, 75.0)
        XCTAssertEqual(vm.generalOverviewSnapshot?.retention7dPct, 80.0)
        XCTAssertNil(vm.generalOverviewSnapshot?.allScopeTotal)
        XCTAssertEqual(vm.generalOverviewSnapshot?.teamTotal, 14)
        XCTAssertEqual(vm.generalOverviewSnapshot?.managedTotal, 10)
        XCTAssertEqual(vm.generalOverviewSnapshot?.recruitedTotal, 8)

        XCTAssertEqual(vm.generalOverviewSnapshot?.periodNewEpisodes, 20)
        XCTAssertEqual(vm.generalOverviewSnapshot?.periodOnInflow, 17)
        XCTAssertEqual(vm.generalOverviewSnapshot?.periodOffInflow, 3)
        XCTAssertEqual(vm.generalOverviewSnapshot?.periodNetOnChange, 14)
        XCTAssertEqual(vm.generalOverviewSnapshot?.closingTotalProfiles, 48)
        XCTAssertEqual(vm.generalOverviewSnapshot?.closingWorkingCount, 36)
        XCTAssertEqual(vm.generalOverviewSnapshot?.closingWaitingCount, 4)
        XCTAssertEqual(vm.generalOverviewSnapshot?.closingLeftCount, 8)

        XCTAssertEqual(vm.generalOverviewSnapshot?.activeHiringDays, 4)
        XCTAssertEqual(vm.generalOverviewSnapshot?.avgPerActiveDay, 0.8)
        XCTAssertEqual(vm.generalOverviewSnapshot?.peakDailyCount, 7)
        XCTAssertEqual(vm.generalOverviewSnapshot?.peakDateIso, "2026-11-08")

        XCTAssertEqual(vm.generalOverviewSnapshot?.byProvider.map(\.key), ["hrp_direct", "hrp_ctv", "vendor"])
        XCTAssertEqual(vm.generalOverviewSnapshot?.byProvider.map(\.display), ["HRP Trực tiếp", "HRP CTV", "Vendor"])
        XCTAssertEqual(vm.generalOverviewSnapshot?.byProvider.map(\.count), [10, 6, 4])
        XCTAssertEqual(vm.generalOverviewSnapshot?.byProvider.map(\.sharePct), [50.0, 30.0, 20.0])
        XCTAssertEqual(vm.generalOverviewSnapshot?.byProject.map(\.key), ["prj_alpha", "prj_beta"])
        XCTAssertEqual(vm.generalOverviewSnapshot?.leadingProject?.key, "prj_alpha")
        XCTAssertEqual(vm.generalOverviewSnapshot?.leadingProject?.display, "Dự án Alpha")
        XCTAssertEqual(vm.generalOverviewSnapshot?.byRecruiter.map(\.display), ["Nguyễn Văn A", "Trần Thị B"])
        XCTAssertEqual(vm.generalOverviewSnapshot?.bySecondaryGroup.map(\.display), ["Thời vụ", "Chính thức"])
        XCTAssertEqual(vm.generalOverviewSnapshot?.bySecondaryGroup.map(\.sharePct), [70.0, 30.0])
        XCTAssertEqual(vm.teamScopeOptions.map(\.display), ["Nhóm Tuyển dụng 1", "Chưa phân nhóm / Không xác định"])
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/workers") }))

        // 2a. ALL_TIME mode MUST NOT send `range=all`, period_balance.applicable=false yields nil period metrics, ungranted scopes stay nil, leadingProject skips "unknown"
        scenario = "all_time_ungranted_fallback"
        MockURLProtocol.resetRecordedUrls()
        vm.filterStartDate = ""
        vm.filterEndDate = ""
        await vm.loadDashboardData(force: true, invalidateScopedCache: true)
        let allTimeOverviewUrls = MockURLProtocol.recordedUrls().filter { $0.contains("/api/reporting/overview") }
        XCTAssertEqual(allTimeOverviewUrls.count, 1)
        XCTAssertFalse(allTimeOverviewUrls.contains(where: { $0.contains("range=") }))
        XCTAssertEqual(vm.dashboardErrorMessage, "")
        XCTAssertFalse(vm.canViewTeamReport)
        XCTAssertNil(vm.generalOverviewSnapshot?.periodNewEpisodes)
        XCTAssertNil(vm.generalOverviewSnapshot?.periodOnInflow)
        XCTAssertNil(vm.generalOverviewSnapshot?.periodOffInflow)
        XCTAssertNil(vm.generalOverviewSnapshot?.periodNetOnChange)
        XCTAssertNil(vm.generalOverviewSnapshot?.closingTotalProfiles)
        XCTAssertNil(vm.generalOverviewSnapshot?.closingWorkingCount)
        XCTAssertNil(vm.generalOverviewSnapshot?.closingWaitingCount)
        XCTAssertNil(vm.generalOverviewSnapshot?.closingLeftCount)
        XCTAssertNil(vm.generalOverviewSnapshot?.retention7dPct)
        XCTAssertNil(vm.generalOverviewSnapshot?.allScopeTotal)
        XCTAssertNil(vm.generalOverviewSnapshot?.teamTotal)
        XCTAssertNil(vm.generalOverviewSnapshot?.managedTotal)
        XCTAssertEqual(vm.generalOverviewSnapshot?.recruitedTotal, 12)
        XCTAssertEqual(vm.generalOverviewSnapshot?.leadingProject?.key, "p2")

        // 2b. Empty 200 overview returns valid zero-count snapshot with empty breakdowns
        scenario = "empty"
        await vm.loadDashboardData(force: true, invalidateScopedCache: true)
        XCTAssertEqual(vm.dashboardErrorMessage, "")
        XCTAssertFalse(vm.canViewTeamReport)
        XCTAssertEqual(vm.generalOverviewSnapshot?.totalProfiles, 0)
        XCTAssertNil(vm.generalOverviewSnapshot?.workingRatePct)
        XCTAssertNil(vm.generalOverviewSnapshot?.teamTotal)
        XCTAssertNil(vm.generalOverviewSnapshot?.managedTotal)
        XCTAssertEqual(vm.generalOverviewSnapshot?.recruitedTotal, 0)
        XCTAssertNil(vm.generalOverviewSnapshot?.leadingProject)
        XCTAssertTrue(vm.generalOverviewSnapshot?.byProvider.isEmpty == true)

        // 3. 403 Forbidden fails CLOSED (does NOT fall back to /api/direct-entry/workers or workforce-deep)
        scenario = "forbidden"
        MockURLProtocol.resetRecordedUrls()
        await vm.loadDashboardData(force: true, invalidateScopedCache: true)
        XCTAssertNil(vm.generalOverviewSnapshot)
        XCTAssertFalse(vm.canViewTeamReport)
        XCTAssertFalse(vm.dashboardErrorMessage.isEmpty)
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/workers") }))
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/reporting/workforce-deep") }))

        // 4. 404 Not Available cleanly falls back to scoped workers flow
        scenario = "404"
        MockURLProtocol.resetRecordedUrls()
        await vm.loadDashboardData(force: true, invalidateScopedCache: true)
        XCTAssertEqual(vm.dashboardErrorMessage, "")
        XCTAssertEqual(vm.lastDashboardPerfMeasurement?.source, "scoped_workers")
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/workers") }))
    }

    func testUatEnvironmentResolvesBiHrpVietnamVnHost() {
        let uatEnv = AppEnvironmentConfig.fromInfoDictionary(
            [
                "DEFAULT_SERVER_HOST": "bi.hrpvietnam.vn",
                "APP_DISPLAY_NAME": "HRP BI UAT",
                "BRAND_BADGE_LABEL": "UAT",
                "CFBundleShortVersionString": "1.1.3",
                "CFBundleVersion": "184"
            ],
            bundleIdentifier: "com.aistudio.minibi.hrpbia",
            compiledStaging: false,
            uatDiagnosticsCompiled: true
        )
        XCTAssertEqual(uatEnv.defaultBaseUrl, "https://bi.hrpvietnam.vn")
        XCTAssertEqual(uatEnv.appBrandBadgeText, "UAT")
        XCTAssertTrue(uatEnv.enforceHttps)

        let prodEnv = AppEnvironmentConfig.fromInfoDictionary(
            [
                "DEFAULT_SERVER_HOST": "bi.hrpartner.vn",
                "APP_DISPLAY_NAME": "HRP BI",
                "BRAND_BADGE_LABEL": "BI",
                "CFBundleShortVersionString": "1.1.4",
                "CFBundleVersion": "188"
            ],
            bundleIdentifier: "com.aistudio.minibi.hrpbia",
            compiledStaging: false,
            uatDiagnosticsCompiled: false
        )
        XCTAssertEqual(prodEnv.defaultBaseUrl, "https://bi.hrpartner.vn")
        XCTAssertEqual(prodEnv.variant, .release)

        let greenUatEnv = AppEnvironmentConfig.fromInfoDictionary(
            [
                "DEFAULT_SERVER_HOST": "bi.x-ai.click",
                "APP_DISPLAY_NAME": "HRP BI UAT",
                "BRAND_BADGE_LABEL": "UAT",
                "CFBundleShortVersionString": "1.1.4",
                "CFBundleVersion": "188"
            ],
            bundleIdentifier: "com.aistudio.minibi.hrpbia",
            compiledStaging: false,
            uatDiagnosticsCompiled: true
        )
        XCTAssertEqual(greenUatEnv.defaultBaseUrl, "https://bi.x-ai.click")
        XCTAssertEqual(greenUatEnv.appBrandBadgeText, "UAT")
        XCTAssertTrue(greenUatEnv.enforceHttps)
    }

    // MARK: - Shared Change Password (HRP & Vendor/CTV) Tests

    @MainActor
    func testChangePasswordHrpAndPartnerValidationError401SemanticsAndSessionRefresh() async throws {
        var changePasswordMode = "success"
        var capturedBodies: [[String: Any]] = []
        var capturedCookieHeaders: [String] = []
        var capturedOrigins: [String] = []
        var refreshedUserRole = "USER"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            if path == "/api/auth/change-password" {
                capturedCookieHeaders.append(req.allHTTPHeaderFields?["Cookie"] ?? "")
                capturedOrigins.append(req.allHTTPHeaderFields?["Origin"] ?? "")
                if let bodyData = req.httpBody,
                   let bodyObj = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] {
                    capturedBodies.append(bodyObj)
                }
                switch changePasswordMode {
                case "invalid_current":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 401,
                        json: #"{"ok":false,"code":"AUTH_INVALID_CURRENT_PASSWORD"}"#
                    )
                case "unauthenticated":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 401,
                        json: #"{"ok":false,"code":"UNAUTHENTICATED"}"#
                    )
                case "auth_unauthenticated":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 401,
                        json: #"{"ok":false,"code":"AUTH_UNAUTHENTICATED"}"#
                    )
                default:
                    let resp = HTTPURLResponse(
                        url: url,
                        statusCode: 200,
                        httpVersion: "HTTP/1.1",
                        headerFields: [
                            "Content-Type": "application/json",
                            "Set-Cookie": "sb-access-token=rotated-token-v2; Path=/; HttpOnly"
                        ]
                    )!
                    return (resp, Data(#"{"ok":true}"#.utf8))
                }
            }
            if path == "/api/auth/session" || path == "/api/auth/me" {
                capturedCookieHeaders.append(req.allHTTPHeaderFields?["Cookie"] ?? "")
                let json: String
                if refreshedUserRole == "PARTNER" {
                    json = #"{"ok":true,"actor":{"app_user_id":"partner-1","username":"VND001","display_name":"Vendor 01","partner_account":{"partner_kind":"VENDOR","partner_code":"VND001","account_state":"ACTIVE","must_change_password":false}}}"#
                } else {
                    json = #"{"ok":true,"actor":{"app_user_id":"hrp-1","username":"hrp.staff01","display_name":"Nhân viên HRP","role":"USER","role_label":"Nhân sự","permissions":["entry_read","recruitment_posts_read"],"allowed_worker_tabs":["managed"]}}"#
                }
                return Self.makeJsonResponse(req, statusCode: 200, json: json)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }
        defer { MockURLProtocol.resetRecordedUrls() }

        let ctx = makeIsolatedAppContext(scopePrefix: "change.password.shared")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel

        let hrpUser = MiniBiUser(
            id: "hrp-1",
            username: "hrp.staff01",
            fullName: "Nhân viên HRP",
            permissions: ["entry_read", "recruitment_posts_read"],
            allowedWorkerTabs: ["managed"]
        )
        vm.currentUser = hrpUser
        vm.isAuthenticated = true
        let initialCookieUrl = URL(string: "\(vm.repository.httpClient.baseUrl)/api/auth/login")!
        vm.repository.httpClient.cookieStore.saveFromResponseHeaders(
            ["Set-Cookie": "sb-access-token=initial-token-v1; Path=/; HttpOnly"],
            for: initialCookieUrl
        )

        // Verify entry-point visibility rules: HRP uses top-bar menu, Partner uses PartnerAccountTabView (.changePassword)
        XCTAssertTrue(vm.shouldShowTopBarBulletinAndReminder)
        vm.isHrpChangePasswordSheetPresented = true
        XCTAssertTrue(vm.isHrpChangePasswordSheetPresented)
        let partnerUser = MiniBiUser(
            id: "partner-1",
            username: "VND001",
            fullName: "Vendor 01",
            partnerAccount: PartnerAccount(
                partnerKind: "VENDOR",
                partnerCode: "VND001",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        vm.currentUser = partnerUser
        vm.selectPartnerTab(.account)
        vm.openPartnerAccountSubSection(.changePassword)
        XCTAssertEqual(vm.selectedPartnerAccountSubSection, .changePassword)
        XCTAssertFalse(vm.shouldShowTopBarBulletinAndReminder)

        // Switch back to HRP user for validation + 401 + success flows
        vm.currentUser = hrpUser

        // 1. Client validation rejects short password, identical password, and mismatch with zero HTTP calls
        let shortRes = await vm.submitChangePassword(currentPassword: "oldPass123", newPassword: "123", confirmPassword: "123")
        XCTAssertEqual(shortRes, .validationError("Mật khẩu mới phải có ít nhất 8 ký tự."))
        let sameRes = await vm.submitChangePassword(currentPassword: "samePass123", newPassword: "samePass123", confirmPassword: "samePass123")
        XCTAssertEqual(sameRes, .validationError("Mật khẩu mới phải khác mật khẩu hiện tại."))
        let mismatchRes = await vm.submitChangePassword(currentPassword: "oldPass123", newPassword: "newPass1234", confirmPassword: "diffPass1234")
        XCTAssertEqual(mismatchRes, .validationError("Xác nhận mật khẩu mới không khớp."))
        XCTAssertTrue(capturedBodies.isEmpty)

        // 2. 401 AUTH_INVALID_CURRENT_PASSWORD displays form error and KEEPS active session & cookies
        changePasswordMode = "invalid_current"
        let invalidCurrRes = await vm.submitChangePassword(
            currentPassword: "wrongPass123",
            newPassword: "newPass1234",
            confirmPassword: "newPass1234"
        )
        XCTAssertEqual(invalidCurrRes, .invalidCurrentPassword("Mật khẩu hiện tại không đúng."))
        XCTAssertTrue(vm.isAuthenticated)
        XCTAssertNotNil(vm.currentUser)
        XCTAssertNotNil(vm.repository.httpClient.cookieStore.cookieHeader(for: initialCookieUrl))
        XCTAssertEqual(capturedBodies.count, 1)
        XCTAssertEqual(capturedBodies[0]["currentPassword"] as? String, "wrongPass123")
        XCTAssertEqual(capturedBodies[0]["newPassword"] as? String, "newPass1234")
        XCTAssertEqual(capturedBodies[0]["confirmPassword"] as? String, "newPass1234")
        XCTAssertFalse(capturedOrigins[0].isEmpty)

        // 3. Success rotates cookie via Set-Cookie and refreshes actor via /api/auth/me (HRP + Partner)
        changePasswordMode = "success"
        capturedCookieHeaders.removeAll()
        refreshedUserRole = "USER"
        let okHrpRes = await vm.submitChangePassword(
            currentPassword: "oldPass123",
            newPassword: "newPass1234",
            confirmPassword: "newPass1234"
        )
        XCTAssertEqual(okHrpRes, .success)
        XCTAssertTrue(vm.isAuthenticated)
        XCTAssertEqual(vm.currentUser?.id, "hrp-1")
        XCTAssertTrue(
            capturedCookieHeaders.last?.contains("sb-access-token=rotated-token-v2") == true,
            "fetchCurrentUser must send newly rotated Set-Cookie after password change"
        )

        // BREAKING #1: If /api/auth/session unexpectedly returns a Partner actor after change-password, fail closed & wipe session
        refreshedUserRole = "PARTNER"
        let partnerRefreshedRes = await vm.submitChangePassword(
            currentPassword: "newPass1234",
            newPassword: "partnerPass99",
            confirmPassword: "partnerPass99"
        )
        XCTAssertEqual(partnerRefreshedRes, .sessionExpired)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])
        XCTAssertNil(vm.repository.httpClient.cookieStore.cookieHeader(for: initialCookieUrl))

        // Restore HRP session for 401 session-expired checks
        refreshedUserRole = "USER"
        vm.currentUser = hrpUser
        vm.isAuthenticated = true
        vm.repository.httpClient.cookieStore.saveFromResponseHeaders(
            ["Set-Cookie": "sb-access-token=rotated-token-v2; Path=/; HttpOnly"],
            for: initialCookieUrl
        )

        // 4. 401 UNAUTHENTICATED and 401 AUTH_UNAUTHENTICATED clear session and return to Login
        changePasswordMode = "unauthenticated"
        let unauthRes = await vm.submitChangePassword(
            currentPassword: "oldPass123",
            newPassword: "newPass1234",
            confirmPassword: "newPass1234"
        )
        XCTAssertEqual(unauthRes, .sessionExpired)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertNil(vm.repository.httpClient.cookieStore.cookieHeader(for: initialCookieUrl))

        vm.currentUser = hrpUser
        vm.isAuthenticated = true
        vm.repository.httpClient.cookieStore.saveFromResponseHeaders(
            ["Set-Cookie": "sb-access-token=token-v3; Path=/; HttpOnly"],
            for: initialCookieUrl
        )
        changePasswordMode = "auth_unauthenticated"
        let authUnauthRes = await vm.submitChangePassword(
            currentPassword: "oldPass123",
            newPassword: "newPass1234",
            confirmPassword: "newPass1234"
        )
        XCTAssertEqual(authUnauthRes, .sessionExpired)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertNil(vm.repository.httpClient.cookieStore.cookieHeader(for: initialCookieUrl))
    }

    // MARK: - My Recruitment Posts ("Tin của tôi") Tests (BI contract.ts)

    @MainActor
    func testMyRecruitmentPostsContextMinePaginationStrictMutationsIdempotencyAndConflicts() async throws {
        let projectId = "PRJ_FOXCONN_BG"
        let otherProjectId = "PRJ_LUXSHARE_NA"
        let provinceId = "11111111-1111-4111-8111-111111111111"
        let parkId = "22222222-2222-4222-8222-222222222222"
        let briefPublishedId = "33333333-3333-4333-8333-333333333333"
        let briefWithdrawnManagedId = "44444444-4444-4444-8444-444444444444"
        let briefWithdrawnUnmanagedId = "55555555-5555-4555-8555-555555555555"
        let briefCreatedId = "66666666-6666-4666-8666-666666666666"
        let snapshotToken = "S1.1700000000000.0123456789abcdef0123456789abcdef"
        let cursorPage2 = "C1.1700000000000.0123456789abcdef0123456789abcdef.1.33333333-3333-4333-8333-333333333333"

        func makePostJson(
            briefId: String,
            projectId: String,
            projectName: String,
            version: Int,
            status: String,
            customerName: String,
            canEdit: Bool,
            canWithdraw: Bool
        ) -> String {
            let withdrawnAt = status == "WITHDRAWN" ? #""2026-12-02T09:00:00.000000Z""# : "null"
            let withdrawnBy = status == "WITHDRAWN" ? #""Quản lý A""# : "null"
            return """
            {
              "brief_id": "\(briefId)",
              "version": \(version),
              "status": "\(status)",
              "project": {"project_id": "\(projectId)", "display_name": "\(projectName)"},
              "industrial_park": {"industrial_park_id": "\(parkId)", "industrial_park_code": "KCN_QS", "display_name": "KCN Quang Châu", "active": true},
              "province": {"province_id": "\(provinceId)", "province_code": "BG", "display_name": "Bắc Giang"},
              "published_at": "2026-12-01T08:00:00.000000Z",
              "updated_at": "2026-12-01T10:00:00.000000Z",
              "withdrawn_at": \(withdrawnAt),
              "created_by_display_name": "Quản lý A",
              "updated_by_display_name": "Quản lý A",
              "withdrawn_by_display_name": \(withdrawnBy),
              "general": {
                "customer_name": "\(customerName)",
                "investment_origin": "Đài Loan",
                "manufacturing_industry": "Linh kiện",
                "job_description": "Lắp ráp linh kiện",
                "environment_types": ["CLEAN_ROOM"],
                "work_postures": ["SITTING"],
                "shift_pattern": "TWO_SHIFTS",
                "shift_details": null,
                "manager_name": "Quản lý A",
                "manager_phone": "0988111222",
                "labor_types": [{"labor_type_key": "THOI_VU", "display_name": "Thời vụ"}],
                "supply_schedule_text": null,
                "expected_headcount": 100
              },
              "candidate": {
                "age_min": 18,
                "age_max": 40,
                "gender_requirement": "ANY",
                "education_requirement": "NONE",
                "experience_required": false,
                "experience_details": null,
                "accept_former_customer_workers": true,
                "entry_assessment_text": null,
                "other_requirements_text": null
              },
              "compensation": {
                "base_salary_vnd": "5500000",
                "base_salary_conditions": null,
                "attendance_bonus_vnd": null,
                "attendance_bonus_conditions": null,
                "living_allowance_vnd": null,
                "living_allowance_conditions": null,
                "seniority_allowance_vnd": null,
                "seniority_allowance_conditions": null,
                "eyesight_allowance_vnd": null,
                "eyesight_allowance_conditions": null,
                "other_allowance_text": null,
                "average_income_min_vnd": "8000000",
                "average_income_max_vnd": "11000000",
                "salary_payment_schedule": null,
                "salary_advance_available": false,
                "salary_advance_amount_vnd": null,
                "salary_advance_schedule": null,
                "weekly_salary_available": false,
                "weekly_salary_payment_schedule": null,
                "day_shift_8h_vnd": null,
                "day_shift_11h_vnd": null,
                "night_shift_8h_vnd": null,
                "night_shift_11h_vnd": null,
                "sunday_day_11h_vnd": null,
                "sunday_night_11h_vnd": null,
                "holiday_day_11h_vnd": null,
                "holiday_night_11h_vnd": null,
                "ppe_provided": false,
                "ppe_details": null,
                "other_benefits": null
              },
              "documents": {
                "require_original_cccd_and_copy": true,
                "require_certified_resume": false,
                "require_health_certificate_within_6_months": false,
                "require_photo_3x4": false,
                "require_degree_or_certificate": false,
                "require_social_insurance_book": false,
                "require_other_documents": false,
                "other_documents_text": null
              },
              "allowed_actions": {"can_edit": \(canEdit ? "true" : "false"), "can_withdraw": \(canWithdraw ? "true" : "false")}
            }
            """
        }

        var contextCallCount = 0
        var contextCanCreate = true
        var nextCreateStatus = "success" // "fail_once", "success", "forbidden"
        var nextEditStatus = "success"   // "stale", "already_withdrawn", "success"
        var detailVersion = 1
        var detailCustomerName = "Foxconn V1"
        var capturedCreateHeaders: [String] = []
        var capturedCreateBodies: [[String: Any]] = []
        var capturedPatchHeaders: [String] = []
        var capturedPatchBodies: [[String: Any]] = []
        var capturedWithdrawBodies: [[String: Any]] = []
        var detailCallCountForPublished = 0
        var isPublishedWithdrawn = false

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"
            let query = url.query ?? ""

            if path == "/api/recruitment-posts/context" {
                contextCallCount += 1
                let managedJson = contextCanCreate
                    ? #"[{"project_id":"\#(projectId)","display_name":"Foxconn Bắc Giang"}]"#
                    : "[]"
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "can_create": \(contextCanCreate ? "true" : "false"),
                        "managed_projects": \(managedJson),
                        "filter_projects": [{"project_id":"\(projectId)","display_name":"Foxconn Bắc Giang"}],
                        "provinces": [{"province_id":"\(provinceId)","province_code":"BG","display_name":"Bắc Giang","active":true}],
                        "industrial_parks": [{"industrial_park_id":"\(parkId)","industrial_park_code":"KCN_QS","province_id":"\(provinceId)","display_name":"KCN Quang Châu","active":true}],
                        "labor_types": [{"labor_type_key":"THOI_VU","display_name":"Thời vụ","active":true}]
                      }
                    }
                    """
                )
            }

            if path == "/api/recruitment-posts/mine" {
                if query.contains("cursor=") {
                    XCTAssertTrue(query.contains("snapshot_token=\(snapshotToken)"))
                    let item2 = makePostJson(
                        briefId: briefWithdrawnManagedId,
                        projectId: projectId,
                        projectName: "Foxconn Bắc Giang",
                        version: 2,
                        status: "WITHDRAWN",
                        customerName: "Foxconn Đã Rút",
                        canEdit: false,
                        canWithdraw: false
                    )
                    let item3 = makePostJson(
                        briefId: briefWithdrawnUnmanagedId,
                        projectId: otherProjectId,
                        projectName: "Luxshare Nghệ An",
                        version: 1,
                        status: "WITHDRAWN",
                        customerName: "Luxshare Old",
                        canEdit: false,
                        canWithdraw: false
                    )
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"items":[\#(item2),\#(item3)],"page_size":10,"has_more":false,"next_cursor":null,"snapshot_token":"\#(snapshotToken)"}}"#
                    )
                } else {
                    let item1 = makePostJson(
                        briefId: briefPublishedId,
                        projectId: projectId,
                        projectName: "Foxconn Bắc Giang",
                        version: detailVersion,
                        status: isPublishedWithdrawn ? "WITHDRAWN" : "PUBLISHED",
                        customerName: detailCustomerName,
                        canEdit: !isPublishedWithdrawn,
                        canWithdraw: !isPublishedWithdrawn
                    )
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"items":[\#(item1)],"page_size":10,"has_more":true,"next_cursor":"\#(cursorPage2)","snapshot_token":"\#(snapshotToken)"}}"#
                    )
                }
            }

            if path == "/api/recruitment-posts" && method == "POST" {
                let idempKey = req.allHTTPHeaderFields?.first(where: { $0.key.lowercased() == "idempotency-key" })?.value ?? ""
                capturedCreateHeaders.append(idempKey)
                if let bodyData = req.httpBody,
                   let bodyObj = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] {
                    capturedCreateBodies.append(bodyObj)
                }
                if nextCreateStatus == "fail_once" {
                    nextCreateStatus = "success"
                    return Self.makeJsonResponse(req, statusCode: 503, json: #"{"ok":false,"code":"RECRUITMENT_POST_UNAVAILABLE"}"#)
                }
                if nextCreateStatus == "forbidden" {
                    contextCanCreate = false
                    return Self.makeJsonResponse(req, statusCode: 403, json: #"{"ok":false,"code":"RECRUITMENT_POST_ACCESS_DENIED"}"#)
                }
                let createdItem = makePostJson(
                    briefId: briefCreatedId,
                    projectId: projectId,
                    projectName: "Foxconn Bắc Giang",
                    version: 1,
                    status: "PUBLISHED",
                    customerName: "Foxconn Mới",
                    canEdit: true,
                    canWithdraw: true
                )
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"post":\#(createdItem),"changed":true,"replayed":false}}"#
                )
            }

            if path == "/api/recruitment-posts/\(briefPublishedId)" && method == "GET" {
                detailCallCountForPublished += 1
                let postJson = makePostJson(
                    briefId: briefPublishedId,
                    projectId: projectId,
                    projectName: "Foxconn Bắc Giang",
                    version: detailVersion,
                    status: "PUBLISHED",
                    customerName: detailCustomerName,
                    canEdit: true,
                    canWithdraw: true
                )
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"post":\#(postJson)}}"#)
            }

            if path == "/api/recruitment-posts/\(briefPublishedId)" && method == "PATCH" {
                let idempKey = req.allHTTPHeaderFields?.first(where: { $0.key.lowercased() == "idempotency-key" })?.value ?? ""
                capturedPatchHeaders.append(idempKey)
                if let bodyData = req.httpBody,
                   let bodyObj = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] {
                    capturedPatchBodies.append(bodyObj)
                }
                if nextEditStatus == "stale" {
                    nextEditStatus = "success"
                    detailVersion = 3
                    detailCustomerName = "Foxconn Server v3"
                    return Self.makeJsonResponse(req, statusCode: 409, json: #"{"ok":false,"code":"RECRUITMENT_POST_STALE"}"#)
                }
                if nextEditStatus == "already_withdrawn" {
                    return Self.makeJsonResponse(req, statusCode: 409, json: #"{"ok":false,"code":"RECRUITMENT_POST_ALREADY_WITHDRAWN"}"#)
                }
                let updatedJson = makePostJson(
                    briefId: briefPublishedId,
                    projectId: projectId,
                    projectName: "Foxconn Bắc Giang",
                    version: detailVersion + 1,
                    status: "PUBLISHED",
                    customerName: "Foxconn Đã Sửa",
                    canEdit: true,
                    canWithdraw: true
                )
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"post":\#(updatedJson),"changed":true,"replayed":false}}"#
                )
            }

            if path == "/api/recruitment-posts/\(briefPublishedId)/withdraw" && method == "POST" {
                isPublishedWithdrawn = true
                if let bodyData = req.httpBody,
                   let bodyObj = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] {
                    capturedWithdrawBodies.append(bodyObj)
                }
                let withdrawnJson = makePostJson(
                    briefId: briefPublishedId,
                    projectId: projectId,
                    projectName: "Foxconn Bắc Giang",
                    version: detailVersion + 1,
                    status: "WITHDRAWN",
                    customerName: "Foxconn Đã Sửa",
                    canEdit: false,
                    canWithdraw: false
                )
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"post":\#(withdrawnJson),"changed":true,"replayed":false}}"#
                )
            }

            if path == "/api/recruitment-posts" && method == "GET" {
                if isPublishedWithdrawn {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"items":[],"page_size":10,"has_more":false,"next_cursor":null,"snapshot_token":"\#(snapshotToken)","total_count":0,"industrial_parks":[],"labor_types":[]}}"#
                    )
                }
                let pubItem = makePostJson(
                    briefId: briefPublishedId,
                    projectId: projectId,
                    projectName: "Foxconn Bắc Giang",
                    version: detailVersion,
                    status: "PUBLISHED",
                    customerName: detailCustomerName,
                    canEdit: true,
                    canWithdraw: true
                )
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"items":[\#(pubItem)],"page_size":10,"has_more":false,"next_cursor":null,"snapshot_token":"\#(snapshotToken)","total_count":1,"industrial_parks":[],"labor_types":[]}}"#
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }
        defer { MockURLProtocol.resetRecordedUrls() }

        let ctx = makeIsolatedAppContext(scopePrefix: "my.recruitment.posts")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "hrp-recruiter-1",
            username: "recruiter.1",
            fullName: "Quản lý A",
            permissions: ["recruitment_posts_read"],
            allowedWorkerTabs: ["managed"]
        )
        vm.isAuthenticated = true

        // 1. Load context & published list
        await vm.loadRecruitmentPostContext(force: true)
        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertTrue(vm.canCreateRecruitmentPost)
        XCTAssertEqual(vm.recruitmentPostContext?.managedProjects.map(\.projectId), [projectId])

        // 2. Load "Tin của tôi" page 1 + page 2 via next_cursor & snapshot_token; check Repost permission boundary
        await vm.loadMyRecruitmentPosts(reset: true)
        XCTAssertEqual(vm.myRecruitmentPosts.count, 1)
        XCTAssertEqual(vm.myRecruitmentPosts[0].status, "PUBLISHED")
        XCTAssertTrue(vm.myRecruitmentPostsHasMore)
        await vm.loadMoreMyRecruitmentPosts()
        XCTAssertEqual(vm.myRecruitmentPosts.count, 3)
        XCTAssertEqual(vm.myRecruitmentPosts.map(\.status), ["PUBLISHED", "WITHDRAWN", "WITHDRAWN"])
        let managedWithdrawn = vm.myRecruitmentPosts[1]
        let unmanagedWithdrawn = vm.myRecruitmentPosts[2]
        XCTAssertTrue(vm.canRepostRecruitmentPost(managedWithdrawn), "WITHDRAWN in managed_projects allows repost")
        XCTAssertFalse(vm.canRepostRecruitmentPost(unmanagedWithdrawn), "WITHDRAWN outside managed_projects must NOT allow repost")

        // 3. Create post: strict 3-key body, 60 content keys (labor_type_keys, NSNull optionals), Idempotency-Key header ONLY + reused on retry
        vm.openCreateRecruitmentPostEditor()
        vm.recruitmentPostEditorDraft.customerName = "Foxconn Mới"
        vm.recruitmentPostEditorDraft.jobDescription = "Lắp ráp linh kiện điện tử"
        vm.recruitmentPostEditorDraft.managerPhone = "0988123456"
        vm.recruitmentPostEditorDraft.laborTypeKeys = ["THOI_VU"]

        nextCreateStatus = "fail_once"
        let firstTryOk = await vm.submitRecruitmentPostEditor()
        XCTAssertFalse(firstTryOk)
        XCTAssertTrue(vm.isRecruitmentPostEditorPresented)

        let retryOk = await vm.submitRecruitmentPostEditor()
        XCTAssertTrue(retryOk)
        XCTAssertFalse(vm.isRecruitmentPostEditorPresented)
        XCTAssertEqual(vm.selectedRecruitmentPostsTab, .mine)
        XCTAssertEqual(capturedCreateHeaders.count, 2)
        XCTAssertEqual(capturedCreateHeaders[0], capturedCreateHeaders[1], "Retry after 503 MUST reuse exact same Idempotency-Key")
        XCTAssertFalse(capturedCreateHeaders[0].isEmpty)

        let createBody = try XCTUnwrap(capturedCreateBodies.first)
        XCTAssertEqual(Set(createBody.keys), ["project_id", "industrial_park_id", "content"])
        XCTAssertNil(createBody["idempotency_key"])
        let createContent = try XCTUnwrap(createBody["content"] as? [String: Any])
        XCTAssertEqual(Set(createContent.keys), ["general", "candidate", "compensation", "documents"])
        let createGeneral = try XCTUnwrap(createContent["general"] as? [String: Any])
        XCTAssertEqual(createGeneral["labor_type_keys"] as? [String], ["THOI_VU"])
        XCTAssertNil(createGeneral["labor_types"])
        XCTAssertTrue(createGeneral["shift_details"] is NSNull)
        let createCandidate = try XCTUnwrap(createContent["candidate"] as? [String: Any])
        XCTAssertEqual(createCandidate.count, 9)
        let createComp = try XCTUnwrap(createContent["compensation"] as? [String: Any])
        XCTAssertEqual(createComp.count, 30)
        let createDocs = try XCTUnwrap(createContent["documents"] as? [String: Any])
        XCTAssertEqual(createDocs.count, 8)

        // 4. Edit post: maps labor_types -> labor_type_keys, handles 409 STALE by reloading detail & updating version, then PATCH succeeds with strict 2-key body
        let detailCountBeforeEdit = detailCallCountForPublished
        await vm.openEditRecruitmentPostEditor(briefId: briefPublishedId)
        XCTAssertTrue(vm.isRecruitmentPostEditorPresented)
        XCTAssertEqual(vm.recruitmentPostEditorDraft.laborTypeKeys, ["THOI_VU"])
        vm.recruitmentPostEditorDraft.customerName = "Foxconn Đã Sửa"

        nextEditStatus = "stale"
        let staleEditOk = await vm.submitRecruitmentPostEditor()
        XCTAssertFalse(staleEditOk)
        XCTAssertGreaterThan(detailCallCountForPublished, detailCountBeforeEdit + 1, "409 STALE must reload detail via GET /api/recruitment-posts/{briefId}")
        if case .edit(_, let refreshedVersion, _, _) = vm.recruitmentPostEditorMode {
            XCTAssertEqual(refreshedVersion, 3)
        } else {
            XCTFail("Expected edit mode with refreshed version 3 after 409 STALE")
        }

        nextEditStatus = "success"
        vm.recruitmentPostEditorDraft.customerName = "Foxconn Đã Sửa"
        let editOk = await vm.submitRecruitmentPostEditor()
        XCTAssertTrue(editOk)
        XCTAssertNotEqual(capturedPatchHeaders[0], capturedPatchHeaders[1], "Resubmit after 409 STALE uses fresh Idempotency-Key")
        let patchBody = try XCTUnwrap(capturedPatchBodies.last)
        XCTAssertEqual(Set(patchBody.keys), ["expected_version", "content"])
        XCTAssertEqual(patchBody["expected_version"] as? Int, 3)

        // 5. Withdraw: strict 1-key body { expected_version }, sets status WITHDRAWN in myRecruitmentPosts & removes from recruitmentPosts
        detailVersion = 4
        let postToWithdraw = try XCTUnwrap(vm.myRecruitmentPosts.first(where: { $0.briefId == briefPublishedId }))
        let withdrew = await vm.withdrawRecruitmentPost(
            RecruitmentPostItem(
                briefId: postToWithdraw.briefId,
                version: 4,
                status: postToWithdraw.status,
                project: postToWithdraw.project,
                industrialPark: postToWithdraw.industrialPark,
                province: postToWithdraw.province,
                publishedAt: postToWithdraw.publishedAt,
                updatedAt: postToWithdraw.updatedAt,
                withdrawnAt: postToWithdraw.withdrawnAt,
                createdByDisplayName: postToWithdraw.createdByDisplayName,
                updatedByDisplayName: postToWithdraw.updatedByDisplayName,
                withdrawnByDisplayName: postToWithdraw.withdrawnByDisplayName,
                general: postToWithdraw.general,
                candidate: postToWithdraw.candidate,
                compensation: postToWithdraw.compensation,
                documents: postToWithdraw.documents,
                allowedActions: postToWithdraw.allowedActions
            )
        )
        XCTAssertTrue(withdrew)
        XCTAssertEqual(vm.myRecruitmentPosts.first(where: { $0.briefId == briefPublishedId })?.status, "WITHDRAWN")
        XCTAssertFalse(vm.recruitmentPosts.contains(where: { $0.briefId == briefPublishedId }))
        let withdrawBody = try XCTUnwrap(capturedWithdrawBodies.first)
        XCTAssertEqual(Set(withdrawBody.keys), ["expected_version"])
        XCTAssertEqual(withdrawBody["expected_version"] as? Int, 4)

        // Verify idempotency key rotates when draft content changes
        var draftA = RecruitmentPostContentDraft.empty(defaultManagerName: "Quản lý A", defaultLaborTypeKey: "THOI_VU")
        draftA.customerName = "Khách A"
        draftA.jobDescription = "Mô tả A"
        draftA.managerPhone = "0988111222"
        let keyA1 = vm.resolveRecruitmentMutationIdempotencyKey(
            operation: "test_rot",
            payloadObject: RecruitmentPostContract.buildCreateBody(projectId: projectId, industrialParkId: parkId, content: draftA)
        )
        let keyA2 = vm.resolveRecruitmentMutationIdempotencyKey(
            operation: "test_rot",
            payloadObject: RecruitmentPostContract.buildCreateBody(projectId: projectId, industrialParkId: parkId, content: draftA)
        )
        draftA.customerName = "Khách B"
        let keyB = vm.resolveRecruitmentMutationIdempotencyKey(
            operation: "test_rot",
            payloadObject: RecruitmentPostContract.buildCreateBody(projectId: projectId, industrialParkId: parkId, content: draftA)
        )
        XCTAssertEqual(keyA1, keyA2)
        XCTAssertNotEqual(keyA1, keyB)

        // 6. Repost from WITHDRAWN creates new post while keeping original WITHDRAWN untouched
        let countBeforeRepostCreate = capturedCreateBodies.count
        await vm.openRepostRecruitmentPostEditor(from: managedWithdrawn)
        XCTAssertTrue(vm.isRecruitmentPostEditorPresented)
        let repostOk = await vm.submitRecruitmentPostEditor()
        XCTAssertTrue(repostOk)
        XCTAssertEqual(capturedCreateBodies.count, countBeforeRepostCreate + 1)

        // 7. 403 RECRUITMENT_POST_ACCESS_DENIED stops write & refreshes /context immediately
        let contextCountBefore403 = contextCallCount
        vm.openCreateRecruitmentPostEditor()
        vm.recruitmentPostEditorDraft.customerName = "Foxconn Blocked"
        vm.recruitmentPostEditorDraft.jobDescription = "Blocked job"
        vm.recruitmentPostEditorDraft.managerPhone = "0988123456"
        vm.recruitmentPostEditorDraft.laborTypeKeys = ["THOI_VU"]
        nextCreateStatus = "forbidden"
        let deniedOk = await vm.submitRecruitmentPostEditor()
        XCTAssertFalse(deniedOk)
        XCTAssertEqual(contextCallCount, contextCountBefore403 + 1, "403 must immediately refresh GET /api/recruitment-posts/context")
        XCTAssertFalse(vm.canCreateRecruitmentPost)
    }

    // MARK: - Phase 4 Worker Identity Canonicalization, Transfer Notifications & Date Normalization Tests

    private static func parseJsonDictionary(_ raw: String) -> [String: Any]? {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            return nil
        }
        return obj
    }

    private static func headerValue(_ headers: [String: String], name: String) -> String? {
        headers.first(where: { $0.key.caseInsensitiveCompare(name) == .orderedSame })?.value
    }

    private func makeMockHttpClientForHost(_ baseUrl: String) -> BackendHttpClient {
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.phase4.\(UUID().uuidString)")
        let cookieStore = KeychainCookieStore(keychain: keychain)
        return BackendHttpClient(
            baseUrl: baseUrl,
            cookieStore: cookieStore,
            enforceHttps: true,
            protocolClasses: [MockURLProtocol.self]
        )
    }

    private static func recordedUrls(forBaseUrl baseUrl: String) -> [String] {
        MockURLProtocol.recordedUrls().filter { $0.hasPrefix(baseUrl) }
    }

    private static func recordedRequests(forBaseUrl baseUrl: String) -> [RecordedMockRequest] {
        MockURLProtocol.recordedRequests().filter { $0.url.hasPrefix(baseUrl) }
    }

    @MainActor
    func testPhase4CccdLookupLeadingZeroStaleTaskCancellationAndNetworkErrorNeverNotFound() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        // Rejects all-zero CCCD locally without hitting the network; preserves leading zero as String
        XCTAssertNil(DirectEntryContract.normalizeCccd12("000000000000"))
        XCTAssertEqual(DirectEntryContract.normalizeCccd12("0012 3456-7890"), "001234567890")

        var lookupBehavior = "existing_and_stale"
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            if path == "/api/direct-entry/worker-profiles/lookup" {
                let bodyStr = String(data: req.httpBody ?? Data(), encoding: .utf8) ?? ""
                let bodyObj = Self.parseJsonDictionary(bodyStr) ?? [:]
                let nid = bodyObj["national_id"] as? String ?? ""

                if lookupBehavior == "offline" {
                    throw URLError(.notConnectedToInternet)
                }
                if lookupBehavior == "server500" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 500,
                        json: #"{"ok":false,"error":{"code":"WORKER_IDENTITY_SERVICE_UNAVAILABLE","message":"Database timeout"}}"#
                    )
                }
                if lookupBehavior == "reconciliation" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "status": "NEEDS_RECONCILIATION",
                          "cccd_ref": "cccd_hold_01",
                          "national_id": "\(nid)",
                          "national_id_masked": "0012****7890",
                          "reconciliation": {
                            "reason": "DUPLICATE_LEGACY_ENTRY",
                            "hold_id": "hold-uuid-01",
                            "hold_reason": "Trùng 2 hồ sơ cũ khác họ tên",
                            "unmapped_entry_count": 2
                          }
                        }
                        """
                    )
                }
                if nid == "001234567890" {
                    // Slow first response to verify stale-task cancellation / generation guard
                    Thread.sleep(forTimeInterval: 0.22)
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "status": "EXISTING_PROFILE",
                          "cccd_ref": "ref_old",
                          "national_id": "001234567890",
                          "national_id_masked": "0012****7890",
                          "profile": {
                            "worker_id": "11111111-1111-4111-8111-000000000001",
                            "worker_code": "NLD-2026-000001",
                            "display_name": "Nguyễn Văn Cũ",
                            "date_of_birth": "1994-05-12",
                            "gender": "MALE",
                            "national_id": "001234567890",
                            "version": 1,
                            "allowed_actions": { "can_intake_edit": true, "can_attach_project": true }
                          }
                        }
                        """
                    )
                }
                if nid == "001999888777" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "status": "EXISTING_PROFILE",
                          "cccd_ref": "ref_new",
                          "national_id": "001999888777",
                          "national_id_masked": "0019****8777",
                          "profile": {
                            "worker_id": "22222222-2222-4222-8222-000000000002",
                            "worker_code": "NLD-2026-000002",
                            "display_name": "Trần Thị Mới",
                            "date_of_birth": "1998-09-02",
                            "gender": "FEMALE",
                            "national_id": "001999888777",
                            "national_id_issued_at": "2022-03-14",
                            "national_id_issued_place": "Cục CS QLHC",
                            "version": 2,
                            "allowed_actions": { "can_intake_edit": true, "can_attach_project": true }
                          }
                        }
                        """
                    )
                }
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"status":"NOT_FOUND"}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "phase4.lookup")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-p4-lookup",
            username: "nvtd.lookup",
            fullName: "NV Tuyển dụng",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["recruited"],
            canManageWorkerReviewHolds: false
        )
        vm.isAuthenticated = true
        let rowId = try XCTUnwrap(vm.newWorkerDraftRows.first?.rowId)

        // 1. All-zero CCCD rejected locally -> 0 network requests
        vm.updateNewWorkerDraftCccd(rowId: rowId, rawCccd: "000000000000")
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .idle)
        XCTAssertNotNil(vm.newWorkerDraftRows[0].lookupErrorMessage)
        XCTAssertTrue(MockURLProtocol.recordedUrls().isEmpty)

        // 2. Leading-0 CCCD `"001234567890"` starts slow lookup; rapid switch to `"001999888777"` MUST drop stale response
        vm.updateNewWorkerDraftRow(rowId: rowId) { row in
            row.soCccd = "001234567890"
        }
        let slowTask = Task { @MainActor in
            await vm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        }
        try await waitForRecordedUrl(containing: "/api/direct-entry/worker-profiles/lookup")

        // Verify leading-0 CCCD sent as exact String in POST body and ZERO CCCD in URL
        let firstReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/worker-profiles/lookup") }))
        XCTAssertFalse(firstReq.url.contains("001234567890"), "CCCD must NEVER appear in URL")
        let firstBody = try XCTUnwrap(Self.parseJsonDictionary(firstReq.bodyString))
        XCTAssertEqual(firstBody["national_id"] as? String, "001234567890", "Leading-0 CCCD must be preserved as String")

        // Rapidly switch CCCD to `"001999888777"` and resolve immediately while slowTask is still in flight
        vm.updateNewWorkerDraftCccd(rowId: rowId, rawCccd: "001999888777")
        await vm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        await slowTask.value

        XCTAssertEqual(vm.newWorkerDraftRows[0].soCccd, "001999888777")
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .existing)
        XCTAssertEqual(vm.newWorkerDraftRows[0].workerId, "22222222-2222-4222-8222-000000000002")
        XCTAssertEqual(vm.newWorkerDraftRows[0].workerCode, "NLD-2026-000002")
        XCTAssertEqual(vm.newWorkerDraftRows[0].hoTen, "Trần Thị Mới")
        XCTAssertEqual(vm.newWorkerDraftRows[0].ngaySinh, "02/09/1998")
        XCTAssertEqual(vm.newWorkerDraftRows[0].ngayCap, "14/03/2022")
        XCTAssertEqual(vm.newWorkerDraftRows[0].noiCapCccd, "Cục CS QLHC")

        // 3. Offline network error -> MUST set `.networkError` (NEVER `.notFound`!)
        lookupBehavior = "offline"
        vm.updateNewWorkerDraftRow(rowId: rowId) { row in
            row.soCccd = "001234567890"
            row.lookupStatus = .idle
        }
        await vm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .networkError)
        XCTAssertNotEqual(vm.newWorkerDraftRows[0].lookupStatus, .notFound)
        XCTAssertFalse((vm.newWorkerDraftRows[0].lookupErrorMessage ?? "").isEmpty)

        // 4. HTTP 500 -> MUST set `.networkError` (NEVER `.notFound`!)
        lookupBehavior = "server500"
        await vm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .networkError)
        XCTAssertNotEqual(vm.newWorkerDraftRows[0].lookupStatus, .notFound)
        XCTAssertFalse((vm.newWorkerDraftRows[0].lookupErrorMessage ?? "").isEmpty)

        // 5. NEEDS_RECONCILIATION -> role-aware guidance for non-manager vs manager
        lookupBehavior = "reconciliation"
        await vm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .needsReconciliation)
        XCTAssertTrue((vm.newWorkerDraftRows[0].reconciliationMessage ?? "").contains("Liên hệ Admin/Quản lý"))

        vm.currentUser?.canManageWorkerReviewHolds = true
        await vm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .needsReconciliation)
        XCTAssertTrue((vm.newWorkerDraftRows[0].reconciliationMessage ?? "").contains("Web BI"))
    }

    @MainActor
    func testPhase4Step1Step1bStep2ContractStickyIdempotencyConflictMatrixAndPartialBatch() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let recruiterUuid = "11111111-1111-4111-8111-111111111111"
        let workerId1 = "aaaa1111-1111-4111-8111-111111111111"
        let workerId2 = "bbbb2222-2222-4222-8222-222222222222"
        let entryId1 = "eeee1111-1111-4111-8111-111111111111"

        var createMode = "created" // "timeout_once" | "existing_2device" | "created" | "review_required"
        var patchMode = "cccd_immutable" // "cccd_immutable" | "version_conflict" | "ok"
        var attachMode = "ok" // "timeout_once" | "duplicate_episode" | "review_required" | "ok" | "partial_fail_w2"
        var sessionCanManageHolds = true
        var createTimeoutFired = false
        var attachTimeoutFired = false

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"

            if path == "/api/direct-entry/session" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "actor": {
                        "app_user_id": "u-p4-flow",
                        "allowed_worker_tabs": ["managed", "recruited"],
                        "capabilities": ["submission_create", "entry_create", "entry_read"],
                        "can_manage_worker_review_holds": \(sessionCanManageHolds ? "true" : "false")
                      }
                    }
                    """
                )
            }

            if path == "/api/direct-entry/worker-profiles/lookup" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"status":"NOT_FOUND"}"#)
            }

            if path == "/api/direct-entry/worker-profiles" && method == "POST" {
                let bodyObj = Self.parseJsonDictionary(String(data: req.httpBody ?? Data(), encoding: .utf8) ?? "") ?? [:]
                let nid = bodyObj["national_id"] as? String ?? "001234567890"
                let wid = nid == "001234567892" ? workerId2 : workerId1
                let wcode = nid == "001234567892" ? "NLD-2026-000102" : "NLD-2026-000101"

                if createMode == "timeout_once" && !createTimeoutFired {
                    createTimeoutFired = true
                    throw URLError(.timedOut)
                }
                if createMode == "review_required" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 409,
                        json: #"{"ok":false,"error":{"code":"WORKER_IDENTITY_REVIEW_REQUIRED","message":"Cần đối chiếu CCCD trước khi tạo mới"}}"#
                    )
                }
                if createMode == "existing_2device" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "outcome": "EXISTING_PROFILE",
                          "created": false,
                          "replayed": false,
                          "profile": {
                            "worker_id": "\(wid)",
                            "worker_code": "\(wcode)",
                            "display_name": "\(bodyObj["display_name"] as? String ?? "Nguyễn Văn A")",
                            "national_id": "\(nid)",
                            "version": 2,
                            "allowed_actions": { "can_intake_edit": true, "can_attach_project": true }
                          }
                        }
                        """
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "outcome": "CREATED",
                      "created": true,
                      "replayed": false,
                      "profile": {
                        "worker_id": "\(wid)",
                        "worker_code": "\(wcode)",
                        "display_name": "\(bodyObj["display_name"] as? String ?? "Nguyễn Văn A")",
                        "date_of_birth": "1995-08-15",
                        "gender": "OTHER",
                        "phone": "0912345678",
                        "address": "Hà Nội",
                        "national_id": "\(nid)",
                        "national_id_issued_at": "2021-10-20",
                        "national_id_issued_place": "Cục CS QLHC",
                        "version": 1,
                        "allowed_actions": { "can_intake_edit": true, "can_attach_project": true }
                      }
                    }
                    """
                )
            }

            if path == "/api/direct-entry/worker-profiles/\(workerId1)" && method == "PATCH" {
                switch patchMode {
                case "cccd_immutable":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 403,
                        json: #"{"ok":false,"error":{"code":"WORKER_CCCD_IMMUTABLE_IN_INTAKE","message":"Không thể sửa số CCCD tại bước cấp mới"}}"#
                    )
                case "version_conflict":
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 409,
                        json: #"{"ok":false,"error":{"code":"VERSION_CONFLICT","message":"Version mismatch"}}"#
                    )
                default:
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "worker_id": "\(workerId1)",
                          "version": 4,
                          "changed_fields": ["phone"],
                          "profile": {
                            "worker_id": "\(workerId1)",
                            "worker_code": "NLD-2026-000101",
                            "display_name": "Nguyễn Văn Khác",
                            "phone": "0988777666",
                            "version": 4
                          }
                        }
                        """
                    )
                }
            }

            if path == "/api/direct-entry/worker-profiles/\(workerId1)" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "profile": {
                        "worker_id": "\(workerId1)",
                        "worker_code": "NLD-2026-000101",
                        "display_name": "Nguyễn Văn Server",
                        "phone": "0900111222",
                        "version": 3,
                        "allowed_actions": { "can_intake_edit": true, "can_attach_project": true }
                      }
                    }
                    """
                )
            }

            if path.hasPrefix("/api/direct-entry/worker-profiles/") && path.hasSuffix("/projects") && method == "POST" {
                let isWorker2 = path.contains(workerId2)
                if attachMode == "timeout_once" && !attachTimeoutFired {
                    attachTimeoutFired = true
                    throw URLError(.timedOut)
                }
                if attachMode == "duplicate_episode" || (attachMode == "partial_fail_w2" && isWorker2) {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 409,
                        json: #"{"ok":false,"error":{"code":"WORKER_DUPLICATE_EPISODE","message":"NLĐ đã có hồ sơ đang làm tại dự án này"}}"#
                    )
                }
                if attachMode == "review_required" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 409,
                        json: #"{"ok":false,"error":{"code":"WORKER_IDENTITY_REVIEW_REQUIRED","message":"Đang có cờ đối chiếu"}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "outcome": "CREATED",
                      "created": true,
                      "replayed": false,
                      "worker_id": "\(isWorker2 ? workerId2 : workerId1)",
                      "worker_code": "\(isWorker2 ? "NLD-2026-000102" : "NLD-2026-000101")",
                      "entry_id": "\(entryId1)",
                      "employee_code": "hrp-2026-000501",
                      "submission_state": "SUBMITTED",
                      "project_id": "proj-1",
                      "first_work_date": "2026-12-08",
                      "visible": true,
                      "intake_confirmation_status": "PENDING"
                    }
                    """
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "phase4.step12")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        let service = DirectEntryService(httpClient: ctx.client)

        // 0. Verify `GET /api/direct-entry/session` parses `can_manage_worker_review_holds` (true & false)
        sessionCanManageHolds = true
        let sessionResTrue = await service.fetchDirectEntrySession()
        guard case .success(let sessTrue, _) = sessionResTrue else {
            XCTFail("Expected fetchDirectEntrySession to succeed")
            return
        }
        XCTAssertTrue(sessTrue.canManageWorkerReviewHolds)

        let baseUser = MiniBiUser(
            id: "u-p4-flow",
            username: "pm.p4",
            fullName: "Quản lý P4",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["managed", "recruited"]
        )
        let syncedTrue = await ctx.repository.syncDirectEntrySession(for: baseUser)
        XCTAssertTrue(syncedTrue.canManageWorkerReviewHolds)

        sessionCanManageHolds = false
        let syncedFalse = await ctx.repository.syncDirectEntrySession(for: baseUser)
        XCTAssertFalse(syncedFalse.canManageWorkerReviewHolds)

        // Configure ViewModel catalog & authenticated user
        vm.currentUser = syncedFalse
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Alpha")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: recruiterUuid, displayName: "NVTD Một", providerType: "hrp")],
            catalogCollaborators: [DirectEntryCatalogCollaborator(collaboratorId: "ctv_hoa", displayName: "Chị Hoa CTV", active: true)],
            supportsCollaborators: true,
            catalogLaborTypes: [DirectEntryCatalogLaborType(laborTypeKey: "SEASONAL", displayName: "Thời vụ", sortOrder: 10)]
        )

        // 1. Step 1 POST contract: flat scalars, gender "Khác" -> "OTHER", ISO dates, Header-only Idempotency-Key, NO Authorization / X-Client-Platform
        MockURLProtocol.resetRecordedUrls()
        createMode = "created"
        let directCreateRes = await service.createWorkerProfile(
            nationalId: "001234567890",
            displayName: "Nguyễn Văn Khác",
            dateOfBirth: "15/08/1995",
            gender: "Khác",
            phone: "0912345678",
            address: "Hà Nội",
            nationalIdIssuedAt: "20/10/2021",
            nationalIdIssuedPlace: "Cục CS QLHC",
            idempotencyKey: "idem-step1-fixed-001"
        )
        guard case .success(let createdRes, let createStatus) = directCreateRes else {
            XCTFail("Expected Step 1 createWorkerProfile to succeed")
            return
        }
        XCTAssertEqual(createStatus, 201)
        XCTAssertEqual(createdRes.outcome, "CREATED")
        XCTAssertTrue(createdRes.created)

        let step1Req = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.hasSuffix("/api/direct-entry/worker-profiles") && $0.method == "POST" }))
        XCTAssertEqual(Self.headerValue(step1Req.headers, name: "Idempotency-Key"), "idem-step1-fixed-001")
        XCTAssertNil(Self.headerValue(step1Req.headers, name: "Authorization"), "Must use cookie auth ONLY, never Authorization: Bearer")
        XCTAssertNil(Self.headerValue(step1Req.headers, name: "X-Client-Platform"), "Must NEVER send X-Client-Platform header")
        let step1Body = try XCTUnwrap(Self.parseJsonDictionary(step1Req.bodyString))
        XCTAssertEqual(step1Body["national_id"] as? String, "001234567890")
        XCTAssertEqual(step1Body["display_name"] as? String, "Nguyễn Văn Khác")
        XCTAssertEqual(step1Body["date_of_birth"] as? String, "1995-08-15")
        XCTAssertEqual(step1Body["gender"] as? String, "OTHER")
        XCTAssertEqual(step1Body["national_id_issued_at"] as? String, "2021-10-20")
        XCTAssertEqual(step1Body["national_id_issued_place"] as? String, "Cục CS QLHC")
        XCTAssertNil(step1Body["idempotency_key"], "Idempotency-Key must NEVER appear in JSON body")
        XCTAssertNil(step1Body["Idempotency-Key"], "Idempotency-Key must NEVER appear in JSON body")

        // 2. 2-device concurrent create returning `200 EXISTING_PROFILE` succeeds and advances cleanly to Step 2
        MockURLProtocol.resetRecordedUrls()
        createMode = "existing_2device"
        attachMode = "ok"
        let row2DevId = try XCTUnwrap(vm.newWorkerDraftRows.first?.rowId)
        vm.updateNewWorkerDraftRow(rowId: row2DevId) { row in
            row.lookupStatus = .notFound
            row.soCccd = "001234567890"
            row.hoTen = "Nguyễn Văn Hai Máy"
            row.gioiTinh = "Khác"
            row.ngaySinh = "15/08/1995"
            row.projectId = "proj-1"
            row.duAn = "Dự án Alpha"
            row.switchSourceMode(to: .ctv)
            row.recruiterId = recruiterUuid
            row.nguoiTuyen = "NVTD Một"
            row.collaboratorId = "ctv_hoa"
            row.collaboratorDisplayName = "Chị Hoa CTV"
            row.ngayVaoLam = "08/12/2026"
            row.trangThai = "Đang làm"
            row.soTaiKhoan = ""
            row.nganHang = ""
            row.bankAccountHolder = ""
        }
        await vm.lookupDirectEntryDraftCccd(rowId: row2DevId)
        await vm.submitNewWorkerDraftBatch()
        let createReqs2Dev = MockURLProtocol.recordedRequests().filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles") && $0.method == "POST" }
        let attachReqs2Dev = MockURLProtocol.recordedRequests().filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles/\(workerId1)/projects") && $0.method == "POST" }
        XCTAssertEqual(createReqs2Dev.count, 1)
        XCTAssertEqual(attachReqs2Dev.count, 1, "200 EXISTING_PROFILE on Step 1 MUST advance cleanly to Step 2 attach")
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("batch-commit") }))

        // Inspect Step 2 payload contract (flat employment_status, omitted payment, separate recruiter_id + collaborator_id + provider_type="ctv", NO stage IDs)
        let attachReq = try XCTUnwrap(attachReqs2Dev.first)
        XCTAssertNotNil(Self.headerValue(attachReq.headers, name: "Idempotency-Key"))
        XCTAssertNil(Self.headerValue(attachReq.headers, name: "Authorization"))
        XCTAssertNil(Self.headerValue(attachReq.headers, name: "X-Client-Platform"))
        let attachBody = try XCTUnwrap(Self.parseJsonDictionary(attachReq.bodyString))
        XCTAssertEqual(attachBody["employment_status"] as? String, "ON")
        XCTAssertEqual(attachBody["provider_type"] as? String, "ctv")
        XCTAssertEqual(attachBody["recruiter_id"] as? String, recruiterUuid)
        XCTAssertEqual(attachBody["collaborator_id"] as? String, "ctv_hoa")
        XCTAssertNil(attachBody["portrait_stage_id"])
        XCTAssertNil(attachBody["document_stage_ids"])
        XCTAssertNil(attachBody["idempotency_key"])
        let payObj = try XCTUnwrap(attachBody["payment"] as? [String: Any])
        XCTAssertEqual(payObj["state"] as? String, "omitted")
        XCTAssertEqual(Set(payObj.keys), ["state"], "payment with state != 'provided' MUST omit all bank fields")

        // Also verify `payment` with only `bank_id` (empty account/name/holder) downgrades to `omitted`
        MockURLProtocol.resetRecordedUrls()
        _ = await service.attachWorkerProfileToProject(
            workerId: workerId1,
            projectId: "proj-1",
            firstWorkDate: "08/12/2026",
            recruiterId: recruiterUuid,
            laborType: "SEASONAL",
            providerType: "hrp",
            employmentStatus: "UNCONFIRMED",
            payment: WorkerAttachPaymentInput(state: "provided", accountNumber: nil, bankId: "TCB", bankName: nil, accountHolderName: nil),
            idempotencyKey: "idem-bankonly-1"
        )
        let bankOnlyReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.hasSuffix("/projects") }))
        let bankOnlyBody = try XCTUnwrap(Self.parseJsonDictionary(bankOnlyReq.bodyString))
        let bankOnlyPay = try XCTUnwrap(bankOnlyBody["payment"] as? [String: Any])
        XCTAssertEqual(bankOnlyPay["state"] as? String, "omitted")
        XCTAssertEqual(Set(bankOnlyPay.keys), ["state"])

        // 3. Step 1b PATCH: omits `national_id`, handles 403 WORKER_CCCD_IMMUTABLE_IN_INTAKE & 409 VERSION_CONFLICT preserving unsaved edits
        MockURLProtocol.resetRecordedUrls()
        patchMode = "cccd_immutable"
        let patchWithNid = await service.patchWorkerProfile(
            workerId: workerId1,
            expectedVersion: 2,
            patch: ["national_id": "099999999999", "phone": "0977666555"],
            idempotencyKey: "idem-patch-1"
        )
        if case .success = patchWithNid { XCTFail("Expected 403 WORKER_CCCD_IMMUTABLE_IN_INTAKE failure") }
        let rawPatchReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.method == "PATCH" }))
        let rawPatchBody = try XCTUnwrap(Self.parseJsonDictionary(rawPatchReq.bodyString))
        XCTAssertEqual(rawPatchBody["expected_version"] as? Int, 2)
        let innerPatch = try XCTUnwrap(rawPatchBody["patch"] as? [String: Any])
        XCTAssertNil(innerPatch["national_id"], "Step 1b PATCH MUST strictly omit national_id")
        XCTAssertEqual(innerPatch["phone"] as? String, "0977666555")

        // ViewModel Step 1b: 403 & 409 VERSION_CONFLICT version refresh preserving unsaved edited fields
        let editRow = NewWorkerEntryDraft(
            hoTen: "Nguyễn Văn Khác",
            soCccd: "001234567890",
            sdt: "0912345678",
            workerId: workerId1,
            workerCode: "NLD-2026-000101",
            profileVersion: 2,
            lookupStatus: .existing,
            lookupProfile: WorkerProfileSummary(
                workerId: workerId1,
                workerCode: "NLD-2026-000101",
                displayName: "Nguyễn Văn Khác",
                phone: "0912345678",
                version: 2
            )
        )
        let editRowId = editRow.rowId
        vm.newWorkerDraftRows = [editRow]
        let unsavedInput = WorkerProfilePersonalEditInput(
            displayName: "Nguyễn Văn Khác",
            phone: "0988777666"
        )
        patchMode = "cccd_immutable"
        let ok403 = await vm.patchIntakeWorkerProfile(rowId: editRowId, input: unsavedInput)
        XCTAssertFalse(ok403)
        XCTAssertNotNil(vm.intakeProfileEditError)

        patchMode = "version_conflict"
        let ok409 = await vm.patchIntakeWorkerProfile(rowId: editRowId, input: unsavedInput)
        XCTAssertFalse(ok409)
        XCTAssertEqual(vm.newWorkerDraftRows[0].profileVersion, 3, "409 VERSION_CONFLICT MUST refresh version to v3")
        XCTAssertNotNil(vm.intakeProfileEditConflictBanner)
        XCTAssertEqual(unsavedInput.phone, "0988777666", "Unsaved user edits must remain intact for retry")
        XCTAssertEqual(vm.newWorkerDraftRows[0].sdt, "0912345678", "Draft row must not clobber user state during conflict refresh")
        XCTAssertNil(vm.newWorkerDraftRows[0].patchIdempotencyKey, "409 clears stale patch key so resubmit sends fresh key")

        // 4. Sticky Idempotency-Key: timeout retry reuses EXACT same key; editing payload rotates key; DirectEntryDraftStore persists Phase 4 fields
        MockURLProtocol.resetRecordedUrls()
        createMode = "timeout_once"
        createTimeoutFired = false
        attachMode = "timeout_once"
        attachTimeoutFired = false

        let stickyRow = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Lê Văn Bền",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            noiCapCccd: "Cục CS QLHC",
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            lookupStatus: .notFound
        )
        vm.newWorkerDraftRows = [stickyRow]

        // Attempt 1: Step 1 times out -> row stays in draft with sticky createIdempotencyKey
        await vm.submitNewWorkerDraftBatch()
        let firstCreateKey = try XCTUnwrap(vm.newWorkerDraftRows.first?.createIdempotencyKey)
        // Persist & rehydrate via DirectEntryDraftStore (including `.loading` -> `.idle` reset and legacy JSON decode)
        var persistRow = vm.newWorkerDraftRows[0]
        persistRow.workerId = nil
        persistRow.workerCode = "NLD-PERSIST"
        persistRow.profileVersion = 2
        persistRow.patchIdempotencyKey = "patch-persist-1"
        persistRow.attachIdempotencyKey = "attach-persist-1"
        persistRow.lookupStatus = .loading
        DirectEntryDraftStore.save([persistRow], forUserId: "u-p4-flow", defaults: ctx.testDefaults)
        let restoredRows = DirectEntryDraftStore.load(forUserId: "u-p4-flow", defaults: ctx.testDefaults)
        XCTAssertEqual(restoredRows.count, 1)
        XCTAssertEqual(restoredRows[0].createIdempotencyKey, firstCreateKey)
        XCTAssertEqual(restoredRows[0].patchIdempotencyKey, "patch-persist-1")
        XCTAssertEqual(restoredRows[0].attachIdempotencyKey, "attach-persist-1")
        XCTAssertEqual(restoredRows[0].workerCode, "NLD-PERSIST")
        XCTAssertEqual(restoredRows[0].profileVersion, 2)
        XCTAssertEqual(restoredRows[0].noiCapCccd, "Cục CS QLHC")
        XCTAssertEqual(restoredRows[0].lookupStatus, .idle, ".loading MUST reset to .idle on decode")

        // Backwards-compatible legacy NewWorkerEntryDraft JSON (missing all Phase 4 keys)
        let legacyJson = #"{"rowId":"legacy-r1","projectId":"proj-1","duAn":"Dự án A","providerType":"hrp","recruiterId":"rec-1","nguoiTuyen":"NV1","laborTypeKey":"SEASONAL","nganhNghe":"Thời vụ","ngayVaoLam":"01/12/2026","trangThai":"Đang làm","soCccd":"001234567890","hoTen":"Hồ Sơ Cũ","gioiTinh":"Nam","sdt":"","queQuan":"","ngaySinh":"","ngayCap":"","soTaiKhoan":"","bankAccountHolder":"","nganHang":"","ghiChu":"","quanLy":"","contractFiles":[]}"#
        let decodedLegacy = try JSONDecoder().decode(NewWorkerEntryDraft.self, from: Data(legacyJson.utf8))
        XCTAssertEqual(decodedLegacy.rowId, "legacy-r1")
        XCTAssertEqual(decodedLegacy.lookupStatus, .idle)
        XCTAssertNil(decodedLegacy.workerId)
        XCTAssertEqual(decodedLegacy.noiCapCccd, "")

        // Attempt 2 (same payload): Step 1 retries with EXACT same Idempotency-Key, succeeds, then Step 2 times out
        await vm.submitNewWorkerDraftBatch()
        let createReqsSticky = MockURLProtocol.recordedRequests().filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles") && $0.method == "POST" }
        XCTAssertEqual(createReqsSticky.count, 2)
        XCTAssertEqual(
            Self.headerValue(createReqsSticky[0].headers, name: "Idempotency-Key"),
            Self.headerValue(createReqsSticky[1].headers, name: "Idempotency-Key"),
            "Timeout retry MUST reuse exact same Step 1 Idempotency-Key"
        )
        let firstAttachKey = try XCTUnwrap(vm.newWorkerDraftRows.first?.attachIdempotencyKey)

        // Edit payload before retrying Step 2 -> MUST rotate attach Idempotency-Key
        vm.updateNewWorkerDraftRow(rowId: stickyRow.rowId) { row in
            row.ghiChu = "Ghi chú đã thay đổi payload"
        }
        attachMode = "ok"
        await vm.submitNewWorkerDraftBatch()
        let attachReqsSticky = MockURLProtocol.recordedRequests().filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles/\(workerId1)/projects") && $0.method == "POST" }
        XCTAssertEqual(attachReqsSticky.count, 2)
        XCTAssertEqual(Self.headerValue(attachReqsSticky[0].headers, name: "Idempotency-Key"), firstAttachKey)
        XCTAssertNotEqual(
            Self.headerValue(attachReqsSticky[0].headers, name: "Idempotency-Key"),
            Self.headerValue(attachReqsSticky[1].headers, name: "Idempotency-Key"),
            "Editing payload MUST rotate Idempotency-Key"
        )

        // 5. Conflict matrix: 409 WORKER_IDENTITY_REVIEW_REQUIRED role-aware guidance
        MockURLProtocol.resetRecordedUrls()
        createMode = "created"
        attachMode = "review_required"
        let holdRow = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Phạm Văn Hold",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            workerId: workerId1,
            lookupStatus: .existing
        )
        vm.newWorkerDraftRows = [holdRow]
        vm.currentUser?.canManageWorkerReviewHolds = false
        await vm.submitNewWorkerDraftBatch()
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .needsReconciliation)
        XCTAssertTrue((vm.directEntryRowErrors[holdRow.rowId] ?? "").contains("Liên hệ Admin/Quản lý"))

        vm.currentUser?.canManageWorkerReviewHolds = true
        vm.updateNewWorkerDraftRow(rowId: holdRow.rowId) { $0.lookupStatus = .existing }
        await vm.submitNewWorkerDraftBatch()
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .needsReconciliation)
        XCTAssertTrue((vm.directEntryRowErrors[holdRow.rowId] ?? "").contains("Web BI"))

        // 6. Multi-row sequential submit: partial failure removes succeeded row 1, keeps failed row 2, NEVER calls /batch-commit
        MockURLProtocol.resetRecordedUrls()
        createMode = "created"
        attachMode = "partial_fail_w2"
        let multiRow1 = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "NLĐ Thành Công",
            soCccd: "001234567891",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            lookupStatus: .notFound
        )
        let multiRow2 = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "NLĐ Trùng Đợt",
            soCccd: "001234567892",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            lookupStatus: .notFound
        )
        vm.newWorkerDraftRows = [multiRow1, multiRow2]
        await vm.submitNewWorkerDraftBatch()

        XCTAssertEqual(vm.newWorkerDraftRows.count, 1, "Succeeded row 1 MUST be removed; failed row 2 MUST stay in draft")
        XCTAssertEqual(vm.newWorkerDraftRows[0].rowId, multiRow2.rowId)
        XCTAssertNotNil(vm.directEntryRowErrors[multiRow2.rowId])
        XCTAssertTrue(vm.bannerIsError)
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("batch-commit") }), "Phase 4 MUST NEVER call /batch-commit")
    }

    @MainActor
    func testPhase4ZeroCccdInUrlSmartSearchEmployeeCodeRegexAdditiveModelsAndPrivilegedEdit() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let workerUuid12 = "33333333-3333-4333-8333-000000000012"
        let workerUuid9 = "33333333-3333-4333-8333-000000000009"

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"

            if path == "/api/direct-entry/worker-profiles/search" && method == "POST" {
                let bodyObj = Self.parseJsonDictionary(String(data: req.httpBody ?? Data(), encoding: .utf8) ?? "") ?? [:]
                let q = bodyObj["query"] as? String ?? ""
                let wid = q == "123456789" ? workerUuid9 : workerUuid12
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "items": [
                        {
                          "worker_id": "\(wid)",
                          "worker_code": "NLD-2026-000123",
                          "display_name": "Nguyễn Văn Định Danh",
                          "matched_via": "NATIONAL_ID"
                        }
                      ],
                      "total": 1,
                      "page_size": 20,
                      "offset": 0
                    }
                    """
                )
            }

            if path == "/api/direct-entry/workers" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "items": [
                        {
                          "entry_id": "ent-p4-1",
                          "employee_code": "hrp-2026-000123",
                          "worker_id": "\(workerUuid12)",
                          "worker_code": "NLD-2026-000123",
                          "worker_profile_version": 3,
                          "display_name": "Nguyễn Văn Định Danh",
                          "employment_status": "ON",
                          "intake_confirmation_status": "PENDING",
                          "intake_confirmed_at": null,
                          "transfer_source_entry_id": "ent-src-0",
                          "inherited_from_entry_id": "ent-orig-0"
                        }
                      ],
                      "total": 1,
                      "has_more": false
                    }
                    """
                )
            }

            if path == "/api/direct-entry/worker-profiles/\(workerUuid12)" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "profile": {
                        "worker_id": "\(workerUuid12)",
                        "worker_code": "NLD-2026-000123",
                        "display_name": "Nguyễn Văn Định Danh",
                        "national_id": "001234567890",
                        "phone": "0911222333",
                        "version": 3,
                        "cccd_locked": false,
                        "allowed_actions": {
                          "can_intake_edit": false,
                          "can_privileged_edit": true,
                          "can_privileged_edit_cccd": true,
                          "can_attach_project": true
                        },
                        "episodes": [
                          {
                            "entry_id": "ent-p4-1",
                            "employee_code": "hrp-2026-000123",
                            "project_id": "proj-1",
                            "project_name": "Dự án Alpha",
                            "first_work_date": "2026-12-01",
                            "employment_status": "ON"
                          }
                        ],
                        "revisions": [
                          {
                            "revision_id": "rev-1",
                            "version": 2,
                            "source_flow": "PRIVILEGED_EDIT",
                            "actor_display_name": "Admin HRP",
                            "changed_fields": ["phone"],
                            "before_snapshot": { "phone": "0900000000" },
                            "after_snapshot": { "phone": "0911222333" },
                            "reason_note": "Cập nhật SĐT theo xác nhận của NLĐ",
                            "created_at": "2026-12-07T09:30:00Z"
                          }
                        ]
                      }
                    }
                    """
                )
            }

            if path == "/api/direct-entry/worker-profiles/\(workerUuid12)/privileged-edit" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "worker_id": "\(workerUuid12)",
                      "version": 4,
                      "changed_fields": ["phone"],
                      "synced_entry_count": 2,
                      "profile": {
                        "worker_id": "\(workerUuid12)",
                        "worker_code": "NLD-2026-000123",
                        "display_name": "Nguyễn Văn Định Danh",
                        "phone": "0988999000",
                        "version": 4
                      }
                    }
                    """
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "phase4.search")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-p4-search",
            username: "admin.search",
            fullName: "Admin Tìm Kiếm",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["all"]
        )
        vm.isAuthenticated = true
        vm.selectedWorkerScope = "all"

        // 1. 12-digit CCCD search -> POST /worker-profiles/search + GET /workers?worker_id=<uuid> with ZERO CCCD in any URL
        MockURLProtocol.resetRecordedUrls()
        vm.workerSearchQuery = "001234567890"
        await vm.loadWorkers(resetPage: true, force: true)
        let urls12 = MockURLProtocol.recordedUrls()
        XCTAssertTrue(urls12.contains(where: { $0.contains("/api/direct-entry/worker-profiles/search") }))
        XCTAssertTrue(urls12.contains(where: { $0.contains("/api/direct-entry/workers") && $0.contains("worker_id=\(workerUuid12)") }))
        XCTAssertFalse(urls12.contains(where: { $0.contains("001234567890") }), "ZERO recorded URLs may contain raw 12-digit CCCD")

        // 2. 9-digit CMND search -> POST /worker-profiles/search + GET /workers?worker_id=<uuid> with ZERO CMND in any URL
        MockURLProtocol.resetRecordedUrls()
        vm.workerSearchQuery = "123456789"
        await vm.loadWorkers(resetPage: true, force: true)
        let urls9 = MockURLProtocol.recordedUrls()
        XCTAssertTrue(urls9.contains(where: { $0.contains("/api/direct-entry/worker-profiles/search") }))
        XCTAssertTrue(urls9.contains(where: { $0.contains("/api/direct-entry/workers") && $0.contains("worker_id=\(workerUuid9)") }))
        XCTAssertFalse(urls9.contains(where: { $0.contains("123456789") }), "ZERO recorded URLs may contain raw 9-digit CMND")

        // 3. Text, NLD-, and hrp- searches -> go directly to GET /workers?search= (NEVER /worker-profiles/search)
        for query in ["Nguyễn Văn A", "NLD-2026-000123", "hrp-2026-000123"] {
            MockURLProtocol.resetRecordedUrls()
            vm.workerSearchQuery = query
            await vm.loadWorkers(resetPage: true, force: true)
            let qUrls = MockURLProtocol.recordedUrls()
            XCTAssertFalse(qUrls.contains(where: { $0.contains("/api/direct-entry/worker-profiles/search") }), "Query '\(query)' must NOT call /worker-profiles/search")
            XCTAssertTrue(qUrls.contains(where: { $0.contains("/api/direct-entry/workers") && $0.contains("search=") }))
        }

        // 4. `hrp-2026-000123` regex validation (accepts 4-digit prefix + 6-digit seq; rejects malformed)
        let baselineEntry = WorkerEntryDetail(
            entryId: "ent-regex-1",
            projectId: "proj-1",
            firstWorkDate: "2026-12-01",
            employeeCode: "hrp-1126-000001",
            recruiterId: "11111111-1111-4111-8111-111111111111",
            laborType: "SEASONAL",
            displayName: "Nguyễn Văn A"
        )
        var codeForm = DirectEntryService.buildDirectEditFormInput(from: baselineEntry)
        codeForm.maNld = "hrp-2026-000123"
        XCTAssertNil(DirectEntryService.validateDirectEditFormFields(baseline: baselineEntry, input: codeForm)["employee_code"])
        for invalidCode in ["hrp-26-000123", "NLD-2026-000123", "hrp-2026-123", "abc-2026-000123"] {
            codeForm.maNld = invalidCode
            XCTAssertNotNil(
                DirectEntryService.validateDirectEditFormFields(baseline: baselineEntry, input: codeForm)["employee_code"],
                "Malformed employee code '\(invalidCode)' must be rejected"
            )
        }

        // 5. Additive WorkerItem & WorkerEntryDetail fields + separate ON+PENDING / ON+CONFIRMED / OFF gray / UNCONFIRMED badges
        let parsedWorker = MiniBiRepository.parseWorkerItem([
            "entry_id": "ent-p4-1",
            "employee_code": "hrp-2026-000123",
            "worker_id": workerUuid12,
            "worker_code": "NLD-2026-000123",
            "worker_profile_version": 3,
            "display_name": "Nguyễn Văn Định Danh",
            "employment_status": "UNCONFIRMED",
            "intake_confirmation_status": "PENDING",
            "intake_confirmed_at": "2026-12-08T01:00:00Z",
            "transfer_source_entry_id": "ent-src-0",
            "inherited_from_entry_id": "ent-orig-0"
        ])
        XCTAssertEqual(parsedWorker.workerId, workerUuid12)
        XCTAssertEqual(parsedWorker.workerCode, "NLD-2026-000123")
        XCTAssertEqual(parsedWorker.workerProfileVersion, 3)
        XCTAssertEqual(parsedWorker.intakeConfirmationStatus, "PENDING")
        XCTAssertEqual(parsedWorker.intakeConfirmedAt, "2026-12-08T01:00:00Z")
        XCTAssertEqual(parsedWorker.transferSourceEntryId, "ent-src-0")
        XCTAssertEqual(parsedWorker.inheritedFromEntryId, "ent-orig-0")
        XCTAssertEqual(parsedWorker.trangThai, "Đang chờ việc")
        XCTAssertTrue(parsedWorker.isPendingIntakeConfirmation)

        let parsedDetail = DirectEntryService.parseWorkerEntryDetail([
            "entry": [
                "entry_id": "ent-p4-1",
                "employee_code": "hrp-2026-000123",
                "worker_id": workerUuid12,
                "worker_code": "NLD-2026-000123",
                "worker_profile_version": 3,
                "employment_status": "UNCONFIRMED",
                "intake_confirmation_status": "CONFIRMED",
                "intake_confirmed_at": "2026-12-08T02:00:00Z",
                "transfer_source_entry_id": "ent-src-0",
                "inherited_from_entry_id": "ent-orig-0",
                "documents": [
                    ["doc_type": "CCCD_FRONT", "has_file": true, "inherited_from_entry_id": "ent-orig-0"]
                ]
            ]
        ])
        XCTAssertEqual(parsedDetail.workerId, workerUuid12)
        XCTAssertEqual(parsedDetail.workerCode, "NLD-2026-000123")
        XCTAssertEqual(parsedDetail.workerProfileVersion, 3)
        XCTAssertEqual(parsedDetail.intakeConfirmationStatus, "CONFIRMED")
        XCTAssertEqual(parsedDetail.intakeConfirmedAt, "2026-12-08T02:00:00Z")
        XCTAssertEqual(parsedDetail.transferSourceEntryId, "ent-src-0")
        XCTAssertEqual(parsedDetail.inheritedFromEntryId, "ent-orig-0")
        XCTAssertEqual(parsedDetail.trangThaiLabel, "Đang chờ việc")
        XCTAssertEqual(parsedDetail.documents.first?.inheritedFromEntryId, "ent-orig-0")

        // Badge styles: ON+PENDING vs ON+CONFIRMED separate; OFF gray; UNCONFIRMED "Đang chờ việc"
        let onBadge = HrpWorkerStatusStyle.employment("ON")
        let pendingBadge = try XCTUnwrap(HrpWorkerStatusStyle.confirmation("PENDING"))
        let confirmedBadge = try XCTUnwrap(HrpWorkerStatusStyle.confirmation("CONFIRMED"))
        let offBadge = HrpWorkerStatusStyle.employment("OFF")
        let unconfirmedBadge = HrpWorkerStatusStyle.employment("UNCONFIRMED")
        XCTAssertEqual(onBadge.label, "Đang làm")
        XCTAssertEqual(pendingBadge.label, "Chờ xác nhận")
        XCTAssertEqual(pendingBadge.textColor, SemanticColors.warningText)
        XCTAssertEqual(confirmedBadge.label, "Đã xác nhận")
        XCTAssertEqual(confirmedBadge.textColor, SemanticColors.successText)
        XCTAssertEqual(offBadge.label, "Đã nghỉ")
        XCTAssertEqual(offBadge.textColor, SemanticColors.textSecondary)
        XCTAssertEqual(offBadge.backgroundColor, SemanticColors.surfaceMuted)
        XCTAssertEqual(unconfirmedBadge.label, "Đang chờ việc")

        // 6. Privileged edit requires non-empty `reason` + parses `revisions[]` from GET /worker-profiles/{id}?include_revisions=true
        await vm.loadWorkerProfileDetail(workerId: workerUuid12, includeRevisions: true)
        let loadedProfile = try XCTUnwrap(vm.selectedWorkerProfileDetail)
        XCTAssertEqual(loadedProfile.version, 3)
        XCTAssertEqual(loadedProfile.revisions?.count, 1)
        XCTAssertEqual(loadedProfile.revisions?.first?.version, 2)
        XCTAssertEqual(loadedProfile.revisions?.first?.sourceFlow, "PRIVILEGED_EDIT")
        XCTAssertEqual(loadedProfile.revisions?.first?.reasonNote, "Cập nhật SĐT theo xác nhận của NLĐ")
        XCTAssertEqual(loadedProfile.revisions?.first?.changedFields, ["phone"])
        XCTAssertEqual(loadedProfile.revisions?.first?.beforeSnapshot["phone"], "0900000000")
        XCTAssertEqual(loadedProfile.revisions?.first?.afterSnapshot["phone"], "0911222333")

        MockURLProtocol.resetRecordedUrls()
        let emptyReasonInput = WorkerProfilePrivilegedEditInput(
            displayName: loadedProfile.displayName,
            nationalId: loadedProfile.nationalId ?? "",
            phone: "0988999000",
            reason: "   "
        )
        let okEmptyReason = await vm.submitPrivilegedWorkerProfileEdit(
            workerId: workerUuid12,
            expectedVersion: 3,
            baseline: loadedProfile,
            input: emptyReasonInput
        )
        XCTAssertFalse(okEmptyReason)
        XCTAssertNotNil(vm.privilegedProfileEditError)
        XCTAssertTrue(MockURLProtocol.recordedUrls().isEmpty, "Empty reason MUST block privileged-edit before any network request")

        var validReasonInput = emptyReasonInput
        validReasonInput.reason = "Xác minh lại SĐT từ phiếu nhân sự"
        let okValidReason = await vm.submitPrivilegedWorkerProfileEdit(
            workerId: workerUuid12,
            expectedVersion: 3,
            baseline: loadedProfile,
            input: validReasonInput
        )
        XCTAssertTrue(okValidReason)
        let privReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/privileged-edit") }))
        XCTAssertNotNil(Self.headerValue(privReq.headers, name: "Idempotency-Key"))
        let privBody = try XCTUnwrap(Self.parseJsonDictionary(privReq.bodyString))
        XCTAssertEqual(privBody["expected_version"] as? Int, 3)
        XCTAssertEqual(privBody["reason"] as? String, "Xác minh lại SĐT từ phiếu nhân sự")
    }

    @MainActor
    func testPhase4TransferNotificationsUuidDeepLinkAndPmBForbidden403() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let notifUuid = "9f3e2d1c-4b5a-4c6d-8e7f-112233445566"
        let srcEntryId = "src-entry-uuid-001"
        let srcProjectId = "proj-source-alpha"
        var directoryForbiddenForPmB = false

        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            let method = req.httpMethod ?? "GET"

            if path == "/api/direct-entry/worker-profiles/notifications" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "unread_count": 1,
                      "items": [
                        {
                          "notification_id": "\(notifUuid)",
                          "event_key": "TRANSFER_PENDING_SOURCE_OFF",
                          "worker_id": "w-uuid-1",
                          "worker_display_name": "Nguyễn Văn Điều Chuyển",
                          "source_entry_id": "\(srcEntryId)",
                          "source_project_id": "\(srcProjectId)",
                          "source_project_name": "Dự án Nguồn Alpha",
                          "target_entry_id": "tgt-entry-uuid-002",
                          "target_project_id": "proj-target-beta",
                          "action_summary": "NLĐ vừa được gắn sang dự án mới, vui lòng xác nhận trạng thái nghỉ tại dự án nguồn.",
                          "deep_link_path": "/workers?entry_id=\(srcEntryId)",
                          "channel_state": "IN_APP",
                          "read_at": null,
                          "resolved_at": null,
                          "created_at": "2026-12-08T03:00:00Z"
                        }
                      ]
                    }
                    """
                )
            }

            if path == "/api/direct-entry/worker-profiles/notifications" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"updated_count":1}"#)
            }

            if path == "/api/direct-entry/workers" && method == "GET" {
                if directoryForbiddenForPmB {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 403,
                        json: #"{"ok":false,"error":{"code":"WORKER_DIRECTORY_DENIED","message":"Bạn không có quyền truy cập hồ sơ thuộc dự án nguồn này"}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "items": [
                        {
                          "entry_id": "\(srcEntryId)",
                          "employee_code": "hrp-2026-000777",
                          "display_name": "Nguyễn Văn Điều Chuyển",
                          "project_id": "\(srcProjectId)",
                          "project_display": "Dự án Nguồn Alpha",
                          "employment_status": "ON"
                        }
                      ],
                      "total": 1,
                      "has_more": false
                    }
                    """
                )
            }

            if path == "/api/direct-entry/entries/\(srcEntryId)" && method == "GET" {
                if directoryForbiddenForPmB {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 403,
                        json: #"{"ok":false,"error":{"code":"WORKER_DIRECTORY_DENIED","message":"Không có quyền xem chi tiết hồ sơ"}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "entry": {
                        "entry_id": "\(srcEntryId)",
                        "employee_code": "hrp-2026-000777",
                        "display_name": "Nguyễn Văn Điều Chuyển",
                        "project_id": "\(srcProjectId)",
                        "project_display": "Dự án Nguồn Alpha",
                        "employment_status": "ON"
                      }
                    }
                    """
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "phase4.notif")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-pm-a",
            username: "pm.alpha",
            fullName: "PM Alpha",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["managed", "recruited"]
        )
        vm.isAuthenticated = true

        // 1. Dead SSE stream is disabled (0 calls to /api/notifications/stream)
        let notifSvc = NotificationService(httpClient: ctx.client)
        notifSvc.startSseStream { _ in }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/notifications/stream") }))

        // 2. Fetch transfer notifications -> exact UUID preserved
        await vm.refreshTransferNotifications()
        XCTAssertEqual(vm.transferNotifications.count, 1)
        XCTAssertEqual(vm.unreadTransferNotificationCount, 1)
        let item = try XCTUnwrap(vm.transferNotifications.first)
        XCTAssertEqual(item.notificationId, notifUuid)
        XCTAssertFalse(item.isRead)

        // 3. PM_A taps notification -> POST exact 1-key {notification_id}, GET /workers?scope=managed&project_id&entry_id, GET /entries/<src_entry_id>
        MockURLProtocol.resetRecordedUrls()
        await vm.handleTransferNotificationTap(item)
        let markReadReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/worker-profiles/notifications") && $0.method == "POST" }))
        let markReadBody = try XCTUnwrap(Self.parseJsonDictionary(markReadReq.bodyString))
        XCTAssertEqual(Set(markReadBody.keys), ["notification_id"])
        XCTAssertEqual(markReadBody["notification_id"] as? String, notifUuid)

        let deepLinkWorkersReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/api/direct-entry/workers") }))
        XCTAssertTrue(deepLinkWorkersReq.url.contains("scope=managed"))
        XCTAssertTrue(deepLinkWorkersReq.url.contains("project_id=\(srcProjectId)"))
        XCTAssertTrue(deepLinkWorkersReq.url.contains("entry_id=\(srcEntryId)"))
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/entries/\(srcEntryId)") }))
        XCTAssertEqual(vm.currentDestination, .workers)
        XCTAssertEqual(vm.selectedWorkerDetail?.maNld, srcEntryId)
        XCTAssertEqual(vm.unreadTransferNotificationCount, 0)

        // 4. Mark-all-read sends exact 1-key { "mark_all": true }
        MockURLProtocol.resetRecordedUrls()
        await vm.markAllTransferNotificationsRead()
        let markAllReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/worker-profiles/notifications") && $0.method == "POST" }))
        let markAllBody = try XCTUnwrap(Self.parseJsonDictionary(markAllReq.bodyString))
        XCTAssertEqual(Set(markAllBody.keys), ["mark_all"])
        XCTAssertEqual(markAllBody["mark_all"] as? Bool, true)

        // 5. PM_B receives 403 WORKER_DIRECTORY_DENIED -> clears stale selectedWorkerDetail & sets error banner
        directoryForbiddenForPmB = true
        vm.selectedWorkerDetail = WorkerItem(entryId: "stale-entry", maNld: "stale-entry", hoTen: "Hồ Sơ Cũ Không Được Lộ")
        let unreadCopy = WorkerTransferNotificationItem(
            notificationId: notifUuid,
            workerId: "w-uuid-1",
            workerDisplayName: "Nguyễn Văn Điều Chuyển",
            sourceEntryId: srcEntryId,
            sourceProjectId: srcProjectId,
            sourceProjectName: "Dự án Nguồn Alpha",
            readAt: nil
        )
        await vm.handleTransferNotificationTap(unreadCopy)
        XCTAssertNil(vm.selectedWorkerDetail, "403 WORKER_DIRECTORY_DENIED MUST NOT expose stale worker detail")
        XCTAssertNil(vm.activeTransferDeepLinkEntryId)
        XCTAssertFalse((vm.transferDeepLinkErrorBanner ?? "").isEmpty)
        XCTAssertTrue(vm.bannerIsError)
    }

    func testPhase4OverviewHiredInPeriodCountAndVietnamDateFormatting() throws {
        // 1. Overview parser separates `kpi.hired_in_period_count` from `eligible_episode_total`
        let payloadWithKpiHired: [String: Any] = [
            "ok": true,
            "data": [
                "meta": [
                    "as_of_date": "2026-12-08",
                    "from_date": "2026-12-01",
                    "to_date": "2026-12-08",
                    "is_period_filtered": true,
                    "audience_kind": "team",
                    "granted_scopes": ["team"]
                ],
                "kpi": [
                    "hired_in_period_count": 17,
                    "eligible_episode_total": 65,
                    "working_count": 50,
                    "waiting_count": 5,
                    "left_count": 10
                ],
                "hiring_pace": [
                    "total_hired": 17
                ]
            ]
        ]
        let parsed = try XCTUnwrap(
            WorkReportsAndReportingService.parseOverviewAggregationResponse(
                payloadWithKpiHired,
                startDate: "2026-12-01",
                endDate: "2026-12-08"
            )
        )
        XCTAssertEqual(parsed.snapshot.totalProfiles, 65)
        XCTAssertEqual(parsed.snapshot.hiredInPeriodCount, 17)
        XCTAssertEqual(parsed.snapshot.resolvedHiredInPeriodCount, 17)
        XCTAssertEqual(parsed.legacyOverview.kpis.newCount, 17)

        // Fallback to `totalProfiles` when both `hired_in_period_count` and `hiring_pace.total_hired` are absent
        let snapshotNoHired = GeneralOverviewSnapshot(totalProfiles: 42, hiredInPeriodCount: nil)
        XCTAssertEqual(snapshotNoHired.resolvedHiredInPeriodCount, 42)

        // 2. `HrpDateFormatting` dd/MM/yyyy <-> YYYY-MM-DD in Asia/Ho_Chi_Minh with zero 1-day UTC shift
        XCTAssertEqual(HrpDateFormatting.isoToDisplay("2026-12-08"), "08/12/2026")
        XCTAssertEqual(HrpDateFormatting.isoToDisplay("", placeholder: "—"), "—")
        XCTAssertEqual(HrpDateFormatting.displayToIso("08/12/2026"), "2026-12-08")
        XCTAssertEqual(HrpDateFormatting.displayToIso("8/5/2026"), "2026-05-08")
        XCTAssertEqual(HrpDateFormatting.displayToIso("2026-12-08"), "2026-12-08")

        // Critical edge case: `2026-12-08T00:00:00+07:00` == `2026-12-07T17:00:00Z` (must stay 08/12/2026, NEVER 07/12/2026!)
        XCTAssertEqual(HrpDateFormatting.isoToDisplay("2026-12-08T00:00:00+07:00"), "08/12/2026")
        XCTAssertEqual(HrpDateFormatting.isoToDisplay("2026-12-07T17:05:00Z"), "08/12/2026")

        let isoParser = ISO8601DateFormatter()
        let vnMidnightDate = try XCTUnwrap(isoParser.date(from: "2026-12-08T00:05:00+07:00"))
        XCTAssertEqual(HrpDateFormatting.dateToIso(vnMidnightDate), "2026-12-08", "00:05 +07:00 must NOT shift back to 2026-12-07 in UTC")
        XCTAssertEqual(HrpDateFormatting.dateToDisplay(vnMidnightDate), "08/12/2026")
    }

    @MainActor
    func testPhase4Html404ProductionFallbackAndPerBaseUrlCapabilityCacheIsolation() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let html404Body = Data("<!doctype html><html><body><h1>404 Not Found</h1></body></html>".utf8)
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let host = (url.host ?? "").lowercased()
            let path = url.path

            // Production host `bi.hrpartner.vn` returns HTML 404 on all Phase 4 `/worker-profiles/*` routes
            if host == "bi.hrpartner.vn" && path.hasPrefix("/api/direct-entry/worker-profiles") {
                let resp = HTTPURLResponse(
                    url: url,
                    statusCode: 404,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "text/html; charset=utf-8"]
                )!
                return (resp, html404Body)
            }

            if host == "bi.hrpartner.vn" && path == "/api/direct-entry/check-duplicates" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"duplicates":[]}"#)
            }

            if host == "bi.hrpartner.vn" && path == "/api/direct-entry/batches/full-profile" {
                return Self.makeJsonResponse(req, statusCode: 201, json: #"{"ok":true,"batch_id":888,"created_count":1,"entries":[]}"#)
            }

            if host == "bi.hrpartner.vn" && path == "/api/direct-entry/workers" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"items":[{"entry_id":"legacy-e1","employee_code":"hrp-2026-000888","display_name":"NLĐ Prod Legacy","employment_status":"ON"}],"total":1,"has_more":false}"#
                )
            }

            // UAT host `bi.x-ai.click` supports Phase 4 `/worker-profiles/*`
            if host == "bi.x-ai.click" && path == "/api/direct-entry/worker-profiles/lookup" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "status": "EXISTING_PROFILE",
                      "national_id": "001234567890",
                      "profile": {
                        "worker_id": "uat-worker-uuid-1",
                        "worker_code": "NLD-2026-000999",
                        "display_name": "NLĐ UAT",
                        "version": 1
                      }
                    }
                    """
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let prodClient = makeMockHttpClientForHost("https://bi.hrpartner.vn")
        let prodService = DirectEntryService(httpClient: prodClient)
        let prodKeychain = KeychainStore(serviceName: "com.aistudio.minibi.prod404.\(UUID().uuidString)")
        let prodRepo = MiniBiRepository(httpClient: prodClient, keychain: prodKeychain)
        let suiteName = "com.aistudio.minibi.prod404.drafts.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let prodVm = MiniBiViewModel(
            repository: prodRepo,
            directEntryService: prodService,
            workReportsService: WorkReportsAndReportingService(httpClient: prodClient),
            notificationService: NotificationService(httpClient: prodClient),
            draftStoreDefaults: testDefaults
        )
        prodVm.currentUser = MiniBiUser(
            id: "u-prod-404",
            username: "nv.prod",
            fullName: "NV Prod",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["all"]
        )
        prodVm.isAuthenticated = true
        prodVm.selectedWorkerScope = "all"
        prodVm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Prod")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: "11111111-1111-4111-8111-111111111111", displayName: "NVTD Prod", providerType: "hrp")]
        )

        // 1. Lookup on `bi.hrpartner.vn` hits HTML 404 -> falls back cleanly (NEVER `.notFound` or `.networkError`)
        let rowId = try XCTUnwrap(prodVm.newWorkerDraftRows.first?.rowId)
        prodVm.updateNewWorkerDraftRow(rowId: rowId) { row in
            row.projectId = "proj-1"
            row.duAn = "Dự án Prod"
            row.recruiterId = "11111111-1111-4111-8111-111111111111"
            row.nguoiTuyen = "NVTD Prod"
            row.soCccd = "001234567890"
            row.hoTen = "Nguyễn Văn Legacy"
            row.ngayVaoLam = "08/12/2026"
        }
        await prodVm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        XCTAssertTrue(prodService.isWorkerIdentityUnavailable)
        XCTAssertTrue(prodVm.isWorkerIdentityLegacyFallback)
        XCTAssertEqual(prodVm.newWorkerDraftRows[0].lookupStatus, .idle, "HTML 404 must NOT turn into .notFound or .networkError")
        XCTAssertNil(prodVm.newWorkerDraftRows[0].lookupErrorMessage)

        // 2. Submit falls back to legacy `POST /api/direct-entry/batches/full-profile` (`worker-profile/1.2`)
        await prodVm.submitNewWorkerDraftBatch()
        let fullProfileReq = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.url.contains("/api/direct-entry/batches/full-profile") }))
        let fullProfileBody = try XCTUnwrap(Self.parseJsonDictionary(fullProfileReq.bodyString))
        XCTAssertEqual(fullProfileBody["contract_version"] as? String, "worker-profile/1.2")

        // 3. 12-digit search falls back cleanly to `GET /api/direct-entry/workers?search=001234567890`
        MockURLProtocol.resetRecordedUrls()
        prodVm.workerSearchQuery = "001234567890"
        await prodVm.loadWorkers(resetPage: true, force: true)
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/direct-entry/workers") && $0.contains("search=001234567890") }))
        XCTAssertEqual(prodVm.workers.first?.hoTen, "NLĐ Prod Legacy")

        // 4. Transfer notifications hide silently with 0 error banner
        prodVm.dismissBanner()
        await prodVm.refreshTransferNotifications()
        XCTAssertTrue(prodVm.transferNotifications.isEmpty)
        XCTAssertEqual(prodVm.unreadTransferNotificationCount, 0)
        XCTAssertNil(prodVm.bannerMessage)

        // 5. Per-baseUrl cache isolation: `bi.x-ai.click` MUST remain unaffected by `bi.hrpartner.vn`'s cached 404!
        let uatClient = makeMockHttpClientForHost("https://bi.x-ai.click")
        let uatService = DirectEntryService(httpClient: uatClient)
        XCTAssertFalse(uatService.isWorkerIdentityUnavailable, "Another baseUrl must NOT inherit bi.hrpartner.vn's 404 cache")
        let uatLookup = await uatService.lookupWorkerProfile(nationalId: "001234567890")
        guard case .success(let uatResult, _) = uatLookup else {
            XCTFail("Expected bi.x-ai.click lookup to succeed independently of bi.hrpartner.vn 404 cache")
            return
        }
        XCTAssertEqual(uatResult.status, .existing)
        XCTAssertEqual(uatResult.profile?.workerCode, "NLD-2026-000999")
        XCTAssertTrue(prodService.isWorkerIdentityUnavailable, "bi.hrpartner.vn remains cached unavailable")
        XCTAssertFalse(uatService.isWorkerIdentityUnavailable, "bi.x-ai.click remains available")
    }

    // MARK: - v1.1.7 Parity Test Suite (All 7 Required Categories)

    // MARK: Category 1 — Auth Partner Closure (BREAKING #1)

    @MainActor
    func testV117Category1_AuthPartnerClosureLoginModeFailClosedAndPostLogin403() async throws {
        let cat1BaseUrl = "https://v117-cat1-\(UUID().uuidString.prefix(8).lowercased()).test"
        var capturedLoginBodies: [[String: Any]] = []
        var authSessionActorMode = "partner" // "partner" | "hrp"
        var authLoginActorMode = "partner"   // "partner" | "hrp"
        var homeResponseMode = "ok"          // "ok" | "403_account_not_available" | "403_login_mode_mismatch"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let path = url.path
            if url.absoluteString.hasPrefix(cat1BaseUrl), path == "/api/auth/login" {
                if let data = req.httpBody,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    capturedLoginBodies.append(json)
                }
                if authLoginActorMode == "partner" {
                    let resp = HTTPURLResponse(
                        url: url,
                        statusCode: 200,
                        httpVersion: "HTTP/1.1",
                        headerFields: [
                            "Content-Type": "application/json",
                            "Set-Cookie": "sb-access-token=partner-cookie-should-wipe; Path=/; HttpOnly"
                        ]
                    )!
                    let body = #"{"ok":true,"actor":{"app_user_id":"vnd-closed-1","username":"VND999","display_name":"Vendor Closed","partner_account":{"partner_kind":"VENDOR","partner_code":"VND999","account_state":"ACTIVE","must_change_password":false}}}"#
                    return (resp, Data(body.utf8))
                } else {
                    let resp = HTTPURLResponse(
                        url: url,
                        statusCode: 200,
                        httpVersion: "HTTP/1.1",
                        headerFields: [
                            "Content-Type": "application/json",
                            "Set-Cookie": "sb-access-token=hrp-token-v1; Path=/; HttpOnly"
                        ]
                    )!
                    let body = #"{"ok":true,"actor":{"app_user_id":"hrp-v117-1","username":"hrp.v117","display_name":"Nguyễn Nội Bộ","role":"USER","role_label":"Nhân sự","permissions":["entry_read","attendance_read"],"allowed_worker_tabs":["managed"]}}"#
                    return (resp, Data(body.utf8))
                }
            }
            if path == "/api/auth/session" || path == "/api/auth/me" {
                if authSessionActorMode == "partner" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"actor":{"app_user_id":"ctv-closed-1","username":"CTV888","display_name":"CTV Closed","partner_account":{"partner_kind":"COLLABORATOR","partner_code":"CTV888","account_state":"ACTIVE","must_change_password":false}}}"#
                    )
                } else {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"actor":{"app_user_id":"hrp-v117-1","username":"hrp.v117","display_name":"Nguyễn Nội Bộ","role":"USER","role_label":"Nhân sự","permissions":["entry_read","attendance_read"],"allowed_worker_tabs":["managed"]}}"#
                    )
                }
            }
            if path == "/api/auth/change-password" {
                let resp = HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: [
                        "Content-Type": "application/json",
                        "Set-Cookie": "sb-access-token=hrp-token-rotated; Path=/; HttpOnly"
                    ]
                )!
                return (resp, Data(#"{"ok":true}"#.utf8))
            }
            if path == "/api/auth/logout" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
            }
            if path == "/api/home/summary" {
                if homeResponseMode == "403_account_not_available" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 403,
                        json: #"{"ok":false,"error":{"code":"ACCOUNT_NOT_AVAILABLE","message":"Account disabled"}}"#
                    )
                }
                if homeResponseMode == "403_login_mode_mismatch" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 403,
                        json: #"{"ok":false,"error":{"code":"AUTH_LOGIN_MODE_MISMATCH","message":"Wrong mode"}}"#
                    )
                }
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "v117.cat1.auth", baseUrl: cat1BaseUrl)
        defer { ctx.cleanup() }
        XCTAssertEqual(ctx.client.baseUrl, cat1BaseUrl)
        let vm = ctx.viewModel
        let repo = ctx.repository
        let cookieUrl = URL(string: "\(ctx.client.baseUrl)/api/auth/login")!

        // 1. Saved login accounts filter legacy PARTNER entries & refuse saving .partner
        let legacyRaw: [[String: Any]] = [
            ["identifier": "vnd_old", "password": "pw1", "displayName": "Vendor Cũ", "role": "Vendor", "accountType": "PARTNER", "updatedAtEpochMs": 200],
            ["identifier": "hrp_ok", "password": "pw2", "displayName": "HRP Ok", "role": "Nhân sự", "accountKind": "hrp", "updatedAtEpochMs": 100]
        ]
        repo.keychain.setData(try JSONSerialization.data(withJSONObject: legacyRaw), forKey: "saved_login_accounts_v1")
        repo.keychain.setData(try JSONSerialization.data(withJSONObject: legacyRaw), forKey: "saved_partner_login_accounts_v1")
        repo.saveLoginAccount(identifier: "vnd_new", password: "pw3", displayName: "Vendor Mới", role: "Vendor", accountKind: .partner)
        XCTAssertTrue(repo.getSavedLoginAccounts(accountKind: .partner).isEmpty)
        XCTAssertEqual(repo.getSavedLoginAccounts(accountKind: .hrp).map(\.identifier), ["hrp_ok"])
        XCTAssertNil(repo.keychain.getData(forKey: "saved_partner_login_accounts_v1"))

        // 2. Fail-closed on bootstrapSession when /api/auth/session returns actor.partner_account != nil
        ctx.client.cookieStore.saveFromResponseHeaders(
            ["Set-Cookie": "sb-access-token=stale-partner-cookie; Path=/; HttpOnly"],
            for: cookieUrl
        )
        XCTAssertTrue(ctx.client.cookieStore.hasSessionCookie())
        MockURLProtocol.resetRecordedUrls()
        authSessionActorMode = "partner"
        await vm.bootstrapSession()

        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertFalse(ctx.client.cookieStore.hasSessionCookie(), "Partner cookie must be wiped on fail-closed bootstrap")
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])
        let bootstrapUrls = Self.recordedUrls(forBaseUrl: cat1BaseUrl)
        XCTAssertTrue(bootstrapUrls.contains(where: { $0.contains("/api/auth/logout") }), "Best-effort POST /api/auth/logout must fire; got \(bootstrapUrls)")
        XCTAssertFalse(
            bootstrapUrls.contains(where: { $0.contains("/api/home/") || $0.contains("/api/hrp-profiles/") || $0.contains("/api/crm/") }),
            "Fail-closed partner bootstrap must NEVER call /api/home, /api/hrp-profiles, or /api/crm; got \(bootstrapUrls)"
        )

        // 3. Fail-closed on performLogin when /api/auth/login returns actor.partner_account != nil (always sends login_mode:"hrp")
        MockURLProtocol.resetRecordedUrls()
        capturedLoginBodies.removeAll()
        authLoginActorMode = "partner"
        vm.loginIdentifierInput = "VND999"
        vm.loginPasswordInput = "partnerPass123"
        await vm.performLogin()

        XCTAssertEqual(capturedLoginBodies.last?["login_mode"] as? String, "hrp")
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertFalse(ctx.client.cookieStore.hasSessionCookie())
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])
        let partnerLoginUrls = Self.recordedUrls(forBaseUrl: cat1BaseUrl)
        XCTAssertTrue(partnerLoginUrls.contains(where: { $0.contains("/api/auth/logout") }), "Best-effort POST /api/auth/logout must fire; got \(partnerLoginUrls)")
        XCTAssertFalse(
            partnerLoginUrls.contains(where: { $0.contains("/api/home/") || $0.contains("/api/hrp-profiles/") || $0.contains("/api/crm/") }),
            "Fail-closed partner login must NEVER call /api/home, /api/hrp-profiles, or /api/crm; got \(partnerLoginUrls)"
        )

        // 4. HRP login succeeds with login_mode:"hrp", then post-login 403 ACCOUNT_NOT_AVAILABLE & AUTH_LOGIN_MODE_MISMATCH auto-sign out
        authLoginActorMode = "hrp"
        authSessionActorMode = "hrp"
        vm.loginIdentifierInput = "hrp.v117"
        vm.loginPasswordInput = "hrpPass1234"
        await vm.performLogin()
        XCTAssertEqual(capturedLoginBodies.last?["login_mode"] as? String, "hrp")
        XCTAssertTrue(vm.isAuthenticated)
        XCTAssertEqual(vm.currentUser?.id, "hrp-v117-1")

        // HRP submitChangePassword continues to work cleanly
        let cpRes = await vm.submitChangePassword(currentPassword: "hrpPass1234", newPassword: "hrpNewPass99", confirmPassword: "hrpNewPass99")
        XCTAssertEqual(cpRes, .success)
        XCTAssertTrue(vm.isAuthenticated)
        XCTAssertEqual(vm.currentUser?.id, "hrp-v117-1")

        // Post-login 403 ACCOUNT_NOT_AVAILABLE auto-signs out to Login
        homeResponseMode = "403_account_not_available"
        await vm.loadHomeSummary(fresh: true)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertFalse(ctx.client.cookieStore.hasSessionCookie())
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["ACCOUNT_NOT_AVAILABLE"])

        // Post-login 403 AUTH_LOGIN_MODE_MISMATCH auto-signs out to Login
        vm.currentUser = MiniBiUser(id: "hrp-v117-1", username: "hrp.v117", fullName: "Nguyễn Nội Bộ")
        vm.isAuthenticated = true
        ctx.client.cookieStore.saveFromResponseHeaders(["Set-Cookie": "sb-access-token=hrp-token-v2; Path=/; HttpOnly"], for: cookieUrl)
        homeResponseMode = "403_login_mode_mismatch"
        await vm.loadHomeSummary(fresh: true)
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertNil(vm.currentUser)
        XCTAssertFalse(ctx.client.cookieStore.hasSessionCookie())
        XCTAssertEqual(vm.loginErrorMessage, BackendHttpClient.codeMessagesVi["AUTH_LOGIN_MODE_MISMATCH"])
    }

    // MARK: Category 2 — Masked Phone PII Protection Across ALL 4 Edit Forms + CRM Dial Guard

    @MainActor
    func testV117Category2_MaskedPhonePiiProtectionAcrossAllFourEditFormsAndCrmDial() async throws {
        // 1. HrpMaskedPhone detection & formatting (including omitted phone_masked on /entries/[id] and /worker-profiles/search)
        XCTAssertTrue(HrpMaskedPhone.isMasked("09****4567", phoneMaskedFlag: false))
        XCTAssertTrue(HrpMaskedPhone.isMasked("0987654321", phoneMaskedFlag: true))
        XCTAssertTrue(HrpMaskedPhone.isMasked("****", phoneMaskedFlag: false))
        XCTAssertFalse(HrpMaskedPhone.isMasked("0987654321", phoneMaskedFlag: false))
        XCTAssertEqual(
            HrpMaskedPhone.readOnlyDisplay("09****4567", phoneMaskedFlag: false),
            "09****4567 (đã ẩn một phần)"
        )
        XCTAssertEqual(
            HrpMaskedPhone.readOnlyDisplay("0987654321", phoneMaskedFlag: false),
            "0987654321"
        )

        let entryWithOmittedFlag = DirectEntryService.parseWorkerEntryDetail([
            "entry_id": "entry-masked-1",
            "display_name": "Nguyễn Văn Ẩn",
            "phone": "09****4567",
            "version": 3
        ])
        XCTAssertTrue(entryWithOmittedFlag.phoneMasked, "/entries/[id] without phone_masked must still detect '*' masked phone")

        let searchHitWithOmittedFlag = DirectEntryService.parseWorkerSearchHit([
            "worker_id": "worker-masked-1",
            "display_name": "Nguyễn Văn Ẩn",
            "phone": "09****4567"
        ])
        XCTAssertTrue(searchHitWithOmittedFlag.phoneMasked, "/worker-profiles/search without phone_masked must still detect '*' masked phone")

        // Open direct-edit form input starts with blank phone on masked baseline
        let editInputFromMasked = DirectEntryService.buildDirectEditFormInput(from: entryWithOmittedFlag)
        XCTAssertEqual(editInputFromMasked.phone, "")

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path.contains("/api/direct-entry/worker-profiles/") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"worker_id":"worker-masked-1","version":4,"changed_fields":["display_name"],"profile":{"worker_id":"worker-masked-1","worker_code":"NLD-2026-000111","display_name":"Nguyễn Văn Ẩn","phone":"09****4567","phone_masked":true,"version":4}}"#
                )
            }
            if path == "/api/direct-entry/change-requests" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"change_request":{"id":"cr-1"}}"#)
            }
            if path.contains("/privileged-edit") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"entry":{"entry_id":"entry-masked-1","display_name":"Nguyễn Văn Ẩn","phone":"09****4567","version":4}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }

        let cat2BaseUrl = "https://v117-cat2-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(cat2BaseUrl)
        let directEntry = DirectEntryService(httpClient: client)

        // 2. Form 1: PATCH /api/direct-entry/worker-profiles/{id} — blank or masked input on masked baseline OMITS "phone" key
        MockURLProtocol.resetRecordedUrls()
        let patchBlankRes = await directEntry.patchWorkerProfile(
            workerId: "worker-masked-1",
            expectedVersion: 3,
            patch: ["display_name": "Nguyễn Văn Ẩn Mới", "phone": ""],
            idempotencyKey: UUID().uuidString.lowercased(),
            originalPhone: "09****4567",
            originalPhoneMasked: true
        )
        if case .failure(let msg, _, _, _) = patchBlankRes { XCTFail("Expected PATCH blank-on-masked to succeed: \(msg)") }
        let patchBlankReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat2BaseUrl).last)
        let patchBlankBody = try XCTUnwrap(Self.parseJsonDictionary(patchBlankReq.bodyString))
        let patchBlankInner = try XCTUnwrap(patchBlankBody["patch"] as? [String: Any])
        XCTAssertNil(patchBlankInner["phone"], "PATCH worker-profile MUST omit 'phone' key when blank on masked baseline")

        MockURLProtocol.resetRecordedUrls()
        let patchMaskedRes = await directEntry.patchWorkerProfile(
            workerId: "worker-masked-1",
            expectedVersion: 3,
            patch: ["display_name": "Nguyễn Văn Ẩn Mới", "phone": "09****4567"],
            idempotencyKey: UUID().uuidString.lowercased(),
            originalPhone: "09****4567",
            originalPhoneMasked: true
        )
        if case .failure(let msg, _, _, _) = patchMaskedRes { XCTFail("Expected PATCH masked-on-masked to succeed: \(msg)") }
        let patchMaskedBody = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat2BaseUrl).last).bodyString))
        let patchMaskedInner = try XCTUnwrap(patchMaskedBody["patch"] as? [String: Any])
        XCTAssertNil(patchMaskedInner["phone"], "PATCH worker-profile MUST omit 'phone' key when masked string passed on masked baseline")

        // Unmasked baseline receiving "*" MUST fail locally with WORKER_PHONE_INVALID (0 HTTP calls)
        MockURLProtocol.resetRecordedUrls()
        let patchInvalidStar = await directEntry.patchWorkerProfile(
            workerId: "worker-masked-1",
            expectedVersion: 3,
            patch: ["phone": "09****4567"],
            idempotencyKey: UUID().uuidString.lowercased(),
            originalPhone: "0987654321",
            originalPhoneMasked: false
        )
        guard case .failure(_, let patchErrStatus, let patchErrCode, _) = patchInvalidStar else {
            XCTFail("Expected WORKER_PHONE_INVALID on unmasked '*' phone")
            return
        }
        XCTAssertEqual(patchErrStatus, 400)
        XCTAssertEqual(patchErrCode, "WORKER_PHONE_INVALID")
        let patchStarUrls = Self.recordedUrls(forBaseUrl: cat2BaseUrl)
        XCTAssertTrue(patchStarUrls.isEmpty, "Unmasked '*' phone must fail locally with 0 HTTP calls; got \(patchStarUrls)")

        // 3. Form 2: POST /api/direct-entry/worker-profiles/{id}/privileged-edit — omits "phone" on masked baseline; rejects unmasked "*"
        MockURLProtocol.resetRecordedUrls()
        let privProfileRes = await directEntry.privilegedEditWorkerProfile(
            workerId: "worker-masked-1",
            expectedVersion: 3,
            patch: ["display_name": "Nguyễn Văn Privileged", "phone": ""],
            reason: "Cập nhật họ tên đúng CCCD",
            idempotencyKey: UUID().uuidString.lowercased(),
            originalPhone: "09****4567",
            originalPhoneMasked: true
        )
        if case .failure(let msg, _, _, _) = privProfileRes { XCTFail("Expected privileged-edit profile to succeed: \(msg)") }
        let privProfileBody = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat2BaseUrl).last).bodyString))
        let privProfilePatch = try XCTUnwrap(privProfileBody["patch"] as? [String: Any])
        XCTAssertNil(privProfilePatch["phone"], "Privileged profile edit MUST omit 'phone' key when blank on masked baseline")

        MockURLProtocol.resetRecordedUrls()
        let privProfileStarFail = await directEntry.privilegedEditWorkerProfile(
            workerId: "worker-masked-1",
            expectedVersion: 3,
            patch: ["phone": "09****4567"],
            reason: "Thử nhập dấu sao",
            idempotencyKey: UUID().uuidString.lowercased(),
            originalPhone: "0987654321",
            originalPhoneMasked: false
        )
        guard case .failure(_, _, let privProfileErrCode, _) = privProfileStarFail else {
            XCTFail("Expected WORKER_PHONE_INVALID on privileged profile edit with unmasked '*'")
            return
        }
        XCTAssertEqual(privProfileErrCode, "WORKER_PHONE_INVALID")
        let privProfileStarUrls = Self.recordedUrls(forBaseUrl: cat2BaseUrl)
        XCTAssertTrue(privProfileStarUrls.isEmpty, "Privileged profile edit with unmasked '*' must fire 0 HTTP calls; got \(privProfileStarUrls)")

        // 4. Form 3: POST /api/direct-entry/change-requests — strictly sends ["state": "omitted"] for masked phone
        var crInput = DirectEntryService.buildDirectEditFormInput(from: entryWithOmittedFlag)
        crInput.displayName = "Nguyễn Văn Đề Xuất"
        crInput.phone = ""
        MockURLProtocol.resetRecordedUrls()
        let crRes = await directEntry.submitChangeRequest(
            entryId: "entry-masked-1",
            expectedVersion: 3,
            baseline: entryWithOmittedFlag,
            input: crInput,
            reason: "Cập nhật họ tên theo giấy tờ",
            idempotencyKey: UUID().uuidString.lowercased()
        )
        if case .failure(let msg, _, _, _) = crRes { XCTFail("Expected change-request to succeed: \(msg)") }
        let crReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat2BaseUrl).last)
        let crBody = try XCTUnwrap(Self.parseJsonDictionary(crReq.bodyString))
        let crItems = try XCTUnwrap(crBody["items"] as? [[String: Any]])
        let crProposal = try XCTUnwrap(crItems.first?["proposal"] as? [String: Any])
        let crWd = try XCTUnwrap(crProposal["worker_details"] as? [String: Any])
        let crPhoneObj = try XCTUnwrap(crWd["phone"] as? [String: Any])
        XCTAssertEqual(crPhoneObj["state"] as? String, "omitted")
        XCTAssertNil(crPhoneObj["value"])

        // Even if input carries the masked string "09****4567", change-request still sends ["state": "omitted"]
        crInput.phone = "09****4567"
        let crPayloadMasked = DirectEntryService.buildChangeRequestPayload(
            entryId: "entry-masked-1",
            expectedVersion: 3,
            baseline: entryWithOmittedFlag,
            input: crInput,
            reason: "Cập nhật họ tên theo giấy tờ",
            idempotencyKey: UUID().uuidString.lowercased()
        )
        guard case .success(let crPayloadDict, _) = crPayloadMasked,
              let crItems2 = crPayloadDict["items"] as? [[String: Any]],
              let crProposal2 = crItems2.first?["proposal"] as? [String: Any],
              let crWd2 = crProposal2["worker_details"] as? [String: Any],
              let crPhone2 = crWd2["phone"] as? [String: Any] else {
            XCTFail("Expected change-request payload with omitted phone")
            return
        }
        XCTAssertEqual(crPhone2["state"] as? String, "omitted")

        // 5. Form 4: POST /api/direct-entry/entries/{id}/privileged-edit — strictly sends ["state": "omitted"]
        MockURLProtocol.resetRecordedUrls()
        let privEntryPatch: [String: Any] = [
            "worker_details": [
                "display_name": "Nguyễn Văn Direct",
                "phone": ["state": "intentionally_blank"]
            ]
        ]
        let privEntryRes = await directEntry.submitPrivilegedEdit(
            entryId: "entry-masked-1",
            expectedEntryVersion: 3,
            patch: privEntryPatch,
            reason: "Sửa tên hồ sơ",
            originalEmploymentStatus: "ON",
            originalPhone: "09****4567",
            originalPhoneMasked: true
        )
        if case .failure(let msg, _, _, _) = privEntryRes { XCTFail("Expected entry privileged-edit to succeed: \(msg)") }
        let privEntryReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat2BaseUrl).last)
        let privEntryBody = try XCTUnwrap(Self.parseJsonDictionary(privEntryReq.bodyString))
        let privEntryPatchSent = try XCTUnwrap(privEntryBody["patch"] as? [String: Any])
        let privEntryWdSent = try XCTUnwrap(privEntryPatchSent["worker_details"] as? [String: Any])
        let privEntryPhoneSent = try XCTUnwrap(privEntryWdSent["phone"] as? [String: Any])
        XCTAssertEqual(privEntryPhoneSent["state"] as? String, "omitted")

        // 6. startCrmPhoneCall refuses dialing masked phone (both phoneMasked flag & '*')
        let ctx = makeIsolatedAppContext(scopePrefix: "v117.cat2.dial")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "hrp-dial-1", username: "crm.agent", fullName: "CRM Agent")
        vm.isAuthenticated = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmAgent], canOperateLeads: true)

        let maskedLead = CrmCareCycleItem(
            careCycleId: "11111111-2222-4333-8444-555555555501",
            fullName: "Ứng viên Ẩn SĐT",
            primaryPhone: "09****4567",
            phoneMasked: true
        )
        vm.startCrmPhoneCall(lead: maskedLead, phone: "09****4567")
        XCTAssertNil(vm.crmPendingDialSession, "startCrmPhoneCall MUST refuse dialing a masked phone")

        let unmaskedLead = CrmCareCycleItem(
            careCycleId: "11111111-2222-4333-8444-555555555502",
            fullName: "Ứng viên Rõ SĐT",
            primaryPhone: "0987654321",
            phoneMasked: false
        )
        vm.startCrmPhoneCall(lead: unmaskedLead, phone: "0987654321")
        XCTAssertEqual(vm.crmPendingDialSession?.careCycleId, unmaskedLead.careCycleId)
        XCTAssertEqual(vm.crmPendingDialSession?.phoneNumber, "0987654321")
    }

    // MARK: Category 3 — Home Summary + Card 0 + Smart Quick-Launch + 503 Maintenance + dd/MM/yyyy

    @MainActor
    func testV117Category3_HomeSummaryCard0QuickLaunch503MaintenanceAndDateFormatting() async throws {
        // 1. Stub rejection: `{ "ok": true, "data": {} }` MUST fail cleanly
        let stubResult = HomeService.parseHomeSummaryResponse(["ok": true, "data": [:]])
        guard case .failure(_, _, let stubCode, _) = stubResult else {
            XCTFail("Expected empty stub home summary to be rejected")
            return
        }
        XCTAssertEqual(stubCode, "HOME_SUMMARY_INVALID")

        // 2. Full GET /api/home/summary + ?fresh=1 + Ranking (P0 -> card_bod_0pii 10_000 -> P1 -> P2) + card_attendance_self NEVER quiet + dd/MM/yyyy
        let fullSummaryJson = """
        {
          "ok": true,
          "data": {
            "generated_at": "2026-11-05T08:30:00.000+07:00",
            "today_vn": "2026-11-05",
            "actor": {
              "app_user_id": "hrp-home-1",
              "display_name": "Trần Quản Lý",
              "employee_code": "HRP0042"
            },
            "capabilities": {
              "has_recruitment_reporting_scope": true,
              "can_operate_crm": true,
              "can_direct_entry": true,
              "can_review_work_reports": true,
              "can_view_bod_0pii": true,
              "can_view_admin": true,
              "can_access_leave": true,
              "allowed_worker_tabs": ["managed", "recruited"]
            },
            "cards_status": {
              "profile_banner": "ok",
              "card_crm_operate": "ok",
              "card_recruit_ops": "ok",
              "card_manager_people": "ok",
              "card_attendance_self": "ok",
              "card_admin": "ok",
              "card_bod_0pii": "ok"
            },
            "profile_banner": {
              "profile_state": "LINKED",
              "read_only": true,
              "href": "/profile",
              "missing_fields": ["phone", "address"],
              "employee_code": "HRP0042",
              "job_title": "Trưởng nhóm"
            },
            "card_crm_operate": {
              "overdue_count": 2,
              "due_today_count": 1,
              "sla_breached_count": 0,
              "mismatch_or_dispute_count": 0,
              "today_appointments_count": 0,
              "total_active_count": 3,
              "items": []
            },
            "card_recruit_ops": {
              "pending_confirmation_count": 3,
              "transfer_unread_count": 0,
              "cccd_needs_review_count": 0,
              "my_open_posts_count": 0,
              "pending_items": []
            },
            "card_manager_people": {
              "can_review_work_reports": true,
              "work_report_pending_count": 0,
              "leave_pending_count": 0,
              "explanation_pending_count": 0,
              "work_report_pending_items": [
                {
                  "obligation_id": "ob-mgr-1",
                  "submission_id": "sub-mgr-1",
                  "template_name": "Báo cáo ngày",
                  "assignee_name": "Nguyễn Văn A",
                  "period_key": "2026-11-05",
                  "submitted_at": "2026-11-05T17:15:00.000+07:00",
                  "is_late": false,
                  "version": 1
                }
              ]
            },
            "card_attendance_self": {
              "today_vn": "2026-11-05",
              "today_checkin": { "checked_in": true, "checkin_count": 1 },
              "month_attendance": { "year_month": "2026-11", "checked_in_days": 5 },
              "leave": { "pending_requests_count": 0 },
              "my_explanations": { "today_eligible_missing_or_late_count": 0 },
              "my_work_reports": {
                "active_count": 0,
                "overdue_count": 0,
                "rejected_count": 0,
                "items": [
                  {
                    "obligation_id": "ob-self-1",
                    "template_name": "Báo cáo cá nhân",
                    "period_key": "2026-11-05",
                    "due_at": "2026-11-05T18:00:00.000+07:00",
                    "submission_state": "SUBMITTED",
                    "is_overdue": false
                  }
                ]
              },
              "bulletins": { "unread_count": 0, "items": [] }
            },
            "card_admin": {
              "maintenance": { "bi_enabled": false, "portal_enabled": false },
              "open_review_holds_count": 0
            },
            "card_bod_0pii": {
              "strict_zero_pii": true,
              "workforce_3_channels": {
                "hired_30d_total": 120,
                "working_on_count": 500,
                "waiting_pending_count": 12,
                "off_total_count": 30,
                "channels": []
              }
            }
          }
        }
        """

        let dynamicMaintenanceMsg = "Hệ thống đang bảo trì nâng cấp dữ liệu đến 22:30."
        var homeMode = "ok"       // "ok" | "503"
        var profileMode = "profile" // "profile" | "wrong_data_key" | "404"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let host = url.host ?? ""
            let path = url.path
            if host == "bi.hrpartner.vn" && path == "/api/home/summary" {
                let resp = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/html; charset=utf-8"])!
                return (resp, Data("<!doctype html><html><body>404 Not Found</body></html>".utf8))
            }
            if path == "/api/home/summary" {
                if homeMode == "503" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 503,
                        json: #"{"ok":false,"error":{"code":"MAINTENANCE_MODE","message":"Hệ thống đang bảo trì nâng cấp dữ liệu đến 22:30."}}"#
                    )
                }
                return Self.makeJsonResponse(req, statusCode: 200, json: fullSummaryJson)
            }
            if path == "/api/hrp-profiles/me" {
                if profileMode == "404" {
                    return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false,"error":{"code":"NOT_FOUND"}}"#)
                }
                if profileMode == "wrong_data_key" {
                    return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"person":{"full_name":"Sai Key"}}}"#)
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "profile": {
                        "profile_state": "LINKED",
                        "viewer_mode": "SELF",
                        "read_only": true,
                        "person": {
                          "person_id": "per-42",
                          "employee_code": "HRP0042",
                          "full_name": "Trần Quản Lý",
                          "phone": "0988112233",
                          "job_title": "Trưởng nhóm",
                          "missing_fields": ["address"]
                        }
                      }
                    }
                    """
                )
            }
            if path == "/api/public/jobs" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 503,
                    json: #"{"ok":false,"error":{"code":"MAINTENANCE_MODE","message":"Hệ thống đang bảo trì nâng cấp dữ liệu đến 22:30."}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let uatClient = makeMockHttpClientForHost("https://bi.x-ai.click")
        let uatHome = HomeService(httpClient: uatClient)
        let summaryRes = await uatHome.fetchHomeSummary(fresh: true)
        guard case .success(let summary, _) = summaryRes else {
            XCTFail("Expected fresh HomeSummaryPayload to parse cleanly")
            return
        }
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/api/home/summary?fresh=1") }))
        XCTAssertEqual(summary.todayDisplay, "05/11/2026")
        XCTAssertEqual(summary.cardManagerPeople?.workReportPendingItems.first?.periodKeyDisplay, "05/11/2026")
        XCTAssertEqual(summary.cardAttendanceSelf?.myWorkReports.items.first?.periodKeyDisplay, "05/11/2026")

        let ranked = HomeService.rankHomeCards(summary)
        let rankedIds = ranked.map(\.id)
        let p0Idx = try XCTUnwrap(rankedIds.firstIndex(of: .cardCrmOperate))
        let bodIdx = try XCTUnwrap(rankedIds.firstIndex(of: .cardBod0Pii))
        let p1Idx = try XCTUnwrap(rankedIds.firstIndex(of: .cardRecruitOps))
        let attIdx = try XCTUnwrap(rankedIds.firstIndex(of: .cardAttendanceSelf))
        let adminIdx = try XCTUnwrap(rankedIds.firstIndex(of: .cardAdmin))
        XCTAssertLessThan(p0Idx, bodIdx, "P0 card must rank before card_bod_0pii")
        XCTAssertLessThan(bodIdx, p1Idx, "card_bod_0pii (10_000) must rank before P1 cards")
        XCTAssertLessThan(p1Idx, attIdx, "P1 card must rank before P2 cards")
        XCTAssertLessThan(p1Idx, adminIdx, "P1 card must rank before P2 quiet cards")
        XCTAssertEqual(ranked[bodIdx].priorityScore, 10_000)

        let sections = HomeService.partitionCardsForMobile(ranked)
        XCTAssertTrue(sections.primary.contains(where: { $0.id == .cardAttendanceSelf }), "card_attendance_self must NEVER collapse into quiet section")
        XCTAssertFalse(sections.quietCollapsed.contains(where: { $0.id == .cardAttendanceSelf }))
        XCTAssertTrue(sections.quietCollapsed.contains(where: { $0.id == .cardAdmin }))

        // 3. 404 text/html fallback on prod host sets homeSummaryUnavailableForHost with 0 error banner; other hosts unaffected
        let prodClient = makeMockHttpClientForHost("https://bi.hrpartner.vn")
        let prodHome = HomeService(httpClient: prodClient)
        let prodRepo = MiniBiRepository(httpClient: prodClient, keychain: KeychainStore(serviceName: "com.aistudio.minibi.v117.home404.\(UUID().uuidString)"))
        let prodVm = MiniBiViewModel(
            repository: prodRepo,
            directEntryService: DirectEntryService(httpClient: prodClient),
            workReportsService: WorkReportsAndReportingService(httpClient: prodClient),
            homeService: prodHome,
            crmService: CrmService(httpClient: prodClient)
        )
        _ = prodClient.setBaseUrl("https://bi.hrpartner.vn")
        prodVm.currentUser = MiniBiUser(id: "hrp-home-1", username: "hrp.home", fullName: "Trần Quản Lý")
        prodVm.isAuthenticated = true
        prodVm.dismissBanner()
        await prodVm.loadHomeSummary()
        XCTAssertTrue(prodHome.homeSummaryUnavailableForHost)
        XCTAssertTrue(prodVm.isHomeSummaryUnavailable)
        XCTAssertNil(prodVm.homeError)
        XCTAssertNil(prodVm.bannerMessage, "404 rollout fallback MUST emit 0 error banner")
        XCTAssertFalse(uatHome.homeSummaryUnavailableForHost, "Other host bi.x-ai.click MUST remain unaffected")

        // 4. 503 MAINTENANCE_MODE surfaces server's dynamic message verbatim on BOTH HomeService (BackendHttpClient) and PublicJobsPortalService
        homeMode = "503"
        let maintHomeRes = await uatHome.fetchHomeSummary(fresh: true)
        guard case .failure(let maintHomeMsg, let maintHomeStatus, let maintHomeCode, _) = maintHomeRes else {
            XCTFail("Expected 503 maintenance failure on HomeService")
            return
        }
        XCTAssertEqual(maintHomeStatus, 503)
        XCTAssertEqual(maintHomeCode, "MAINTENANCE_MODE")
        XCTAssertEqual(maintHomeMsg, dynamicMaintenanceMsg, "503 MAINTENANCE_MODE must surface server message verbatim on HomeService")

        let maintSuite = "com.aistudio.minibi.v117.maint.\(UUID().uuidString)"
        let maintDefaults = try XCTUnwrap(UserDefaults(suiteName: maintSuite))
        defer { maintDefaults.removePersistentDomain(forName: maintSuite) }
        let publicJobsSvc = PublicJobsPortalService(defaults: maintDefaults, protocolClasses: [MockURLProtocol.self])
        do {
            _ = try await publicJobsSvc.fetchJobs()
            XCTFail("Expected 503 maintenance error on PublicJobsPortalService")
        } catch let err as PublicQuickApplyError {
            XCTAssertEqual(err.statusCode, 503)
            XCTAssertEqual(err.messageVi, dynamicMaintenanceMsg, "503 MAINTENANCE_MODE must surface server message verbatim on PublicJobsPortalService")
        }

        // 5. GET /api/hrp-profiles/me reads top-level "profile" key (NOT "data") & falls back to profile_banner on 404
        profileMode = "wrong_data_key"
        let wrongKeyRes = await uatHome.fetchMyHrpProfile()
        guard case .failure(_, _, let wrongKeyCode, _) = wrongKeyRes else {
            XCTFail("Expected /api/hrp-profiles/me with only 'data' key to fail")
            return
        }
        XCTAssertEqual(wrongKeyCode, "HRP_PROFILE_INVALID")

        profileMode = "profile"
        let profileRes = await uatHome.fetchMyHrpProfile()
        guard case .success(let profile, _) = profileRes else {
            XCTFail("Expected /api/hrp-profiles/me reading top-level 'profile' key to succeed")
            return
        }
        XCTAssertEqual(profile.displayName, "Trần Quản Lý")
        XCTAssertEqual(profile.employeeCode, "HRP0042")
        XCTAssertTrue(profile.readOnly)
        XCTAssertFalse(profile.isFallbackFromBanner)

        profileMode = "404"
        let fallbackRes = await uatHome.fetchMyHrpProfileWithBannerFallback(
            banner: summary.profileBanner,
            actor: summary.actor
        )
        guard case .success(let fallbackProfile, _) = fallbackRes else {
            XCTFail("Expected /api/hrp-profiles/me 404 to fall back cleanly to profile_banner")
            return
        }
        XCTAssertTrue(fallbackProfile.isFallbackFromBanner)
        XCTAssertEqual(fallbackProfile.employeeCode, "HRP0042")
        XCTAssertEqual(fallbackProfile.missingFields, ["phone", "address"])

        // 6. HomeQuickLaunchStore: hashed non-PII key, max 5 slots, max 2 pins, 14-day half-life, 30s dedupe, Zero-Leak RBAC
        let qlSuite = "com.aistudio.minibi.v117.ql.\(UUID().uuidString)"
        let qlDefaults = try XCTUnwrap(UserDefaults(suiteName: qlSuite))
        defer { qlDefaults.removePersistentDomain(forName: qlSuite) }

        let userId = "user-pii-secret-0987654321@hrpartner.vn"
        let key = HomeQuickLaunchStore.storageKey(for: userId)
        XCTAssertTrue(key.hasPrefix("bi:home-ql:v1:"))
        let hexSuffix = String(key.dropFirst("bi:home-ql:v1:".count))
        XCTAssertEqual(hexSuffix.count, 16)
        XCTAssertTrue(hexSuffix.allSatisfy { ($0 >= "0" && $0 <= "9") || ($0 >= "a" && $0 <= "f") })
        XCTAssertFalse(key.contains("0987654321"))
        XCTAssertFalse(key.contains("hrpartner"))

        // 14-day half-life decay + 0.01 prune check
        let halfDecayed = HomeQuickLaunchStore.computeDecayedScore(score: 1.0, elapsedMs: 1_209_600_000.0)
        XCTAssertEqual(halfDecayed, 0.5, accuracy: 1e-9)
        let ancientDecayed = HomeQuickLaunchStore.computeDecayedScore(score: 1.0, elapsedMs: 1_209_600_000.0 * 10.0)
        XCTAssertLessThan(ancientDecayed, HomeQuickLaunchStore.pruneThreshold)

        // 30s dedupe + max 2 pins + max 5 slots
        let t0 = Date(timeIntervalSince1970: 1_762_300_000)
        let store = HomeQuickLaunchStore(appUserId: userId, userDefaults: qlDefaults, now: { t0 })
        XCTAssertTrue(store.recordLaunch(id: "leave", now: t0))
        XCTAssertFalse(store.recordLaunch(id: "leave", now: t0.addingTimeInterval(10)), "Launch within 30s must be deduped")
        XCTAssertTrue(store.recordLaunch(id: "leave", now: t0.addingTimeInterval(31)), "Launch after 30s must increment score")

        XCTAssertTrue(store.togglePin(id: "leave"))
        XCTAssertTrue(store.togglePin(id: "work-reports"))
        XCTAssertFalse(store.togglePin(id: "crm-leads"), "3rd pin MUST be rejected (max 2 pins)")
        XCTAssertEqual(store.pinnedIds().count, 2)

        let fullCaps = HomeCapabilitiesSummary(
            hasRecruitmentReportingScope: true,
            isFullAdmin: true,
            isBod: true,
            canOperateCrm: true,
            canManageCrm: true,
            canResolveCrmDisputes: true,
            canAdminCrm: true,
            canViewCrmBodAnalytics: true,
            canDirectEntry: true,
            isProjectManager: true,
            canApproveLeaveAndExplanations: true,
            canReviewWorkReports: true,
            canViewAttendanceReport: true,
            canViewLeaveAdmin: true,
            canViewVendorFinance: true,
            canViewBod0Pii: true,
            canViewAdmin: true,
            hasWorkReportObligations: true,
            canAccessLeave: true,
            allowedWorkerTabs: ["all"]
        )
        let resolved = store.resolvedSlots(
            capabilities: fullCaps,
            activeCardIds: HomeCardId.allCases,
            now: t0.addingTimeInterval(35)
        )
        XCTAssertLessThanOrEqual(resolved.count, 5)
        XCTAssertEqual(resolved.count, 5)

        // Zero-Leak RBAC blocking forbidden paths & entryIds
        for forbiddenPath in ["/", "/crm", "/crm/re-engagement", "/finance/opening-balance"] {
            XCTAssertTrue(HomeQuickLaunchStore.isForbiddenPath(forbiddenPath), "Forbidden path must be blocked: \(forbiddenPath)")
        }
        XCTAssertTrue(HomeQuickLaunchStore.isForbiddenEntryId("crm-today"))
        let zeroLeakFiltered = HomeQuickLaunchStore.filterZeroLeakEntries(
            capabilities: fullCaps,
            serverAllowedEntries: [
                HomeQuickLaunchNavEntry(id: "home", label: "Trang chủ", path: "/"),
                HomeQuickLaunchNavEntry(id: "crm-today", label: "CRM Today", path: "/crm"),
                HomeQuickLaunchNavEntry(id: "crm-re", label: "Re-engage", path: "/crm/re-engagement"),
                HomeQuickLaunchNavEntry(id: "open-bal", label: "Opening", path: "/finance/opening-balance"),
                HomeQuickLaunchNavEntry(id: "leave", label: "Nghỉ phép", path: "/leave")
            ]
        )
        XCTAssertEqual(zeroLeakFiltered.map(\.entryId), ["leave"])
    }

    // MARK: Category 4 — 5-Slot Bottom Bar + Default Landing + 3s Banner Auto-Dismiss

    @MainActor
    func testV117Category4_FiveSlotBottomBarDefaultLandingAndBannerAutoDismiss() async throws {
        // 1. 5-tab non-CRM: Công & Phép (.attendance) ALWAYS at index 2 (middle)
        let fiveTabAllowed: [MiniBiNavDestination] = [.dashboard, .workReports, .attendance, .workers, .recruitment]
        let nonCrmLayout = MiniBiNavDestination.resolveBottomBarSlots(allowed: fiveTabAllowed, hasCrmAccess: false)
        XCTAssertEqual(
            nonCrmLayout.primarySlots,
            [
                .destination(.dashboard),
                .destination(.workers),
                .destination(.attendance),
                .destination(.workReports),
                .destination(.recruitment)
            ]
        )
        XCTAssertEqual(nonCrmLayout.primarySlots[2], .destination(.attendance))
        XCTAssertEqual(MiniBiNavDestination.attendance.titleVi, "Công & Phép")
        XCTAssertEqual(MiniBiNavDestination.workers.titleVi, "NLĐ")
        XCTAssertTrue(nonCrmLayout.overflowDestinations.isEmpty)

        // 2. >5-tab CRM: Công & Phép (.attendance) ALWAYS at index 2 (middle), slot 4 = .more, overflow = [Báo cáo, Tuyển dụng]
        let crmAllowed = MiniBiNavDestination.allMainMenuDestinations
        let crmLayout = MiniBiNavDestination.resolveBottomBarSlots(allowed: crmAllowed, hasCrmAccess: true)
        XCTAssertEqual(
            crmLayout.primarySlots,
            [
                .destination(.dashboard),
                .destination(.crm),
                .destination(.attendance),
                .destination(.workers),
                .more
            ]
        )
        XCTAssertEqual(crmLayout.primarySlots[2], .destination(.attendance))
        XCTAssertEqual(crmLayout.overflowDestinations, [.workReports, .recruitment])

        // 3. Default landing destination is ALWAYS .attendance when allowed
        XCTAssertEqual(MiniBiNavDestination.resolveDefaultLandingDestination(allowed: fiveTabAllowed), .attendance)
        XCTAssertEqual(MiniBiNavDestination.resolveDefaultLandingDestination(allowed: crmAllowed), .attendance)

        // 4. Banner auto-dismisses cleanly, survives in-place updateGreetingBannerIfVisible without hanging, and cancels cleanly on replacement
        let ctx = makeIsolatedAppContext(scopePrefix: "v117.cat4.banner")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        XCTAssertEqual(vm.bannerAutoDismissDurationNanoseconds, 3_000_000_000)

        vm.bannerAutoDismissDurationNanoseconds = 80_000_000 // 80ms for deterministic test speed
        vm.showBanner("Xin chào hrp.staff")
        XCTAssertEqual(vm.bannerMessage, "Xin chào hrp.staff")

        vm.updateGreetingBannerIfVisible("Xin chào Nguyễn Văn A")
        XCTAssertEqual(vm.bannerMessage, "Xin chào Nguyễn Văn A")

        try await Task.sleep(nanoseconds: 160_000_000)
        XCTAssertNil(vm.bannerMessage, "Greeting banner updated in-place MUST still auto-dismiss without hanging")

        // Replacing banner cancels prior timer cleanly
        vm.bannerAutoDismissDurationNanoseconds = 140_000_000 // 140ms
        vm.showBanner("Thông báo A")
        try await Task.sleep(nanoseconds: 70_000_000)
        vm.showBanner("Thông báo B")
        try await Task.sleep(nanoseconds: 90_000_000)
        XCTAssertEqual(vm.bannerMessage, "Thông báo B", "Prior banner A timer must have been cancelled and must NOT dismiss banner B early")
        try await Task.sleep(nanoseconds: 120_000_000)
        XCTAssertNil(vm.bannerMessage, "Banner B must auto-dismiss after its own window")
    }

    // MARK: Category 5 — CRM PR #99 Contract + Header-Only Idempotency-Key + RBAC + 0 Forbidden Strings

    @MainActor
    func testV117Category5_CrmPr99ContractStrictIdempotencyRbacAndZeroForbiddenStrings() async throws {
        let cycleId = "11111111-2222-4333-8444-555555555511"
        let apptId = "22222222-3333-4444-8555-666666666622"
        let disputeId = "33333333-4444-4555-8666-777777777733"
        let presetId = "44444444-5555-4666-8777-888888888844"
        let notifId = "55555555-6666-4777-8888-999999999955"
        let targetEntryId = "66666666-7777-4888-8999-aaaaaaaaaa66"
        let projectId = "PRJ_LUXSHARE_BG"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path.hasSuffix("/convert-tier1") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversion_id":"conv-1","care_cycle_id":"\#(cycleId)","worker_id":"w-1","worker_code":"NLD-001","status":"PENDING_PROJECT_INTAKE","target_project_id":"\#(projectId)"}}"#
                )
            }
            if path.hasSuffix("/appointments") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"appointment_id":"\#(apptId)","care_cycle_id":"\#(cycleId)","version":2}}"#
                )
            }
            if path == "/api/crm/handoffs" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"total_count":1,"items":[{"conversion_id":"conv-1","care_cycle_id":"\#(cycleId)","worker_id":"w-1","worker_code":"NLD-001","full_name":"Ứng viên A","target_project_id":"\#(projectId)","target_project_name":"Luxshare BG","advisor_display_name":"TVV 1","created_at":"2026-11-05T08:00:00Z"}],"qlda_disputes_count":0,"qlda_disputes":[]}}"#
                )
            }
            if path == "/api/crm/disputes" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "page": 1,
                        "page_size": 20,
                        "total": 2,
                        "items": [
                          {"dispute_id":"\(disputeId)","entry_id":"e-1","project_id":"\(projectId)","project_name":"Luxshare BG","status":"OPEN","version":1,"created_at":"2026-11-05T08:00:00Z"},
                          {"dispute_id":"77777777-8888-4999-8aaa-bbbbbbbbbb77","entry_id":"e-2","project_id":"PRJ_OTHER","project_name":"Other","status":"OPEN","version":1,"created_at":"2026-11-05T08:00:00Z"}
                        ]
                      }
                    }
                    """
                )
            }
            if path.hasSuffix("/resolve") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"dispute_id":"\#(disputeId)","status":"APPROVED_FOR_CLAIMANT","version":2}}"#)
            }
            if path.hasSuffix("/qlda-respond") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"dispute_id":"\#(disputeId)","qlda_response_status":"DECLINED","version":2}}"#)
            }
            if path.hasSuffix("/acknowledge-mismatch") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"care_cycle_id":"\#(cycleId)","acknowledged":true}}"#)
            }
            if path.hasSuffix("/recheck-dispute") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"settled":false,"outcome":"STILL_PENDING","care_cycle_id":"\#(cycleId)"}}"#)
            }
            if path.hasPrefix("/api/crm/presets/") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"preset_id":"\#(presetId)","deleted":true,"version":2}}"#)
            }
            if path == "/api/crm/leads" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "page": 1,
                        "page_size": 20,
                        "total": 1,
                        "items": [
                          {
                            "care_cycle_id": "\(cycleId)",
                            "contact_id": "ct-1",
                            "full_name": "Ứng viên Vendor",
                            "primary_phone": "0912345678",
                            "queue_state": "ASSIGNED",
                            "stage": "CONTACTING",
                            "offboarding_origin_kind": "VENDOR",
                            "offboarding_partner_name": "Công ty Đối Tác Mật",
                            "version": 1,
                            "created_at": "2026-11-05T08:00:00Z"
                          }
                        ]
                      }
                    }
                    """
                )
            }
            if path.hasSuffix("/attempts") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"attempt_id":"att-1","care_cycle_id":"\#(cycleId)","version":2}}"#)
            }
            if path == "/api/crm/notifications" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"updated_count":1,"unread_count":0}}"#)
            }
            if path == "/api/crm/leads/phone-check" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"existing_crm":{"exists":false}}}"#)
            }
            if path == "/api/crm/disputes/lookup" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"items":[]}}"#)
            }
            if path.hasSuffix("/temporary-loan/decision") {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"decision":"APPROVE","changed":true,"replayed":false,"target_entry_id":"\#(targetEntryId)"}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let cat5BaseUrl = "https://v117-cat5-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(cat5BaseUrl)
        let crm = CrmService(httpClient: client)
        let directEntry = DirectEntryService(httpClient: client)

        // 1. CrmStage.pendingIntake exact label & quick-move lock
        XCTAssertEqual(CrmStage.pendingIntake.labelVi, "Chờ dự án tiếp nhận")
        XCTAssertTrue(CrmStage.pendingIntake.isQuickMoveLocked)
        XCTAssertEqual(CrmStage.kanbanStages, [.new, .contacting, .interviewScheduled, .pendingIntake])

        // 2. POST /api/crm/leads/{id}/convert-tier1 (never /convert-cccd)
        let missingProj = await crm.convertTier1(careCycleId: cycleId, targetProjectId: "   ", useLinkedWorkerCccd: true)
        guard case .failure(_, _, let projErrCode, _) = missingProj else { XCTFail("Expected TARGET_PROJECT_REQUIRED"); return }
        XCTAssertEqual(projErrCode, "TARGET_PROJECT_REQUIRED")

        let missingNameManual = await crm.convertTier1(careCycleId: cycleId, targetProjectId: projectId, useLinkedWorkerCccd: false, cccd: "001234567890", displayName: "   ")
        guard case .failure(_, _, let nameErrCode, _) = missingNameManual else { XCTFail("Expected WORKER_DISPLAY_NAME_INVALID"); return }
        XCTAssertEqual(nameErrCode, "WORKER_DISPLAY_NAME_INVALID")

        MockURLProtocol.resetRecordedUrls()
        let linkedRes = await crm.convertTier1(careCycleId: cycleId, targetProjectId: projectId, useLinkedWorkerCccd: true, cccd: "001234567890")
        if case .failure(let msg, _, _, _) = linkedRes { XCTFail("Linked convert-tier1 failed: \(msg)") }
        let linkedReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last)
        XCTAssertTrue(linkedReq.url.contains("/api/crm/leads/\(cycleId)/convert-tier1"))
        XCTAssertFalse(linkedReq.url.contains("/convert-cccd"))
        XCTAssertNotNil(Self.headerValue(linkedReq.headers, name: "Idempotency-Key"))
        let linkedBody = try XCTUnwrap(Self.parseJsonDictionary(linkedReq.bodyString))
        XCTAssertEqual(linkedBody["target_project_id"] as? String, projectId)
        XCTAssertEqual(linkedBody["use_linked_worker_cccd"] as? Bool, true)
        XCTAssertNil(linkedBody["cccd"], "use_linked_worker_cccd: true MUST omit cccd")
        XCTAssertNil(linkedBody["idempotency_key"])

        MockURLProtocol.resetRecordedUrls()
        let manualRes = await crm.convertTier1(careCycleId: cycleId, targetProjectId: projectId, useLinkedWorkerCccd: false, cccd: "001234567890", displayName: "Nguyễn Leading Zero")
        if case .failure(let msg, _, _, _) = manualRes { XCTFail("Manual convert-tier1 failed: \(msg)") }
        let manualBody = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last).bodyString))
        XCTAssertEqual(manualBody["cccd"] as? String, "001234567890", "Leading-0 12-digit CCCD must be preserved")
        XCTAssertEqual(manualBody["display_name"] as? String, "Nguyễn Leading Zero")
        XCTAssertNil(manualBody["idempotency_key"])

        // 3. POST-only /appointments (no PATCH!), create omits appointment_id, update requires appointment_id + expected_version >= 1
        MockURLProtocol.resetRecordedUrls()
        _ = await crm.saveAppointment(careCycleId: cycleId, scheduledAt: "2026-11-06T09:00:00+07:00")
        let createApptReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last)
        XCTAssertEqual(createApptReq.method, "POST")
        let createApptBody = try XCTUnwrap(Self.parseJsonDictionary(createApptReq.bodyString))
        XCTAssertNil(createApptBody["appointment_id"])
        XCTAssertNil(createApptBody["expected_version"])
        XCTAssertNil(createApptBody["idempotency_key"])

        let updateApptNoVer = await crm.saveAppointment(careCycleId: cycleId, appointmentId: apptId, expectedVersion: nil, scheduledAt: "2026-11-06T10:00:00+07:00")
        if case .success = updateApptNoVer { XCTFail("Update appointment without expected_version >= 1 must fail") }

        MockURLProtocol.resetRecordedUrls()
        _ = await crm.saveAppointment(careCycleId: cycleId, appointmentId: apptId, expectedVersion: 1, scheduledAt: "2026-11-06T10:00:00+07:00")
        let updateApptReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last)
        XCTAssertEqual(updateApptReq.method, "POST")
        let updateApptBody = try XCTUnwrap(Self.parseJsonDictionary(updateApptReq.bodyString))
        XCTAssertEqual(updateApptBody["appointment_id"] as? String, apptId)
        XCTAssertEqual(updateApptBody["expected_version"] as? Int, 1)

        // 4. GET /api/crm/handoffs ONLY emits optional project_id (NEVER status/page/page_size)
        MockURLProtocol.resetRecordedUrls()
        _ = await crm.fetchHandoffs(projectId: projectId)
        let handoffReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last)
        let handoffQuery = URLComponents(string: handoffReq.url)?.queryItems ?? []
        XCTAssertEqual(handoffQuery.map(\.name), ["project_id"])
        XCTAssertEqual(handoffQuery.first?.value, projectId)
        XCTAssertFalse(handoffReq.url.contains("status="))
        XCTAssertFalse(handoffReq.url.contains("page="))
        XCTAssertFalse(handoffReq.url.contains("page_size="))

        // 5. resolveDispute, qlda-respond, acknowledge-mismatch, recheck-dispute, GET /disputes flat total, DELETE /presets
        MockURLProtocol.resetRecordedUrls()
        _ = await crm.resolveDispute(disputeId: disputeId, expectedVersion: 1, decision: .approveClaimant, note: "Xác nhận chứng cứ hợp lệ")
        let resolveApproveBody = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last).bodyString))
        XCTAssertEqual(resolveApproveBody["decision"] as? String, "APPROVE_CLAIMANT")
        XCTAssertNotEqual(resolveApproveBody["decision"] as? String, "APPROVED_FOR_CLAIMANT")
        XCTAssertNil(resolveApproveBody["idempotency_key"])

        MockURLProtocol.resetRecordedUrls()
        _ = await crm.resolveDispute(disputeId: disputeId, expectedVersion: 1, decision: .reject, note: "Không đủ căn cứ ghi công")
        let resolveRejectBody = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last).bodyString))
        XCTAssertEqual(resolveRejectBody["decision"] as? String, "REJECT")
        XCTAssertNotEqual(resolveRejectBody["decision"] as? String, "REJECTED")

        let qldaShortDecline = await crm.qldaRespondDispute(disputeId: disputeId, decision: .declined, note: "ok")
        if case .success = qldaShortDecline { XCTFail("qlda-respond DECLINED must enforce note length 3..1000") }
        let qldaValidDecline = await crm.qldaRespondDispute(disputeId: disputeId, decision: .declined, note: "Đã đối chiếu chấm công")
        if case .failure(let msg, _, _, _) = qldaValidDecline { XCTFail("Valid qlda-respond failed: \(msg)") }

        let ackRes = await crm.acknowledgeMismatch(careCycleId: cycleId, note: "Đã kiểm tra")
        if case .failure(let msg, _, _, _) = ackRes { XCTFail("acknowledge-mismatch failed: \(msg)") }

        let recheckRes = await crm.recheckDispute(careCycleId: cycleId)
        if case .failure(let msg, _, _, _) = recheckRes { XCTFail("recheck-dispute failed: \(msg)") }

        MockURLProtocol.resetRecordedUrls()
        let disputesRes = await crm.fetchDisputes(page: 1, pageSize: 20, status: .open, projectId: projectId)
        guard case .success(let disputesPage, _) = disputesRes else { XCTFail("Expected GET /api/crm/disputes to succeed"); return }
        XCTAssertEqual(disputesPage.total, 2, "Must parse flat total from GET /api/crm/disputes")
        XCTAssertEqual(disputesPage.items.map(\.projectId), [projectId], "projectId filters client-side")
        let disputesReqUrl = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last?.url)
        XCTAssertFalse(disputesReqUrl.contains("project_id="))

        MockURLProtocol.resetRecordedUrls()
        _ = await crm.deletePreset(presetId: presetId, expectedVersion: 2)
        let delPresetReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last)
        XCTAssertEqual(delPresetReq.method, "DELETE")
        XCTAssertTrue(delPresetReq.url.contains("/api/crm/presets/\(presetId)?expected_version=2"))
        XCTAssertTrue(delPresetReq.bodyString.isEmpty, "DELETE preset must send empty body")
        XCTAssertNil(Self.headerValue(delPresetReq.headers, name: "Content-Type"), "Bodyless DELETE MUST omit Content-Type header")
        XCTAssertNotNil(Self.headerValue(delPresetReq.headers, name: "Idempotency-Key"))

        // 6. RBAC: CRM_AGENT forces pool_view=MINE, hides vendor source, strips CLOSED_NO_CONVERT & DNC; BoD makes 0 /leads* calls
        MockURLProtocol.resetRecordedUrls()
        let agentLeadsRes = await crm.fetchLeads(query: CrmLeadsQuery(poolView: .commonPool), isAgentOnly: true)
        guard case .success(let agentLeadsPage, _) = agentLeadsRes else { XCTFail("Expected agent fetchLeads to succeed"); return }
        let agentLeadsUrl = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last?.url)
        XCTAssertTrue(agentLeadsUrl.contains("pool_view=MINE"), "CRM_AGENT MUST force pool_view=MINE")
        XCTAssertNil(agentLeadsPage.items.first?.offboardingPartnerName, "CRM_AGENT must hide vendor source metadata")
        XCTAssertNotEqual(agentLeadsPage.items.first?.offboardingOriginKind, .vendor)

        MockURLProtocol.resetRecordedUrls()
        _ = await crm.logAttempt(
            careCycleId: cycleId,
            expectedVersion: 1,
            channel: .call,
            outcome: .connectedInterested,
            nextStage: .closedNoConvert,
            markDoNotContact: true,
            isAgentOnly: true
        )
        let agentAttemptBody = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last).bodyString))
        XCTAssertNil(agentAttemptBody["new_stage"], "CRM_AGENT must strip CLOSED_NO_CONVERT")
        XCTAssertEqual(agentAttemptBody["mark_do_not_contact"] as? Bool, false, "CRM_AGENT must strip DNC")

        let bodBaseUrl = "https://v117-cat5-bod-\(UUID().uuidString.prefix(8).lowercased()).test"
        let ctx = makeIsolatedAppContext(scopePrefix: "v117.cat5.bod", baseUrl: bodBaseUrl)
        defer { ctx.cleanup() }
        let bodVm = ctx.viewModel
        bodVm.currentUser = MiniBiUser(id: "bod-1", username: "bod.exec", fullName: "Giám Đốc")
        bodVm.isAuthenticated = true
        bodVm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmBodViewer], canViewBodAnalytics: true)
        XCTAssertTrue(bodVm.crmAccess.isPureBodViewer)
        MockURLProtocol.resetRecordedUrls()
        await bodVm.loadCrmLeads(reset: true)
        let bodUrls = Self.recordedUrls(forBaseUrl: bodBaseUrl)
        XCTAssertFalse(bodUrls.contains(where: { $0.contains("/api/crm/leads") }), "Pure BoD viewer MUST make 0 /leads* calls; got \(bodUrls)")
        XCTAssertTrue(bodVm.crmLeads.isEmpty)

        // 7. z.strictObject routes: ZERO "idempotency_key" in JSON body + ZERO of the 10 forbidden authority headers
        MockURLProtocol.resetRecordedUrls()
        _ = await crm.markNotificationsRead(notificationIds: [notifId])
        _ = await crm.markAllNotificationsRead()
        _ = await crm.checkPhone(phone: "0987654321")
        _ = await crm.lookupDisputes(phoneOrCccd: "0987654321")
        _ = await directEntry.submitTemporaryLoanDecision(targetEntryId: targetEntryId, decision: "APPROVE", note: "OK", idempotencyKey: UUID().uuidString.lowercased())

        let strictRequests = Self.recordedRequests(forBaseUrl: cat5BaseUrl).filter {
            $0.url.contains("/api/crm/notifications")
                || $0.url.contains("/api/crm/leads/phone-check")
                || $0.url.contains("/api/crm/disputes/lookup")
                || $0.url.contains("/temporary-loan/decision")
        }
        XCTAssertEqual(strictRequests.count, 5, "Expected 5 z.strictObject requests on \(cat5BaseUrl); got \(strictRequests.map(\.url))")
        for req in strictRequests {
            let bodyDict = try XCTUnwrap(Self.parseJsonDictionary(req.bodyString))
            XCTAssertNil(bodyDict["idempotency_key"], "z.strictObject route \(req.url) MUST NOT include idempotency_key in JSON body")
            if req.url.contains("/temporary-loan/decision") {
                XCTAssertNotNil(Self.headerValue(req.headers, name: "Idempotency-Key"))
            }
        }

        // All 10 forbidden authority headers are stripped by BackendHttpClient
        XCTAssertEqual(BackendHttpClient.forbiddenAuthorityHeaders.count, 10)
        var pollutedHeaders: [String: String] = ["Idempotency-Key": "safe-idem-key-1"]
        for forbidden in BackendHttpClient.forbiddenAuthorityHeaders {
            pollutedHeaders[forbidden] = "spoofed-value"
        }
        let sanitized = BackendHttpClient.sanitizeAdditionalHeaders(pollutedHeaders, method: "POST", hasBody: true)
        XCTAssertEqual(sanitized["Idempotency-Key"], "safe-idem-key-1")
        for forbidden in BackendHttpClient.forbiddenAuthorityHeaders {
            XCTAssertNil(sanitized[forbidden], "Forbidden authority header \(forbidden) MUST be stripped")
        }
        let reqWithSanitized = try XCTUnwrap(client.makeRequest(method: "POST", path: "/api/crm/leads/phone-check", jsonBody: ["phone": "0987654321"], additionalHeaders: pollutedHeaders))
        for forbidden in BackendHttpClient.forbiddenAuthorityHeaders {
            XCTAssertNil(Self.headerValue(reqWithSanitized.allHTTPHeaderFields ?? [:], name: forbidden))
        }

        // 8. Automated Forbidden Copy check across CrmLabels, HomeLabels, HomeBusinessCardId, and MiniBiNavDestination
        XCTAssertFalse(CrmLabels.allUserFacingLabels.isEmpty)
        for label in CrmLabels.allUserFacingLabels {
            XCTAssertEqual(HrpForbiddenCopyList.violations(in: label), [], "Forbidden copy leaked in CrmLabels: '\(label)'")
        }
        let homeCopySamples: [String] = [
            HomeLabels.readOnlyProfileNotice,
            HomeLabels.selfEditableProfileNotice,
            HomeLabels.openOnWebAction,
            HomeLabels.quietSectionHeading,
            HomeLabels.overviewModeHomeLabel,
            HomeLabels.overviewModeReportingLabel,
            HomeLabels.recruitIssueLabel("TEMPORARY_LOAN_NOTIFICATION"),
            HomeLabels.recruitIssueLabel("TRANSFER_NOTIFICATION"),
            HomeLabels.crmStageLabel("PENDING_INTAKE"),
            HomeLabels.employmentStatusLabel("UNCONFIRMED"),
            HomeLabels.qldaDisputeResponseStatusLabel("DECLINED"),
            HomeLabels.bodChannelLabel("hrp_direct")
        ] + HomeBusinessCardId.allCases.map(\.titleVi) + MiniBiNavDestination.allCases.map(\.titleVi)
        for sample in homeCopySamples {
            XCTAssertEqual(HrpForbiddenCopyList.violations(in: sample), [], "Forbidden copy leaked in UI copy: '\(sample)'")
        }
    }

    // MARK: Category 6 — Temporary Loan PR #101 + PR #104 Forward-Compat

    @MainActor
    func testV117Category6_TemporaryLoanPr101AndPr104ForwardCompat() async throws {
        let workerId = "11111111-2222-4333-8444-555555555601"
        let homeEntryId = "22222222-3333-4444-8555-666666666602"
        let targetEntryId = "33333333-4444-4555-8666-777777777603"

        var loanDecisionReturn404 = false
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/direct-entry/worker-profiles/\(workerId)/projects" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "outcome": "CREATED",
                      "created": true,
                      "replayed": false,
                      "worker_id": "\(workerId)",
                      "worker_code": "NLD-2026-000555",
                      "entry_id": "\(targetEntryId)",
                      "employee_code": "TMP001",
                      "project_id": "PRJ_TARGET",
                      "first_work_date": "2026-11-05",
                      "intake_confirmation_status": "PENDING",
                      "assignment_kind": "TEMPORARY_LOAN",
                      "loan_home_entry_id": "\(homeEntryId)",
                      "loan_home_project_name": "Dự án Gốc Alpha",
                      "counts_for_recruitment_kpi": false,
                      "active_loan_out_project_name": "Dự án Đích Beta",
                      "pending_loan_target_entry_id": "\(targetEntryId)",
                      "pending_loan_target_project_name": "Dự án Đích Beta"
                    }
                    """
                )
            }
            if path == "/api/direct-entry/entries/\(targetEntryId)/temporary-loan/decision" {
                if loanDecisionReturn404 {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 404,
                        json: #"{"ok":false,"error":{"code":"LOAN_TARGET_NOT_FOUND","message":"Not found"}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "decision": "APPROVE",
                      "changed": true,
                      "replayed": false,
                      "target_entry_id": "\(targetEntryId)",
                      "home_entry_id": "\(homeEntryId)",
                      "home_project_name": "Dự án Gốc Alpha",
                      "target_project_name": "Dự án Đích Beta",
                      "intake_confirmation_status": "CONFIRMED",
                      "counts_for_recruitment_kpi": false,
                      "duplicate_kpi_suppressed": true,
                      "notifications_resolved_count": 1
                    }
                    """
                )
            }
            if path.contains("/privileged-edit") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"entry":{"entry_id":"\#(homeEntryId)","display_name":"NLĐ Reopen","employment_status":"ON","version":3}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let cat6BaseUrl = "https://v117-cat6-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(cat6BaseUrl)
        let directEntry = DirectEntryService(httpClient: client)

        // 1. attachWorkerProfileToProject TEMPORARY_LOAN validation: internal HRP only & active ON status
        let nonInternalRes = await directEntry.attachWorkerProfileToProject(
            workerId: workerId,
            projectId: "PRJ_TARGET",
            firstWorkDate: "2026-11-05",
            recruiterId: "rec-1",
            laborType: "TEMPORARY",
            providerType: "vendor",
            employmentStatus: "ON",
            assignmentKind: "TEMPORARY_LOAN",
            loanHomeEntryId: homeEntryId,
            idempotencyKey: UUID().uuidString.lowercased()
        )
        guard case .failure(_, _, let nonIntCode, _) = nonInternalRes else { XCTFail("Expected LOAN_INTERNAL_HRP_ONLY"); return }
        XCTAssertEqual(nonIntCode, "LOAN_INTERNAL_HRP_ONLY")

        let offStatusRes = await directEntry.attachWorkerProfileToProject(
            workerId: workerId,
            projectId: "PRJ_TARGET",
            firstWorkDate: "2026-11-05",
            recruiterId: "rec-1",
            laborType: "TEMPORARY",
            providerType: "hrp",
            employmentStatus: "OFF",
            assignmentKind: "TEMPORARY_LOAN",
            loanHomeEntryId: homeEntryId,
            idempotencyKey: UUID().uuidString.lowercased()
        )
        guard case .failure(_, _, let offCode, _) = offStatusRes else { XCTFail("Expected LOAN_REQUIRES_ACTIVE_STATUS"); return }
        XCTAssertEqual(offCode, "LOAN_REQUIRES_ACTIVE_STATUS")
        let loanValidationUrls = Self.recordedUrls(forBaseUrl: cat6BaseUrl)
        XCTAssertTrue(loanValidationUrls.isEmpty, "Invalid TEMPORARY_LOAN attach must fail locally with 0 HTTP calls; got \(loanValidationUrls)")

        // Valid TEMPORARY_LOAN attach emits exact fields & parses all 7 Temporary Loan fields (NO loan_status)
        let attachRes = await directEntry.attachWorkerProfileToProject(
            workerId: workerId,
            projectId: "PRJ_TARGET",
            firstWorkDate: "2026-11-05",
            recruiterId: "rec-1",
            laborType: "TEMPORARY",
            providerType: "hrp",
            employmentStatus: "ON",
            assignmentKind: "TEMPORARY_LOAN",
            loanHomeEntryId: homeEntryId,
            idempotencyKey: UUID().uuidString.lowercased()
        )
        guard case .success(let attachResult, _) = attachRes else { XCTFail("Expected TEMPORARY_LOAN attach to succeed"); return }
        let attachBody = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat6BaseUrl).last).bodyString))
        XCTAssertEqual(attachBody["assignment_kind"] as? String, "TEMPORARY_LOAN")
        XCTAssertEqual(attachBody["loan_home_entry_id"] as? String, homeEntryId)
        XCTAssertTrue(attachResult.isTemporaryLoan)
        XCTAssertEqual(attachResult.assignmentKind, "TEMPORARY_LOAN")
        XCTAssertEqual(attachResult.loanHomeEntryId, homeEntryId)
        XCTAssertEqual(attachResult.loanHomeProjectName, "Dự án Gốc Alpha")
        XCTAssertEqual(attachResult.countsForRecruitmentKpi, false)
        XCTAssertEqual(attachResult.activeLoanOutProjectName, "Dự án Đích Beta")
        XCTAssertEqual(attachResult.pendingLoanTargetEntryId, targetEntryId)
        XCTAssertEqual(attachResult.pendingLoanTargetProjectName, "Dự án Đích Beta")

        // Verify all 7 exact fields parsed on WorkerItem & WorkerEntryDetail as well
        let loanJson: [String: Any] = [
            "entry_id": targetEntryId,
            "ma_nld": "TMP001",
            "ho_ten": "Nguyễn Tăng Cường",
            "display_name": "Nguyễn Tăng Cường",
            "assignment_kind": "TEMPORARY_LOAN",
            "loan_home_entry_id": homeEntryId,
            "loan_home_project_name": "Dự án Gốc Alpha",
            "counts_for_recruitment_kpi": false,
            "active_loan_out_project_name": "Dự án Đích Beta",
            "pending_loan_target_entry_id": targetEntryId,
            "pending_loan_target_project_name": "Dự án Đích Beta"
        ]
        let parsedWorkerItem = MiniBiRepository.parseWorkerItem(loanJson)
        XCTAssertTrue(parsedWorkerItem.isTemporaryLoan)
        XCTAssertEqual(parsedWorkerItem.loanHomeEntryId, homeEntryId)
        XCTAssertEqual(parsedWorkerItem.loanHomeProjectName, "Dự án Gốc Alpha")
        XCTAssertEqual(parsedWorkerItem.countsForRecruitmentKpi, false)
        XCTAssertEqual(parsedWorkerItem.activeLoanOutProjectName, "Dự án Đích Beta")
        XCTAssertEqual(parsedWorkerItem.pendingLoanTargetEntryId, targetEntryId)
        XCTAssertEqual(parsedWorkerItem.pendingLoanTargetProjectName, "Dự án Đích Beta")

        let parsedEntryDetail = DirectEntryService.parseWorkerEntryDetail(loanJson)
        XCTAssertTrue(parsedEntryDetail.isTemporaryLoan)
        XCTAssertEqual(parsedEntryDetail.loanHomeEntryId, homeEntryId)
        XCTAssertEqual(parsedEntryDetail.countsForRecruitmentKpi, false)
        XCTAssertEqual(parsedEntryDetail.pendingLoanTargetProjectName, "Dự án Đích Beta")

        // 2. submitTemporaryLoanDecision: POST /entries/{targetEntryId}/temporary-loan/decision, Header-only Idempotency-Key, 0 body idempotency_key
        MockURLProtocol.resetRecordedUrls()
        let decRes = await directEntry.submitTemporaryLoanDecision(
            targetEntryId: targetEntryId,
            decision: "APPROVE",
            note: "Đồng ý tăng cường 2 tuần",
            idempotencyKey: "loan-idem-key-001"
        )
        guard case .success(let decResult, _) = decRes else { XCTFail("Expected submitTemporaryLoanDecision to succeed"); return }
        XCTAssertEqual(decResult.decision, "APPROVE")
        XCTAssertEqual(decResult.targetEntryId, targetEntryId)
        XCTAssertEqual(decResult.duplicateKpiSuppressed, true)
        let decReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat6BaseUrl).last)
        XCTAssertEqual(decReq.method, "POST")
        XCTAssertTrue(decReq.url.contains("/api/direct-entry/entries/\(targetEntryId)/temporary-loan/decision"))
        XCTAssertEqual(Self.headerValue(decReq.headers, name: "Idempotency-Key"), "loan-idem-key-001")
        let decBody = try XCTUnwrap(Self.parseJsonDictionary(decReq.bodyString))
        XCTAssertEqual(decBody["decision"] as? String, "APPROVE")
        XCTAssertEqual(decBody["note"] as? String, "Đồng ý tăng cường 2 tuần")
        XCTAssertNil(decBody["idempotency_key"], "temporary-loan/decision MUST NOT include idempotency_key in JSON body")

        // Domain 404 LOAN_TARGET_NOT_FOUND MUST NOT mark Worker Identity unavailable
        loanDecisionReturn404 = true
        let notFoundLoanRes = await directEntry.submitTemporaryLoanDecision(
            targetEntryId: targetEntryId,
            decision: "REJECT",
            idempotencyKey: "loan-idem-key-002"
        )
        guard case .failure(_, let nfStatus, let nfCode, _) = notFoundLoanRes else { XCTFail("Expected domain 404"); return }
        XCTAssertEqual(nfStatus, 404)
        XCTAssertEqual(nfCode, "LOAN_TARGET_NOT_FOUND")
        XCTAssertFalse(directEntry.isWorkerIdentityUnavailable)
        loanDecisionReturn404 = false

        // 3. CRITICAL GUARD TEST: tapping TEMPORARY_LOAN transfer notification OR Home TEMPORARY_LOAN_NOTIFICATION
        //    opens activeTemporaryLoanDecisionContext with targetEntryId and NEVER opens WorkerDetail / Offboarding!
        let ctx = makeIsolatedAppContext(scopePrefix: "v117.cat6.guard")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "qlda-home-1",
            username: "qlda.alpha",
            fullName: "QLDA Alpha",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["managed"]
        )
        vm.isAuthenticated = true
        vm.currentDestination = .dashboard
        vm.selectedWorkerDetail = nil
        vm.activeTransferDeepLinkEntryId = nil

        let transferLoanNotif = WorkerTransferNotificationItem(
            notificationId: "notif-loan-1",
            workerId: workerId,
            workerDisplayName: "Nguyễn Tăng Cường",
            sourceEntryId: homeEntryId,
            sourceProjectId: "PRJ_HOME",
            sourceProjectName: "Dự án Gốc Alpha",
            targetEntryId: targetEntryId,
            targetProjectId: "PRJ_TARGET",
            readAt: "2026-11-05T08:00:00Z",
            notificationKind: "TEMPORARY_LOAN"
        )
        await vm.handleTransferNotificationTap(transferLoanNotif)
        XCTAssertEqual(vm.activeTemporaryLoanDecisionContext?.targetEntryId, targetEntryId)
        XCTAssertNil(vm.selectedWorkerDetail, "TEMPORARY_LOAN tap MUST NEVER open WorkerDetail / Offboarding")
        XCTAssertNil(vm.activeTransferDeepLinkEntryId, "TEMPORARY_LOAN tap MUST NEVER set transfer deep-link into Workers/Offboarding")
        XCTAssertEqual(vm.currentDestination, .dashboard)

        vm.activeTemporaryLoanDecisionContext = nil
        let homeLoanPending = HomeRecruitOpsPendingItem(
            entryId: homeEntryId,
            employeeCode: "EMP001",
            workerName: "Nguyễn Tăng Cường",
            projectId: "PRJ_HOME",
            projectName: "Dự án Gốc Alpha",
            sourceProjectName: "Dự án Gốc Alpha",
            targetEntryId: targetEntryId,
            targetProjectId: "PRJ_TARGET",
            targetProjectName: "Dự án Đích Beta",
            notificationKind: "TEMPORARY_LOAN",
            issueKind: "TEMPORARY_LOAN_NOTIFICATION",
            notificationId: nil
        )
        await vm.handleHomeRecruitPendingItemTap(homeLoanPending)
        XCTAssertEqual(vm.activeTemporaryLoanDecisionContext?.targetEntryId, targetEntryId)
        XCTAssertEqual(vm.activeTemporaryLoanDecisionContext?.targetProjectName, "Dự án Đích Beta")
        XCTAssertNil(vm.selectedWorkerDetail, "Home TEMPORARY_LOAN_NOTIFICATION tap MUST NEVER open WorkerDetail / Offboarding")
        XCTAssertEqual(vm.currentDestination, .dashboard)

        // 4. Overview KPI temporary_loan_active_count / temporary_loan_hired_count + PR #104 Ads fields tolerated
        let overviewPayload: [String: Any] = [
            "ok": true,
            "data": [
                "overview": [
                    "meta": [
                        "as_of_date": "2026-11-05",
                        "audience_kind": "all",
                        "is_period_filtered": true,
                        "from_date": "2026-11-01",
                        "to_date": "2026-11-05"
                    ],
                    "kpi": [
                        "total_profiles": 100,
                        "working_count": 75,
                        "waiting_count": 10,
                        "left_count": 15,
                        "hired_in_period_count": 20,
                        "temporary_loan_active_count": 6,
                        "temporary_loan_hired_count": 9,
                        "hrp_direct_self_count": 40,
                        "hrp_direct_ads_count": 25,
                        "ads_zalo_oa_count": 15,
                        "ads_facebook_count": 10
                    ],
                    "breakdowns": [
                        "by_channel": [
                            ["key": "hrp_direct", "display": "Nội bộ HRP", "count": 65, "self_count": 40, "ads_count": 25]
                        ]
                    ]
                ]
            ]
        ]
        let parsedOverview = try XCTUnwrap(WorkReportsAndReportingService.parseOverviewAggregationResponse(overviewPayload))
        XCTAssertEqual(parsedOverview.snapshot.temporaryLoanActiveCount, 6)
        XCTAssertEqual(parsedOverview.snapshot.temporaryLoanHiredCount, 9)
        XCTAssertEqual(parsedOverview.snapshot.totalProfiles, 100)

        // 5. PR #104 forward-compat: reopen OFF -> ON requires reason (400 WORKER_EDIT_REASON_REQUIRED) & Vietnamese messages
        MockURLProtocol.resetRecordedUrls()
        let reopenNoReason = await directEntry.submitPrivilegedEdit(
            entryId: homeEntryId,
            expectedEntryVersion: 2,
            patch: ["employment_status": ["status": "ON", "effective_date": "2026-11-05"]],
            reason: "   ",
            originalEmploymentStatus: "OFF"
        )
        guard case .failure(_, let reopenStatus, let reopenCode, _) = reopenNoReason else {
            XCTFail("Reopening OFF -> ON without reason MUST fail with WORKER_EDIT_REASON_REQUIRED")
            return
        }
        XCTAssertEqual(reopenStatus, 400)
        XCTAssertEqual(reopenCode, "WORKER_EDIT_REASON_REQUIRED")
        let reopenUrls = Self.recordedUrls(forBaseUrl: cat6BaseUrl)
        XCTAssertTrue(reopenUrls.isEmpty, "Reopening OFF -> ON without reason must fail locally with 0 HTTP calls; got \(reopenUrls)")

        let reopenWithReason = await directEntry.submitPrivilegedEdit(
            entryId: homeEntryId,
            expectedEntryVersion: 2,
            patch: ["employment_status": ["status": "ON", "effective_date": "2026-11-05"]],
            reason: "NLĐ quay lại làm việc theo xác nhận QLDA",
            originalEmploymentStatus: "OFF"
        )
        if case .failure(let msg, _, _, _) = reopenWithReason { XCTFail("Expected reopen OFF -> ON with reason to succeed: \(msg)") }

        for pr104Code in ["WORKER_CLOSED_EPISODE_OVERLAP", "WORKER_EDIT_REASON_REQUIRED", "CRM_ADS_LOCKED"] {
            let msg = try XCTUnwrap(BackendHttpClient.codeMessagesVi[pr104Code], "Missing Vietnamese message for \(pr104Code)")
            XCTAssertFalse(msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertEqual(HrpForbiddenCopyList.violations(in: msg), [])
        }
    }

    // MARK: Category 7 — RecruitmentPostsScreen Exact Job Count Badge (Never "10+")

    @MainActor
    func testV117Category7_RecruitmentPostsExactJobCountBadgeNeverTenPlus() async throws {
        let ip1 = "10000000-0000-4000-8000-000000000701"
        let ip2 = "10000000-0000-4000-8000-000000000702"
        let sampleItem = Self.makeRecruitmentPostJson(
            briefId: "88880099-2222-4333-8444-555555555501",
            projectName: "Luxshare Quang Châu",
            creatorName: "Chuyên viên Tuyển dụng",
            managerName: "QLDA Quang Châu",
            industrialParkId: ip1,
            industrialParkCode: "BG_QUANG_CHAU",
            industrialParkName: "KCN Quang Châu",
            laborTypesJson: #"{"labor_type_key": "THOI_VU", "display_name": "Thời vụ"}"#
        )
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url!
            let isFiltered = url.absoluteString.contains("industrial_park_id=\(ip1)")
            let total = isFiltered ? 12 : 42
            let body = """
            {
              "ok": true,
              "data": {
                "items": [\(sampleItem)],
                "page_size": 10,
                "total_count": \(total),
                "has_more": true,
                "next_cursor": "eeee0099-2222-4333-8444-555555555502",
                "snapshot_token": "dddd0099-2222-4333-8444-555555555501",
                "industrial_parks": [
                  {
                    "industrial_park_id": "\(ip1)",
                    "industrial_park_code": "BG_QUANG_CHAU",
                    "display_name": "KCN Quang Châu",
                    "active": true,
                    "job_count": 12
                  },
                  {
                    "industrial_park_id": "\(ip2)",
                    "industrial_park_code": "BG_DINH_TRAM",
                    "display_name": "KCN Đình Trám",
                    "active": true,
                    "job_count": 30
                  }
                ],
                "labor_types": [
                  {
                    "labor_type_key": "THOI_VU",
                    "display_name": "Thời vụ",
                    "job_count": 42
                  }
                ]
              }
            }
            """
            return Self.makeJsonResponse(req, statusCode: 200, json: body)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "v117.cat7.recruit")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "hrp-rec-1",
            username: "recruiter.v117",
            fullName: "Chuyên viên Tuyển dụng",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true

        await vm.loadRecruitmentPosts(reset: true)
        XCTAssertTrue(vm.recruitmentPostsHasMore)
        XCTAssertEqual(vm.recruitmentHeaderBadgeText, "42")
        XCTAssertNotEqual(vm.recruitmentHeaderBadgeText, "10+")
        XCTAssertFalse(vm.recruitmentHeaderBadgeText?.contains("+") == true)

        await vm.selectRecruitmentIndustrialParkFilter(ip1)
        XCTAssertEqual(vm.recruitmentHeaderBadgeText, "12/42")
        XCTAssertNotEqual(vm.recruitmentHeaderBadgeText, "10+")
        XCTAssertFalse(vm.recruitmentHeaderBadgeText?.contains("+") == true)
    }

    // MARK: - BE 769cbe18 + PR #107 Compatibility & Build 196 Fixes

    func testV117Be769cbe18_057DirectEditPatchNoNullLeaveReason() throws {
        let baseline = WorkerEntryDetail(
            entryId: "ent-057",
            version: 2,
            projectId: "proj-1",
            firstWorkDate: "2026-11-01",
            employeeCode: "hrp-1126-000057",
            recruiterId: "11111111-1111-4111-8111-111111111111",
            laborType: "SEASONAL",
            displayName: "Nguyễn Văn 057",
            employmentStatus: "OFF",
            employmentEffectiveDate: "2026-11-10",
            employmentLeaveReason: "Nghỉ cá nhân",
            canDirectEdit: true
        )
        var input = DirectEntryService.buildDirectEditFormInput(from: baseline)
        input.statusCode = "ON"
        input.statusEffectiveDateUi = "15/11/2026"
        input.leaveReason = ""

        let patch = DirectEntryService.buildDirectEditPatch(baseline: baseline, input: input, canEditEmploymentStatus: true)
        let emp = try XCTUnwrap(patch["employment_status"] as? [String: Any])
        XCTAssertEqual(emp["status"] as? String, "ON")
        XCTAssertEqual(emp["effective_date"] as? String, "2026-11-15")
        XCTAssertNil(emp["leave_reason"], "ON/UNCONFIRMED patch must omit leave_reason instead of sending NSNull()")
    }

    func testV117Be769cbe18_110SalaryAdvanceListOmitsAllFilters() async throws {
        MockURLProtocol.resetRecordedUrls()
        let baseUrl = "https://sa-filter-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.requestHandler = { req in
            Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"items":[],"has_more":false}}"#)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let client = makeMockHttpClientForHost(baseUrl)
        let service = SalaryAdvanceService(httpClient: client)

        _ = await service.listRequests(
            queue: "PM",
            projectFilter: "ALL",
            requestStateFilter: "all",
            evidenceStateFilter: "  "
        )
        let allUrl = try XCTUnwrap(Self.recordedUrls(forBaseUrl: baseUrl).first)
        XCTAssertFalse(allUrl.contains("project_id="))
        XCTAssertFalse(allUrl.contains("request_state="))
        XCTAssertFalse(allUrl.contains("evidence_review_state="))
        XCTAssertTrue(allUrl.contains("queue=PM"))

        MockURLProtocol.resetRecordedUrls()
        _ = await service.listRequests(
            queue: "ACCOUNTANT",
            projectFilter: "proj-abc",
            requestStateFilter: "OPEN",
            evidenceStateFilter: "PENDING_REVIEW"
        )
        let filteredUrl = try XCTUnwrap(Self.recordedUrls(forBaseUrl: baseUrl).first)
        XCTAssertTrue(filteredUrl.contains("project_id=proj-abc"))
        XCTAssertTrue(filteredUrl.contains("request_state=OPEN"))
        XCTAssertTrue(filteredUrl.contains("evidence_review_state=PENDING_REVIEW"))
    }

    @MainActor
    func testV117Be769cbe18_RecruitmentContextDualCompatAndAdditiveKeys() async throws {
        let baseUrl = "https://rec-dual-\(UUID().uuidString.prefix(8).lowercased()).test"
        let pId = "11111111-1111-4111-8111-111111111101"
        let provId = "22222222-2222-4222-8222-222222222201"
        let parkId = "33333333-3333-4333-8333-333333333301"

        func contextJson(actorPhoneLine: String?) -> String {
            let phoneProp = actorPhoneLine.map { ", \"actor_phone\": \($0)" } ?? ""
            return """
            {
              "ok": true,
              "data": {
                "can_create": true,
                "managed_projects": [{"project_id": "\(pId)", "display_name": "Dự án A", "extra_p": 1}],
                "filter_projects": [{"project_id": "\(pId)", "display_name": "Dự án A"}],
                "provinces": [{"province_id": "\(provId)", "province_code": "BAC_NINH", "display_name": "Bắc Ninh", "active": true}],
                "industrial_parks": [{"industrial_park_id": "\(parkId)", "industrial_park_code": "QUE_VO", "province_id": "\(provId)", "display_name": "KCN Quế Võ", "active": true}],
                "labor_types": [{"labor_type_key": "THOI_VU", "display_name": "Thời vụ", "active": true}],
                "extra_context_field": "ignored"
                \(phoneProp)
              }
            }
            """
        }

        MockURLProtocol.resetRecordedUrls()
        var return400ForQuery = true
        MockURLProtocol.requestHandler = { req in
            let abs = req.url?.absoluteString ?? ""
            if abs.contains("include_actor_phone=true") && return400ForQuery {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 400,
                    json: #"{"ok":false,"code":"RECRUITMENT_POST_INPUT_INVALID"}"#
                )
            }
            if abs.contains("include_actor_phone=true") {
                return Self.makeJsonResponse(req, statusCode: 200, json: contextJson(actorPhoneLine: "null"))
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: contextJson(actorPhoneLine: "\"0987654321\""))
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let client = makeMockHttpClientForHost(baseUrl)
        let service = RecruitmentPostService(httpClient: client)

        // PR #106 path: ?include_actor_phone=true -> 400 fallback to plain /context -> 200 with actor_phone
        let fallbackRes = await service.getContext()
        guard case .success(let ctx1, _) = fallbackRes else {
            XCTFail("Expected getContext 400 fallback to succeed")
            return
        }
        XCTAssertTrue(ctx1.hasActorPhoneField)
        XCTAssertEqual(ctx1.actorPhone, "0987654321")
        let recorded1 = Self.recordedUrls(forBaseUrl: baseUrl)
        XCTAssertEqual(recorded1.count, 2)
        XCTAssertTrue(recorded1[0].contains("include_actor_phone=true"))
        XCTAssertFalse(recorded1[1].contains("include_actor_phone="))

        // PR #107 path: ?include_actor_phone=true -> 200 with actor_phone = null blocks create submit cleanly
        return400ForQuery = false
        let directRes = await service.getContext()
        guard case .success(let ctx2, _) = directRes else {
            XCTFail("Expected getContext PR#107 query to succeed")
            return
        }
        XCTAssertTrue(ctx2.hasActorPhoneField)
        XCTAssertNil(ctx2.actorPhone)

        let ctx = makeIsolatedAppContext(scopePrefix: "v117.rec.actorphone", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "u1", username: "rec.u1", fullName: "HR A", permissions: ["entry_create"], allowedWorkerTabs: [])
        vm.isAuthenticated = true
        vm.recruitmentPostContext = ctx2
        vm.openCreateRecruitmentPostEditor()
        vm.recruitmentPostEditorDraft.customerName = "Khách hàng X"
        vm.recruitmentPostEditorDraft.jobDescription = "Sản xuất linh kiện"
        vm.recruitmentPostEditorDraft.laborTypeKeys = ["THOI_VU"]
        let blockedOk = await vm.submitRecruitmentPostEditor()
        XCTAssertFalse(blockedOk)
        XCTAssertEqual(
            vm.recruitmentPostEditorError,
            RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_ACTOR_PHONE_REQUIRED")
        )
    }

    func testV117Be769cbe18_036_048_037ChangeRequestsSplitAndDefaults() async throws {
        // 1. Default canDirectEdit is fail-safe false (#036)
        let defaultDetail = WorkerEntryDetail(
            entryId: "ent-036",
            projectId: "proj-1",
            firstWorkDate: "2026-11-01",
            employeeCode: "hrp-1126-000036",
            recruiterId: "11111111-1111-4111-8111-111111111111",
            laborType: "SEASONAL",
            displayName: "Trần Văn B"
        )
        XCTAssertFalse(defaultDetail.canDirectEdit)
        let omittedAllowedParsed = DirectEntryService.parseWorkerEntryDetail([
            "entry": [
                "entry_id": "ent-036",
                "employee_code": "hrp-1126-000036",
                "display_name": "Trần Văn B"
            ]
        ])
        XCTAssertFalse(omittedAllowedParsed.canDirectEdit)

        // 2. Modifying BOTH profile + payment splits into 2 single-item requests without `bank_name` (#048, #037)
        var editedInput = DirectEntryService.buildDirectEditFormInput(from: defaultDetail)
        editedInput.hoTen = "Trần Văn B Mới"
        editedInput.chuTaiKhoan = "TRAN VAN B MOI"
        editedInput.soTaiKhoan = "1903000111"
        editedInput.nganHang = "Techcombank"
        editedInput.isCustomBank = false

        let payloadsRes = DirectEntryService.buildChangeRequestPayloads(
            entryId: "ent-036",
            expectedVersion: 2,
            baseline: defaultDetail,
            input: editedInput,
            reason: "Cập nhật họ tên và tài khoản ngân hàng",
            idempotencyKey: "cr-multi-001"
        )
        guard case .success(let payloads, _) = payloadsRes else {
            XCTFail("Expected split payloads to succeed")
            return
        }
        XCTAssertEqual(payloads.count, 2)
        for p in payloads {
            let items = try XCTUnwrap(p["items"] as? [[String: Any]])
            XCTAssertEqual(items.count, 1)
            if (items[0]["target_kind"] as? String) == "PAYMENT" {
                let proposal = try XCTUnwrap(items[0]["proposal"] as? [String: Any])
                XCTAssertNil(proposal["bank_name"], "PAYMENT change-request must strip bank_name")
                XCTAssertEqual(Set(proposal.keys), Set(["state", "account_number", "bank_id", "account_holder_name"]))
            }
        }

        let baseUrl = "https://cr-seq-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            Self.makeJsonResponse(req, statusCode: 201, json: #"{"ok":true,"data":{"request_id":"req-1"}}"#)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let client = makeMockHttpClientForHost(baseUrl)
        let service = DirectEntryService(httpClient: client)
        let submitRes = await service.submitChangeRequest(
            entryId: "ent-036",
            expectedVersion: 2,
            baseline: defaultDetail,
            input: editedInput,
            reason: "Cập nhật họ tên và tài khoản ngân hàng",
            idempotencyKey: "cr-multi-001"
        )
        guard case .success = submitRes else {
            XCTFail("Expected sequential submitChangeRequest to succeed")
            return
        }
        let sent = Self.recordedRequests(forBaseUrl: baseUrl)
        XCTAssertEqual(sent.count, 2)
        XCTAssertEqual(Self.headerValue(sent[0].headers, name: "Idempotency-Key"), "cr-multi-001-entry")
        XCTAssertEqual(Self.headerValue(sent[1].headers, name: "Idempotency-Key"), "cr-multi-001-payment")
    }

    func testV117Be769cbe18_058PrivilegedEditOffRequiresReason() async throws {
        let baseUrl = "https://priv-off-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        let client = makeMockHttpClientForHost(baseUrl)
        let service = DirectEntryService(httpClient: client)

        let resOffToOff = await service.submitPrivilegedEdit(
            entryId: "ent-off-1",
            expectedEntryVersion: 1,
            patch: [
                "employment_status": [
                    "status": "OFF",
                    "effective_date": "2026-12-02",
                    "leave_reason": "Đổi lý do nghỉ"
                ]
            ],
            reason: "   ",
            originalEmploymentStatus: "OFF"
        )
        guard case .failure(_, let status, let code, _) = resOffToOff else {
            XCTFail("Editing OFF -> OFF date/reason without reason must fail locally before HTTP")
            return
        }
        XCTAssertEqual(status, 400)
        XCTAssertEqual(code, "WORKER_EDIT_REASON_REQUIRED")
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty)
    }

    @MainActor
    func testV117Be769cbe18_CrmBodDisputeResolverAgentGuardsAndStopCare() async throws {
        // 1. Manager stop-care actions exclude PROPOSE_STOP_CARE
        XCTAssertEqual(
            CrmStopCareAction.managerActions,
            [.moveToStopCare, .rejectStopCareProposal, .restoreToPool]
        )

        // 2. Agent outcomes exclude CONNECTED_DO_NOT_CONTACT & fail-closed builder
        XCTAssertFalse(CrmAttemptOutcome.agentAllowedOutcomes.contains(.connectedDoNotContact))
        let dncBlocked = CrmContract.buildLogAttemptPayload(
            expectedVersion: 1,
            channel: .call,
            outcome: .connectedDoNotContact,
            isAgentOnly: true
        )
        if case .success = dncBlocked {
            XCTFail("Agent MUST be blocked from logging CONNECTED_DO_NOT_CONTACT")
        }

        // 3. Pure BOD viewer & pure Dispute Resolver make 0 calls to /api/crm/leads or /disputes/lookup
        let baseUrl = "https://crm-rbac-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        let ctx = makeIsolatedAppContext(scopePrefix: "v117.crm.rbac", baseUrl: baseUrl)
        defer { ctx.cleanup(); MockURLProtocol.resetRecordedUrls() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "u-dispute", username: "resolver.1", fullName: "Resolver", permissions: [], allowedWorkerTabs: [])
        vm.isAuthenticated = true
        vm.crmAccess = CrmAccessContext(
            canAccess: true,
            isFullAdmin: false,
            roles: [.crmDisputeResolver],
            canOperateLeads: false,
            canSelfClaimQueue: false,
            canManageCrm: false,
            canResolveDisputes: true,
            canAdminCrm: false,
            canViewBodAnalytics: false,
            actorPersonId: nil
        )

        await vm.loadCrmLeads(reset: true)
        await vm.loadCrmPolicyAndPresets()
        let lookupRes = await vm.lookupCrmDisputes(phoneOrCccd: "0988000111")
        if case .success = lookupRes { XCTFail("Dispute resolver without canOperateLeads must fail lookupCrmDisputes") }
        let createRes = await vm.createCrmDispute(entryId: "e1", reason: "test")
        XCTAssertFalse(createRes)
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty)
    }

    func testV117Be769cbe18_127_128WorkReportReviewDetailAndLabels() async throws {
        let item = WorkReportsAndReportingService.parseReviewItem([
            "obligation_id": "ob-127",
            "submission_id": "sub-127",
            "assignee_display_name": "Lê Minh Hoàng",
            "assignee_app_user_id": "u-hoang-01",
            "team_display_name": "Nhóm Tuyển Dụng 01"
        ])
        XCTAssertEqual(item.reporterName, "Lê Minh Hoàng")
        XCTAssertEqual(item.reporterCode, "u-hoang-01")
        XCTAssertEqual(item.unitName, "Nhóm Tuyển Dụng 01")

        let baseUrl = "https://wr-detail-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let json = """
            {
              "ok": true,
              "detail": {
                "obligation": {"obligation_id": "ob-127", "period_type": "WEEKLY", "period_key": "2026-W50"},
                "template": {
                  "display_name": "Báo cáo tuần",
                  "schema_json": {
                    "sections": [
                      {"id": "s1", "title": "Mục 1", "fields": [{"id": "f1", "label": "Số hồ sơ", "type": "number"}]}
                    ]
                  }
                },
                "submission": {"submission_id": "sub-127", "version": 4, "state": "SUBMITTED"},
                "current_revision": {"payload_json": {"f1": 18}},
                "assignee_display_name": "Lê Minh Hoàng",
                "team_display_name": "Nhóm Tuyển Dụng 01"
              }
            }
            """
            return Self.makeJsonResponse(req, statusCode: 200, json: json)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let service = WorkReportsAndReportingService(httpClient: makeMockHttpClientForHost(baseUrl))
        let res = await service.fetchReviewSubmissionDetail(obligationIdUuid: "ob-127", fallback: item)
        guard case .success(let detail, _) = res else {
            XCTFail("Expected fetchReviewSubmissionDetail to succeed")
            return
        }
        XCTAssertEqual(detail.version, 4)
        XCTAssertEqual(detail.sections.count, 1)
        XCTAssertEqual(detail.formPayload["f1"], "18")
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).first?.contains("/api/work-reports/reviews/ob-127") == true)
    }

    func testV117Be769cbe18_113SalaryAdvancePortraitNotBlocked() {
        let worker = SalaryAdvanceWorkerOption(
            workerEntryId: "ent-113",
            employeeCode: "hrp-1226-000113",
            displayName: "Phạm Văn C",
            employmentStatus: "ON",
            providerType: "hrp",
            hasPortrait: false,
            isEligible: true,
            ineligibleReasons: []
        )
        let desc = SalaryAdvanceContract.describeWorkerEligibility(worker)
        XCTAssertTrue(desc.isEligible)
        XCTAssertNil(desc.blockingMessage)
        XCTAssertTrue(desc.reasonLabels.isEmpty)
    }

    func testV117Be769cbe18_047_055PortraitPreviewAndCrossOriginRedirectSanitizer() throws {
        let detail = DirectEntryService.parseWorkerEntryDetail([
            "entry": [
                "entry_id": "ent-portrait-1",
                "documents": [
                    ["document_id": "doc-portrait-1", "document_type": "WORKER_PORTRAIT", "upload_status": "READY"]
                ]
            ]
        ])
        XCTAssertEqual(detail.portraitPreviewPath, "/api/direct-entry/entries/ent-portrait-1/documents/doc-portrait-1/preview")
        XCTAssertEqual(detail.portraitDownloadPath, "/api/direct-entry/entries/ent-portrait-1/documents/doc-portrait-1/preview")
        let portraitDoc = try XCTUnwrap(detail.documents.first(where: { $0.docType == "WORKER_PORTRAIT" }))
        XCTAssertNil(portraitDoc.downloadPath)

        var req = URLRequest(url: URL(string: "https://pub.r2.cloudflarestorage.com/bucket/portrait.jpg")!)
        req.setValue("sid=secret", forHTTPHeaderField: "Cookie")
        req.setValue("Bearer abc", forHTTPHeaderField: "Authorization")
        req.setValue("https://bi.hrpartner.vn", forHTTPHeaderField: "Origin")
        req.setValue("1.1.7.13122026", forHTTPHeaderField: "X-App-Version")
        req.setValue("196", forHTTPHeaderField: "X-App-Build")
        req.setValue("com.aistudio.minibi.hrpbia", forHTTPHeaderField: "X-App-Id")
        req.setValue("image/jpeg", forHTTPHeaderField: "Accept")

        let cross = BackendHttpClient.sanitizedCrossOriginRedirectRequest(
            originalUrl: URL(string: "https://bi.hrpartner.vn/api/direct-entry/entries/1/documents/2/preview"),
            redirectedRequest: req
        )
        XCTAssertNil(cross.value(forHTTPHeaderField: "Cookie"))
        XCTAssertNil(cross.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(cross.value(forHTTPHeaderField: "Origin"))
        XCTAssertNil(cross.value(forHTTPHeaderField: "X-App-Version"))
        XCTAssertNil(cross.value(forHTTPHeaderField: "X-App-Build"))
        XCTAssertNil(cross.value(forHTTPHeaderField: "X-App-Id"))
        XCTAssertEqual(cross.value(forHTTPHeaderField: "Accept"), "image/jpeg")

        var sameOriginReq = req
        sameOriginReq.url = URL(string: "https://bi.hrpartner.vn/api/other")!
        let same = BackendHttpClient.sanitizedCrossOriginRedirectRequest(
            originalUrl: URL(string: "https://bi.hrpartner.vn/api/start"),
            redirectedRequest: sameOriginReq
        )
        XCTAssertEqual(same.value(forHTTPHeaderField: "Cookie"), "sid=secret")
    }

    func testV117Be769cbe18_P2RetiredRoutesTeamListLeaveNestedAndErrors() async throws {
        let baseUrl = "https://p2-checks-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path.contains("/api/admin/catalog/teams") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"list":{"teams":[{"team_id":"t-9","team_code":"TEAM9","display_name":"Nhóm 9"}]}}}"#
                )
            }
            if path == "/api/leave/requests" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: #"{"ok":true,"data":{"request":{"request_id":"11111111-1111-4111-8111-111111111199","status":"PENDING"}}}"#
                )
            }
            if path.hasSuffix("/withdraw") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"request":{"status":"WITHDRAWN"}}}"#
                )
            }
            if path.hasSuffix("/decision") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"request":{"status":"APPROVED"}}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let client = makeMockHttpClientForHost(baseUrl)
        let notif = NotificationService(httpClient: client)
        _ = await notif.fetchNotifications()
        _ = await notif.markAsRead(notificationId: 1)
        _ = await notif.markAllAsRead()

        let outboxDir = FileManager.default.temporaryDirectory.appendingPathComponent("outbox-\(UUID().uuidString)")
        let outbox = AttendanceOutboxService(
            httpClient: client,
            timeAnchorManager: AttendanceTimeAnchorManager(httpClient: client, keychain: KeychainStore(serviceName: "t-\(UUID().uuidString)")),
            customStorageDirectory: outboxDir
        )
        _ = await outbox.exportAttendanceReport(userKey: "u1")
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty, "Retired notification & attendance export calls must emit 0 HTTP requests")

        let reporting = WorkReportsAndReportingService(httpClient: client)
        let teamMap = await reporting.fetchAdminTeamCodeMap(canManageTeamCatalog: true)
        XCTAssertEqual(teamMap["nhóm 9"], "TEAM9")

        let leave = LeaveService(httpClient: client)
        let leaveId = "11111111-1111-4111-8111-111111111199"
        let createRes = await leave.createLeaveRequest(days: [LeaveDraftDayInput(leaveDate: "2026-12-20")], reason: "Nghỉ phép")
        if case .success(let rid, _) = createRes { XCTAssertEqual(rid, leaveId) } else { XCTFail("Leave create nested data.request failed") }
        let withdrawRes = await leave.withdrawLeaveRequest(requestId: leaveId, expectedRowVersion: 1, reason: "Hủy")
        if case .success(let st, _) = withdrawRes { XCTAssertEqual(st, "WITHDRAWN") } else { XCTFail("Leave withdraw nested data.request failed") }
        let decideRes = await leave.decideLeaveRequest(requestId: leaveId, decision: "APPROVE", expectedRowVersion: 1, reason: nil)
        if case .success(let st, _) = decideRes { XCTAssertEqual(st, "APPROVED") } else { XCTFail("Leave decide nested data.request failed") }

        let stateConflictMsg = SalaryAdvanceContract.describeSalaryAdvanceError(
            code: "SALARY_ADVANCE_STATE_CONFLICT",
            httpStatus: 409,
            fallback: nil
        )
        XCTAssertEqual(stateConflictMsg, BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_STATE_CONFLICT"])
        XCTAssertNotNil(BackendHttpClient.codeMessagesVi["INTAKE_PENDING_CANNOT_OFFBOARD"])
        XCTAssertNotNil(BackendHttpClient.codeMessagesVi["LOAN_ZERO_KPI_RECRUITER_LOCKED"])
        XCTAssertNotNil(BackendHttpClient.codeMessagesVi["WORKER_EXPORT_ROW_LIMIT_EXCEEDED"])
    }

    func testV117Be769cbe18_AppClientHeadersOnBiAndAbsentOnR2Put() async throws {
        let baseUrl = "https://hdr-bi-\(UUID().uuidString.prefix(8).lowercased()).test"
        let r2Url = "https://pub.r2.cloudflarestorage.com/upload-\(UUID().uuidString.prefix(8).lowercased()).jpg"
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let headers = BackendHttpClient.resolvedAppClientHeaders(
            infoDictionary: [
                "APP_DISPLAY_VERSION": "1.1.7.13122026",
                "CFBundleShortVersionString": "1.1.7",
                "CFBundleVersion": "196"
            ],
            bundleIdentifier: "com.aistudio.minibi.hrpbia"
        )
        XCTAssertEqual(headers["X-App-Version"], "1.1.7.13122026")
        XCTAssertEqual(headers["X-App-Build"], "196")
        XCTAssertEqual(headers["X-App-Id"], "com.aistudio.minibi.hrpbia")

        let client = makeMockHttpClientForHost(baseUrl)
        let apiReq = try XCTUnwrap(client.makeRequest(method: "GET", path: "/api/auth/session"))
        XCTAssertFalse((apiReq.value(forHTTPHeaderField: "X-App-Version") ?? "").isEmpty)
        XCTAssertFalse((apiReq.value(forHTTPHeaderField: "X-App-Build") ?? "").isEmpty)
        XCTAssertFalse((apiReq.value(forHTTPHeaderField: "X-App-Id") ?? "").isEmpty)

        let sseReq = try client.makeSseRequest()
        XCTAssertFalse((sseReq.value(forHTTPHeaderField: "X-App-Version") ?? "").isEmpty)
        XCTAssertFalse((sseReq.value(forHTTPHeaderField: "X-App-Build") ?? "").isEmpty)
        XCTAssertFalse((sseReq.value(forHTTPHeaderField: "X-App-Id") ?? "").isEmpty)

        _ = await client.uploadMultipart(
            path: "/api/workers/1/contract-file",
            fileName: "test.pdf",
            mimeType: "application/pdf",
            fileData: Data("pdf".utf8)
        )
        let uploadReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).last)
        XCTAssertNotNil(Self.headerValue(uploadReq.headers, name: "X-App-Version"))
        XCTAssertNotNil(Self.headerValue(uploadReq.headers, name: "X-App-Build"))
        XCTAssertNotNil(Self.headerValue(uploadReq.headers, name: "X-App-Id"))

        // Verify presigned R2 PUT request does not attach X-App-*, Cookie, or Origin headers
        let r2PutReq = try XCTUnwrap(
            client.makePresignedPutRequest(
                uploadUrl: r2Url,
                fileData: Data("img".utf8),
                contentType: "image/jpeg"
            )
        )
        XCTAssertNil(r2PutReq.value(forHTTPHeaderField: "X-App-Version"))
        XCTAssertNil(r2PutReq.value(forHTTPHeaderField: "X-App-Build"))
        XCTAssertNil(r2PutReq.value(forHTTPHeaderField: "X-App-Id"))
        XCTAssertNil(r2PutReq.value(forHTTPHeaderField: "Cookie"))
        XCTAssertNil(r2PutReq.value(forHTTPHeaderField: "Origin"))
        XCTAssertEqual(r2PutReq.value(forHTTPHeaderField: "Content-Type"), "image/jpeg")
    }

    // MARK: - CCCD Intake Guards & Existing Profile Lock Tests

    @MainActor
    func testCccdIntakeGuards_AddRowCopiesContextAndBlocksNonResolvedLookupStatuses() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let recruiterUuid = "11111111-1111-4111-8111-111111111111"
        MockURLProtocol.requestHandler = { req in
            if req.url?.path == "/api/direct-entry/worker-profiles/lookup" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"status":"NOT_FOUND"}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "intake.guards1")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-intake-1",
            username: "nvtd.intake",
            fullName: "NVTD Một",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Alpha")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: recruiterUuid, displayName: "NVTD Một", providerType: "hrp")]
        )

        let row1Id = try XCTUnwrap(vm.newWorkerDraftRows.first?.rowId)
        vm.updateNewWorkerDraftRow(rowId: row1Id) { row in
            row.projectId = "proj-1"
            row.duAn = "Dự án Alpha"
            row.recruiterId = recruiterUuid
            row.nguoiTuyen = "NVTD Một"
        }

        vm.addNewWorkerDraftRow()
        XCTAssertEqual(vm.newWorkerDraftRows.count, 2)
        let row2 = vm.newWorkerDraftRows[1]
        XCTAssertEqual(row2.projectId, "proj-1")
        XCTAssertEqual(row2.duAn, "Dự án Alpha")
        XCTAssertEqual(row2.recruiterId, recruiterUuid)
        XCTAssertEqual(row2.nguoiTuyen, "NVTD Một")

        // Typing 12 digits leaves status `.idle` immediately -> NOT ready for intake
        vm.updateNewWorkerDraftCccd(rowId: row2.rowId, rawCccd: "001234567890")
        XCTAssertEqual(vm.newWorkerDraftRows[1].lookupStatus, .idle)
        XCTAssertFalse(vm.newWorkerDraftRows[1].isReadyForIntake(isLegacyMode: false))

        // Check `.idle`, `.loading`, `.needsReconciliation`, `.networkError` on draft model
        var statusDraft = vm.newWorkerDraftRows[1]
        statusDraft.ngayVaoLam = "08/12/2026"
        for blockedStatus in [WorkerLookupStatus.idle, .loading, .needsReconciliation, .networkError] {
            statusDraft.lookupStatus = blockedStatus
            XCTAssertFalse(statusDraft.isReadyForIntake(isLegacyMode: false), "Status \(blockedStatus) must block intake")
        }

        // CCCD / lookup error MUST appear BEFORE `"Vui lòng chọn Dự án."` even when projectId/duAn are empty
        var emptyProjectDraft = NewWorkerEntryDraft(
            projectId: "",
            soCccd: "001234",
            duAn: "",
            recruiterId: "",
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: ""
        )
        let shortCccdErr = try XCTUnwrap(emptyProjectDraft.validateIntakeError(isLegacyMode: false))
        XCTAssertNotEqual(shortCccdErr, "Vui lòng chọn Dự án.")

        emptyProjectDraft.soCccd = "001234567890"
        for blockedStatus in [WorkerLookupStatus.idle, .loading, .needsReconciliation, .networkError] {
            emptyProjectDraft.lookupStatus = blockedStatus
            let lookupErr = try XCTUnwrap(emptyProjectDraft.validateIntakeError(isLegacyMode: false))
            XCTAssertNotEqual(lookupErr, "Vui lòng chọn Dự án.", "Lookup error for \(blockedStatus) must precede project error")
        }

        // Temporary loan without `loanHomeEntryId` must block intake and mention dự án gốc
        let invalidLoanDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn Mượn",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            workerId: "aaaa1111-1111-4111-8111-111111111111",
            lookupStatus: .existing,
            assignmentKind: "TEMPORARY_LOAN",
            loanHomeEntryId: nil
        )
        XCTAssertTrue(invalidLoanDraft.isTemporaryLoan)
        XCTAssertFalse(invalidLoanDraft.isReadyForIntake(isLegacyMode: false))
        let loanErr = try XCTUnwrap(invalidLoanDraft.validateIntakeError(isLegacyMode: false))
        XCTAssertTrue(loanErr.lowercased().contains("dự án gốc"))

        // `submitNewWorkerDraftBatch()` emits 0 `/worker-profiles` or `/projects` calls when all rows are blocked
        await vm.lookupDirectEntryDraftCccd(rowId: row2.rowId, force: true)
        MockURLProtocol.resetRecordedUrls()
        let baseRow = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "NLĐ Chưa Sẵn Sàng",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một"
        )
        var rIdle = baseRow; rIdle.rowId = UUID().uuidString; rIdle.lookupStatus = .idle
        var rLoading = baseRow; rLoading.rowId = UUID().uuidString; rLoading.lookupStatus = .loading
        var rRecon = baseRow; rRecon.rowId = UUID().uuidString; rRecon.lookupStatus = .needsReconciliation
        var rNetErr = baseRow; rNetErr.rowId = UUID().uuidString; rNetErr.lookupStatus = .networkError
        vm.newWorkerDraftRows = [rIdle, rLoading, rRecon, rNetErr]

        await vm.submitNewWorkerDraftBatch()
        XCTAssertFalse(MockURLProtocol.recordedUrls().contains(where: { $0.contains("/worker-profiles") || $0.contains("/projects") }))
        XCTAssertTrue(vm.bannerIsError)
        XCTAssertFalse((vm.bannerMessage ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    @MainActor
    func testCccdIntakeGuards_NotFoundValidationAndTwoStepCreateThenAttach() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let recruiterUuid = "11111111-1111-4111-8111-111111111111"
        let workerId1 = "aaaa1111-1111-4111-8111-111111111111"
        let entryId1 = "eeee1111-1111-4111-8111-111111111111"

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/worker-profiles" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "outcome": "CREATED",
                      "created": true,
                      "replayed": false,
                      "profile": {
                        "worker_id": "\(workerId1)",
                        "worker_code": "NLD-2026-000201",
                        "display_name": "Nguyễn Văn Mới",
                        "national_id": "001234567890",
                        "version": 1,
                        "allowed_actions": { "can_intake_edit": true, "can_attach_project": true }
                      }
                    }
                    """
                )
            }
            if path == "/api/direct-entry/worker-profiles/\(workerId1)/projects" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "outcome": "CREATED",
                      "created": true,
                      "replayed": false,
                      "worker_id": "\(workerId1)",
                      "worker_code": "NLD-2026-000201",
                      "entry_id": "\(entryId1)",
                      "employee_code": "hrp-2026-000601",
                      "submission_state": "SUBMITTED",
                      "project_id": "proj-1",
                      "first_work_date": "2026-12-08",
                      "visible": true
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "intake.guards2")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-intake-2",
            username: "nvtd.intake2",
            fullName: "NVTD Một",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Alpha")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: recruiterUuid, displayName: "NVTD Một", providerType: "hrp")]
        )

        var draft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "   ",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            lookupStatus: .notFound
        )
        XCTAssertFalse(draft.isReadyForIntake(isLegacyMode: false))
        let missingNameErr = try XCTUnwrap(draft.validateIntakeError(isLegacyMode: false))
        XCTAssertTrue(missingNameErr.lowercased().contains("họ") || missingNameErr.lowercased().contains("tên"))

        draft.hoTen = "Nguyễn Văn Mới"
        XCTAssertTrue(draft.isReadyForIntake(isLegacyMode: false))
        XCTAssertNil(draft.validateIntakeError(isLegacyMode: false))

        vm.newWorkerDraftRows = [draft]
        MockURLProtocol.resetRecordedUrls()
        await vm.submitNewWorkerDraftBatch()

        let recorded = MockURLProtocol.recordedRequests()
        let createIdx = try XCTUnwrap(recorded.firstIndex(where: { $0.url.hasSuffix("/api/direct-entry/worker-profiles") && $0.method == "POST" }))
        let attachIdx = try XCTUnwrap(recorded.firstIndex(where: { $0.url.hasSuffix("/api/direct-entry/worker-profiles/\(workerId1)/projects") && $0.method == "POST" }))
        XCTAssertLessThan(createIdx, attachIdx)
        XCTAssertFalse(vm.bannerIsError)
    }

    @MainActor
    func testCccdIntakeGuards_ExistingProfileDirectAttachCccdLockAndUnlockReset() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let recruiterUuid = "11111111-1111-4111-8111-111111111111"
        let workerId1 = "aaaa1111-1111-4111-8111-111111111111"
        let entryId1 = "eeee1111-1111-4111-8111-111111111111"

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/worker-profiles/lookup" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"status":"NOT_FOUND"}"#)
            }
            if path == "/api/direct-entry/worker-profiles/\(workerId1)/projects" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "outcome": "CREATED",
                      "created": true,
                      "replayed": false,
                      "worker_id": "\(workerId1)",
                      "worker_code": "NLD-2026-000301",
                      "entry_id": "\(entryId1)",
                      "employee_code": "hrp-2026-000701",
                      "submission_state": "SUBMITTED",
                      "project_id": "proj-1",
                      "first_work_date": "2026-12-08",
                      "visible": true
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "intake.guards3")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-intake-3",
            username: "nvtd.intake3",
            fullName: "NVTD Một",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Alpha")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: recruiterUuid, displayName: "NVTD Một", providerType: "hrp")]
        )

        // `.existing` without `workerId` must NOT be ready for intake
        let missingWorkerIdDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn Gốc",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            workerId: nil,
            lookupStatus: .existing
        )
        XCTAssertFalse(missingWorkerIdDraft.isReadyForIntake(isLegacyMode: false))
        XCTAssertNotNil(missingWorkerIdDraft.validateIntakeError(isLegacyMode: false))

        // `.existing` with `workerId` skips Step 1 create and directly calls Step 2 attach
        let existingDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn Gốc",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            workerId: workerId1,
            workerCode: "NLD-2026-000301",
            profileVersion: 3,
            lookupStatus: .existing
        )
        XCTAssertTrue(existingDraft.isReadyForIntake(isLegacyMode: false))
        XCTAssertNil(existingDraft.validateIntakeError(isLegacyMode: false))

        vm.newWorkerDraftRows = [existingDraft]
        MockURLProtocol.resetRecordedUrls()
        await vm.submitNewWorkerDraftBatch()
        let recorded = MockURLProtocol.recordedRequests()
        XCTAssertEqual(recorded.filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles") && $0.method == "POST" }.count, 0)
        XCTAssertEqual(recorded.filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles/\(workerId1)/projects") && $0.method == "POST" }.count, 1)
        XCTAssertFalse(vm.bannerIsError)

        // While `.existing`: CCCD edits and QR/OCR apply are blocked; `unlockNewWorkerDraftCccd` resets & unlocks
        let lockedDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn Gốc",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            workerId: workerId1,
            workerCode: "NLD-2026-000301",
            profileVersion: 3,
            createIdempotencyKey: "idem-c-1",
            patchIdempotencyKey: "idem-p-1",
            attachIdempotencyKey: "idem-a-1",
            lookupStatus: .existing,
            lookupProfile: WorkerProfileSummary(
                workerId: workerId1,
                workerCode: "NLD-2026-000301",
                displayName: "Nguyễn Văn Gốc",
                nationalId: "001234567890",
                version: 3
            ),
            assignmentKind: "TEMPORARY_LOAN",
            loanHomeEntryId: "entry-home-1"
        )
        let lockedRowId = lockedDraft.rowId
        vm.newWorkerDraftRows = [lockedDraft]

        vm.updateNewWorkerDraftCccd(rowId: lockedRowId, rawCccd: "099888777666")
        XCTAssertEqual(vm.newWorkerDraftRows[0].soCccd, "001234567890")
        XCTAssertEqual(vm.newWorkerDraftRows[0].lookupStatus, .existing)

        let qrData = CccdQrData(
            soCccd: "099888777666",
            hoTen: "Trần Văn Đổi",
            ngaySinh: "01/01/1999",
            gioiTinh: "Nam",
            queQuan: "Hà Nội",
            ngayCap: "01/01/2023"
        )
        XCTAssertFalse(vm.applyDecodedCccdData(rowId: lockedRowId, data: qrData, onlyEmptyFields: false))
        XCTAssertEqual(vm.newWorkerDraftRows[0].soCccd, "001234567890")
        XCTAssertEqual(vm.newWorkerDraftRows[0].hoTen, "Nguyễn Văn Gốc")

        XCTAssertFalse(vm.applyDecodedCccdData(rowId: lockedRowId, data: qrData, onlyEmptyFields: true))
        XCTAssertEqual(vm.newWorkerDraftRows[0].soCccd, "001234567890")
        XCTAssertEqual(vm.newWorkerDraftRows[0].hoTen, "Nguyễn Văn Gốc")
        XCTAssertEqual(vm.newWorkerDraftRows[0].ngaySinh, "")
        XCTAssertEqual(vm.newWorkerDraftRows[0].queQuan, "")

        vm.unlockNewWorkerDraftCccd(rowId: lockedRowId)
        let unlocked = vm.newWorkerDraftRows[0]
        XCTAssertEqual(unlocked.lookupStatus, .idle)
        XCTAssertNil(unlocked.workerId)
        XCTAssertNil(unlocked.workerCode)
        XCTAssertNil(unlocked.profileVersion)
        XCTAssertNil(unlocked.lookupProfile)
        XCTAssertEqual(unlocked.assignmentKind, "STANDARD")
        XCTAssertNil(unlocked.loanHomeEntryId)
        XCTAssertNil(unlocked.createIdempotencyKey)
        XCTAssertNil(unlocked.patchIdempotencyKey)
        XCTAssertNil(unlocked.attachIdempotencyKey)

        vm.updateNewWorkerDraftCccd(rowId: lockedRowId, rawCccd: "099888777666")
        XCTAssertEqual(vm.newWorkerDraftRows[0].soCccd, "099888777666")
        await vm.lookupDirectEntryDraftCccd(rowId: lockedRowId, force: true)
    }

    func testCccdIntakeGuards_LegacyModeCompatibilityAllowsIdleWithValidCccd() throws {
        let draft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: "11111111-1111-4111-8111-111111111111",
            ngayVaoLam: "08/12/2026",
            nguoiTuyen: "NVTD Một",
            lookupStatus: .idle
        )
        XCTAssertTrue(draft.isReadyForSubmit)
        XCTAssertTrue(draft.isReadyForIntake(isLegacyMode: true))
        XCTAssertNil(draft.validateIntakeError(isLegacyMode: true))
        XCTAssertFalse(draft.isReadyForIntake(isLegacyMode: false))
        XCTAssertNotNil(draft.validateIntakeError(isLegacyMode: false))
    }

    // MARK: - UAT Parity Wave 2 Tests

    func testUatParity_TemporaryLoanAutoSwitchesVendorAndCtvToHrpDirect() throws {
        let cand1 = WorkerLoanHomeCandidate(
            entryId: "entry-home-1",
            employeeCode: "hrp-2026-000100",
            projectId: "proj-home",
            projectName: "Dự án Gốc",
            firstWorkDate: "2026-10-01"
        )
        let vendorRecruiterId = "22222222-2222-4222-8222-222222222222"
        let hrpRecruiterId = "11111111-1111-4111-8111-111111111111"

        // 1. Vendor draft -> auto-switches to .hrpDirect, clears vendor recruiter, picks loanHomeEntryId, forces "Đang làm"
        var vendorDraft = NewWorkerEntryDraft(
            projectId: "proj-loan",
            hoTen: "Nguyễn Văn Vendor",
            soCccd: "001234567890",
            duAn: "Dự án Mượn",
            providerType: "vendor",
            sourceMode: .vendor,
            recruiterId: vendorRecruiterId,
            trangThai: "Đang chờ việc",
            ngayVaoLam: "14/12/2026",
            nguoiTuyen: "Vendor ABC",
            workerId: "worker-1",
            lookupStatus: .existing
        )
        vendorDraft.applyTemporaryLoan(loanCandidates: [cand1])
        XCTAssertEqual(vendorDraft.assignmentKind, "TEMPORARY_LOAN")
        XCTAssertEqual(vendorDraft.loanHomeEntryId, cand1.entryId)
        XCTAssertEqual(vendorDraft.effectiveSourceMode, .hrpDirect)
        XCTAssertEqual(vendorDraft.providerType, "hrp")
        XCTAssertEqual(vendorDraft.recruiterId, "")
        XCTAssertEqual(vendorDraft.nguoiTuyen, "")
        XCTAssertEqual(vendorDraft.trangThai, "Đang làm")

        // 2. CTV draft -> auto-switches to .hrpDirect, clears collaboratorId, preserves HRP recruiter, forces "Đang làm"
        var ctvDraft = NewWorkerEntryDraft(
            projectId: "proj-loan",
            hoTen: "Trần Thị CTV",
            soCccd: "001234567891",
            duAn: "Dự án Mượn",
            providerType: "hrp",
            sourceMode: .ctv,
            collaboratorId: "ctv_hoa",
            collaboratorDisplayName: "Chị Hoa CTV",
            recruiterId: hrpRecruiterId,
            trangThai: "Đang chờ việc",
            ngayVaoLam: "14/12/2026",
            nguoiTuyen: "NVTD HRP",
            workerId: "worker-2",
            lookupStatus: .existing
        )
        ctvDraft.applyTemporaryLoan(loanCandidates: [cand1])
        XCTAssertEqual(ctvDraft.assignmentKind, "TEMPORARY_LOAN")
        XCTAssertEqual(ctvDraft.loanHomeEntryId, cand1.entryId)
        XCTAssertEqual(ctvDraft.effectiveSourceMode, .hrpDirect)
        XCTAssertEqual(ctvDraft.providerType, "hrp")
        XCTAssertEqual(ctvDraft.collaboratorId, "")
        XCTAssertEqual(ctvDraft.collaboratorDisplayName, "")
        XCTAssertEqual(ctvDraft.recruiterId, hrpRecruiterId)
        XCTAssertEqual(ctvDraft.nguoiTuyen, "NVTD HRP")
        XCTAssertEqual(ctvDraft.trangThai, "Đang làm")
    }

    func testUatParity_FriendlyProfileRevisionsHideTechnicalKeysAndBackfillNotes() throws {
        // 1. Technical keys are completely hidden
        let hiddenKeys = [
            "identity_status", "national_id_kind", "profile_candidate_id",
            "cccd_hash", "cccd_ref", "cccd_last4", "cccd_locked",
            "worker_id", "merged_from_worker_id", "source_entry_id",
            "version", "updated_by", "run_id",
            "custom_hash", "custom_ref", "custom_id"
        ]
        XCTAssertEqual(DirectEntryContract.formatRevisionChangedFieldsUi(hiddenKeys), [])

        // 2. Deduplicate CCCD keys & map known Vietnamese fields & unknown snake_case
        let dedupedCccd = DirectEntryContract.formatRevisionChangedFieldsUi([
            "national_id", "national_id_normalized", "cccd"
        ])
        XCTAssertEqual(dedupedCccd, ["Số CCCD"])

        let mappedFields = DirectEntryContract.formatRevisionChangedFieldsUi([
            "display_name", "phone", "project_id", "recruiter_id",
            "collaborator_id", "employment_status", "first_work_date"
        ])
        XCTAssertEqual(mappedFields.count, 7)
        for label in mappedFields {
            XCTAssertFalse(label.isEmpty)
            XCTAssertFalse(label.contains("_"), "Changed field label must be human Vietnamese, got: \(label)")
        }
        XCTAssertEqual(DirectEntryContract.formatRevisionChangedFieldsUi(["some_other_field"]), ["Thông tin khác"])

        // 3. System revision detection & source labels
        XCTAssertTrue(DirectEntryContract.isSystemRevision(source: "BACKFILL", reasonNote: nil))
        XCTAssertTrue(DirectEntryContract.isSystemRevision(source: "MIGRATION", reasonNote: nil))
        XCTAssertTrue(DirectEntryContract.isSystemRevision(source: "SYSTEM", reasonNote: nil))
        XCTAssertTrue(DirectEntryContract.isSystemRevision(source: "INTAKE_EDIT", reasonNote: "Phase 4 backfill"))
        XCTAssertTrue(DirectEntryContract.isSystemRevision(source: nil, reasonNote: "rehearsal sync"))
        XCTAssertFalse(DirectEntryContract.isSystemRevision(source: "INTAKE_EDIT", reasonNote: "Cập nhật số điện thoại"))

        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: "BACKFILL", reasonNote: nil, version: 1),
            "Đồng bộ từ hệ thống"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: "INTAKE_EDIT", reasonNote: "Phase 4 backfill", version: 2),
            "Đồng bộ từ hệ thống"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: nil, reasonNote: "rehearsal", version: 3),
            "Đồng bộ từ hệ thống"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: "", reasonNote: nil, version: 1),
            "Khởi tạo hồ sơ"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: nil, reasonNote: nil, version: 2),
            "Cập nhật thông tin"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: "CREATE", reasonNote: nil, version: 1),
            "Tạo hồ sơ mới"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: "INTAKE_EDIT", reasonNote: nil, version: 2),
            "Cập nhật thông tin"
        )
        for enumSource in ["PRIVILEGED_EDIT", "RECONCILE_MERGE", "CHANGE_REQUEST", "UNKNOWN_TECH_SOURCE"] {
            let label = DirectEntryContract.formatRevisionSourceLabel(source: enumSource, reasonNote: nil, version: 2)
            XCTAssertFalse(label.isEmpty)
            XCTAssertNotEqual(label, enumSource)
            XCTAssertFalse(label.contains("_"), "Source label must not leak raw enum \(enumSource)")
        }
        XCTAssertEqual(
            DirectEntryContract.formatRevisionSourceLabel(source: "Bổ sung từ tuyển dụng", reasonNote: nil, version: 2),
            "Bổ sung từ tuyển dụng"
        )

        // 4. Reason formatting & stripping technical parentheticals
        XCTAssertEqual(
            DirectEntryContract.formatRevisionReasonUi(source: "BACKFILL", reasonNote: "Phase 4 backfill (run_id=r1)"),
            "Đồng bộ hồ sơ từ dữ liệu hệ thống cũ"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionReasonUi(source: "INTAKE_EDIT", reasonNote: "Cập nhật SĐT mới (run_id=abc-123)"),
            "Cập nhật SĐT mới"
        )
        XCTAssertEqual(
            DirectEntryContract.formatRevisionReasonUi(source: "INTAKE_EDIT", reasonNote: "Điều chỉnh dự án (11111111-1111-4111-8111-111111111111)"),
            "Điều chỉnh dự án"
        )
        XCTAssertNil(
            DirectEntryContract.formatRevisionReasonUi(source: "INTAKE_EDIT", reasonNote: "(run_id=abc-123)")
        )

        // 5. Timestamp formatting in Asia/Ho_Chi_Minh
        XCTAssertEqual(
            DirectEntryContract.formatRevisionTimestampUi("2026-12-14T02:30:00Z"),
            "09:30 · 14/12/2026"
        )
    }

    @MainActor
    func testUatParity_ProposeChangeOneTapOpensSheetForNonDirectEditWorker() async throws {
        DirectEntryService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            DirectEntryService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let recruiterUuid = "11111111-1111-4111-8111-111111111111"
        let entryId1 = "eeee1111-1111-4111-8111-111111111111"
        let entryId2 = "eeee2222-2222-4222-8222-222222222222"

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/entries/\(entryId1)" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "entry": {
                        "entry_id": "\(entryId1)",
                        "employee_code": "hrp-2026-000801",
                        "version": 2,
                        "project_id": "proj-1",
                        "project_display": "Dự án Alpha",
                        "recruiter_id": "\(recruiterUuid)",
                        "recruiter_display": "NVTD Một",
                        "provider_type": "hrp",
                        "labor_type": "SEASONAL",
                        "first_work_date": "2026-12-01",
                        "employment_status": "ON",
                        "display_name": "Trần Văn Đề Xuất",
                        "national_id": "001234567890",
                        "allowed_actions": {
                          "direct_edit": false,
                          "propose_change": true
                        }
                      }
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "uat.proposeChange")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-propose-1",
            username: "nvtd.propose",
            fullName: "NVTD Một",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Alpha")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: recruiterUuid, displayName: "NVTD Một", providerType: "hrp")]
        )

        let workerPropose = WorkerItem(
            entryId: entryId1,
            maNld: entryId1,
            employeeCode: "hrp-2026-000801",
            entryVersion: 2,
            hoTen: "Trần Văn Đề Xuất",
            duAn: "Dự án Alpha",
            canProposeChange: true,
            canDirectEdit: false,
            projectId: "proj-1",
            recruiterId: recruiterUuid
        )
        await vm.openProposeChange(workerPropose)
        XCTAssertEqual(vm.proposeChangeWorkerTarget, workerPropose)
        XCTAssertFalse(vm.proposeChangeLoadingDetail)
        XCTAssertNotNil(vm.proposeChangeEntryDetail)
        XCTAssertEqual(vm.proposeChangeEntryDetail?.entryId, entryId1)
        XCTAssertNil(vm.proposeChangeErrorMessage)

        vm.closeProposeChange()
        XCTAssertNil(vm.proposeChangeWorkerTarget)
        XCTAssertNil(vm.proposeChangeEntryDetail)
        XCTAssertFalse(vm.proposeChangeLoadingDetail)
        XCTAssertNil(vm.proposeChangeErrorMessage)

        let workerNoPropose = WorkerItem(
            entryId: entryId2,
            maNld: entryId2,
            employeeCode: "hrp-2026-000802",
            hoTen: "NLĐ Chỉ Xem",
            canProposeChange: false,
            canDirectEdit: false,
            projectId: "proj-1",
            recruiterId: recruiterUuid
        )
        await vm.openProposeChange(workerNoPropose)
        XCTAssertNil(vm.proposeChangeWorkerTarget)
        XCTAssertNil(vm.proposeChangeEntryDetail)
    }

    @MainActor
    func testUatParity_HomeHeroBioSubtitleAndHrpProfileSelfEditFlow() async throws {
        HomeService.resetCapabilityCache()
        MockURLProtocol.resetRecordedUrls()
        defer {
            HomeService.resetCapabilityCache()
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        // 1. HomeLabels.resolveHeroSubtitle states
        XCTAssertEqual(
            HomeLabels.resolveHeroSubtitle(banner: HomeProfileBanner(profileState: "LINKED", readOnly: true, jobTitle: "Chuyên viên TD")),
            .bio("Chuyên viên TD")
        )
        XCTAssertEqual(
            HomeLabels.resolveHeroSubtitle(banner: HomeProfileBanner(profileState: "LINKED", readOnly: false, jobTitle: "   ")),
            .addBioPrompt
        )
        XCTAssertEqual(
            HomeLabels.resolveHeroSubtitle(banner: HomeProfileBanner(profileState: "LINKED", readOnly: false, jobTitle: nil)),
            .addBioPrompt
        )
        XCTAssertEqual(
            HomeLabels.resolveHeroSubtitle(banner: HomeProfileBanner(profileState: "LINKED", readOnly: true, jobTitle: "")),
            .hidden
        )
        XCTAssertEqual(HomeLabels.resolveHeroSubtitle(banner: nil), .hidden)

        // 2. HomeService.validateHrpProfileSelfEditInput rules
        XCTAssertNil(HomeService.validateHrpProfileSelfEditInput(
            phone: "0912 345 678",
            contactEmail: "user@hrpartner.vn",
            address: String(repeating: "b", count: 400),
            jobTitle: String(repeating: "a", count: 120)
        ))
        XCTAssertNotNil(HomeService.validateHrpProfileSelfEditInput(
            phone: nil, contactEmail: nil, address: nil, jobTitle: String(repeating: "a", count: 121)
        ))
        XCTAssertNotNil(HomeService.validateHrpProfileSelfEditInput(
            phone: nil, contactEmail: nil, address: nil, jobTitle: "Line 1\nLine 2"
        ))
        XCTAssertNotNil(HomeService.validateHrpProfileSelfEditInput(
            phone: nil, contactEmail: nil, address: nil, jobTitle: "Bio\u{0007}"
        ))
        XCTAssertNotNil(HomeService.validateHrpProfileSelfEditInput(
            phone: "1234567", contactEmail: nil, address: nil, jobTitle: nil
        ))
        XCTAssertNotNil(HomeService.validateHrpProfileSelfEditInput(
            phone: "abc123456", contactEmail: nil, address: nil, jobTitle: nil
        ))
        XCTAssertNotNil(HomeService.validateHrpProfileSelfEditInput(
            phone: nil, contactEmail: "bad-email", address: nil, jobTitle: nil
        ))
        XCTAssertNotNil(HomeService.validateHrpProfileSelfEditInput(
            phone: nil, contactEmail: nil, address: String(repeating: "b", count: 401), jobTitle: nil
        ))

        // 3. Self-edit PATCH contract, sticky Idempotency-Key on timeout retry, 409 VERSION_CONFLICT auto-refresh, and live Hero update
        let personId = "99999999-1111-4111-8111-111111111111"
        var serverVersion = 2
        var patchMode = "timeout_once" // "timeout_once" | "version_conflict" | "ok"
        var timeoutFired = false

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"

            if path == "/api/hrp-profiles/me" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "profile": {
                        "profile_state": "LINKED",
                        "viewer_mode": "SELF",
                        "can_edit_fields": true,
                        "read_only": false,
                        "person": {
                          "person_id": "\(personId)",
                          "employee_code": "NV001",
                          "full_name": "Nguyễn Tự Sửa",
                          "status": "ACTIVE",
                          "phone": null,
                          "contact_email": "old@hrpartner.vn",
                          "address": "Hà Nội",
                          "job_title": null,
                          "version": \(serverVersion),
                          "updated_at": "2026-12-14T02:00:00Z",
                          "missing_fields": ["job_title", "phone"]
                        }
                      }
                    }
                    """
                )
            }

            if path == "/api/hrp-profiles/\(personId)" && method == "PATCH" {
                if patchMode == "timeout_once" && !timeoutFired {
                    timeoutFired = true
                    throw URLError(.timedOut)
                }
                if patchMode == "version_conflict" {
                    serverVersion = 3
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 409,
                        json: #"{"ok":false,"error":{"code":"VERSION_CONFLICT","message":"Hồ sơ đã được cập nhật ở phiên khác"}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "replayed": false,
                      "person_id": "\(personId)",
                      "version": 4,
                      "phone": "0912345678",
                      "contact_email": null,
                      "address": "TP.HCM",
                      "job_title": "Trưởng nhóm Tuyển dụng",
                      "updated_at": "2026-12-14T03:00:00Z",
                      "audit_event_id": "audit-1"
                    }
                    """
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "uat.hrpSelfEdit")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-self-1",
            username: "nv.self",
            fullName: "Nguyễn Tự Sửa",
            roleLabel: "Admin",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true
        vm.homeSummary = HomeSummaryPayload(
            actor: HomeActorSummary(appUserId: "u-self-1", displayName: "Nguyễn Tự Sửa", personId: personId, employeeCode: "NV001"),
            profileBanner: HomeProfileBanner(
                profileState: "LINKED",
                readOnly: false,
                missingFields: ["job_title", "phone"],
                personId: personId,
                employeeCode: "NV001",
                jobTitle: nil
            )
        )

        await vm.openHrpProfileSheet(startInEditMode: true)
        XCTAssertTrue(vm.hrpProfileStartInEditMode)
        XCTAssertEqual(vm.hrpProfile?.person?.version, 2)
        XCTAssertEqual(vm.hrpProfile?.canEditFields, true)
        XCTAssertEqual(vm.hrpProfile?.readOnly, false)

        // Attempt 1: timeout -> captures PATCH payload contract & sticky Idempotency-Key
        MockURLProtocol.resetRecordedUrls()
        patchMode = "timeout_once"
        let okTimeout = await vm.saveHrpProfileSelfEdit(
            phone: "0912345678",
            contactEmail: "",
            address: "TP.HCM",
            jobTitle: "Trưởng nhóm Tuyển dụng",
            reason: ""
        )
        XCTAssertFalse(okTimeout)
        let patchReq1 = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.method == "PATCH" }))
        XCTAssertTrue(patchReq1.url.hasSuffix("/api/hrp-profiles/\(personId)"))
        XCTAssertFalse(patchReq1.url.contains("?"))
        XCTAssertNotNil(Self.headerValue(patchReq1.headers, name: "Origin"))
        let idem1 = try XCTUnwrap(Self.headerValue(patchReq1.headers, name: "Idempotency-Key"))
        let body1 = try XCTUnwrap(Self.parseJsonDictionary(patchReq1.bodyString))
        XCTAssertEqual(
            Set(body1.keys),
            ["expected_version", "phone", "contact_email", "address", "job_title", "reason", "idempotency_key"]
        )
        XCTAssertEqual(body1["expected_version"] as? Int, 2)
        XCTAssertTrue(body1["contact_email"] is NSNull, "Empty text field MUST serialize as JSON null")
        XCTAssertEqual(body1["reason"] as? String, HomeService.defaultSelfEditReason)
        XCTAssertEqual(body1["idempotency_key"] as? String, idem1)

        // Attempt 2: retry on 409 VERSION_CONFLICT -> reuses exact same Idempotency-Key, refreshes version to 3
        MockURLProtocol.resetRecordedUrls()
        patchMode = "version_conflict"
        let okConflict = await vm.saveHrpProfileSelfEdit(
            phone: "0912345678",
            contactEmail: "",
            address: "TP.HCM",
            jobTitle: "Trưởng nhóm Tuyển dụng",
            reason: ""
        )
        XCTAssertFalse(okConflict)
        let patchReq2 = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.method == "PATCH" }))
        XCTAssertEqual(Self.headerValue(patchReq2.headers, name: "Idempotency-Key"), idem1, "Timeout retry MUST reuse exact same Idempotency-Key")
        XCTAssertNotNil(vm.hrpProfileSaveError)
        XCTAssertTrue(MockURLProtocol.recordedUrls().contains(where: { $0.hasSuffix("/api/hrp-profiles/me") }), "409 conflict MUST refresh /api/hrp-profiles/me")
        XCTAssertEqual(vm.hrpProfile?.person?.version, 3)

        // Attempt 3: retry after 409 conflict -> uses refreshed expected_version=3 and new Idempotency-Key, updates profile & Hero subtitle
        MockURLProtocol.resetRecordedUrls()
        patchMode = "ok"
        let okSaved = await vm.saveHrpProfileSelfEdit(
            phone: "0912345678",
            contactEmail: "",
            address: "TP.HCM",
            jobTitle: "Trưởng nhóm Tuyển dụng",
            reason: nil
        )
        XCTAssertTrue(okSaved)
        let patchReq3 = try XCTUnwrap(MockURLProtocol.recordedRequests().first(where: { $0.method == "PATCH" }))
        let idem3 = try XCTUnwrap(Self.headerValue(patchReq3.headers, name: "Idempotency-Key"))
        XCTAssertNotEqual(idem3, idem1, "Retry after 409 VERSION_CONFLICT MUST rotate Idempotency-Key")
        let body3 = try XCTUnwrap(Self.parseJsonDictionary(patchReq3.bodyString))
        XCTAssertEqual(body3["expected_version"] as? Int, 3)
        XCTAssertEqual(body3["reason"] as? String, HomeService.defaultSelfEditReason)

        XCTAssertEqual(vm.hrpProfile?.person?.version, 4)
        XCTAssertEqual(vm.hrpProfile?.person?.jobTitle, "Trưởng nhóm Tuyển dụng")
        XCTAssertEqual(vm.hrpProfile?.person?.phone, "0912345678")
        XCTAssertNil(vm.hrpProfile?.person?.contactEmail)
        XCTAssertEqual(vm.hrpProfile?.person?.address, "TP.HCM")
        XCTAssertEqual(vm.homeSummary?.profileBanner?.jobTitle, "Trưởng nhóm Tuyển dụng")
        XCTAssertEqual(
            HomeLabels.resolveHeroSubtitle(banner: vm.homeSummary?.profileBanner),
            .bio("Trưởng nhóm Tuyển dụng")
        )
        XCTAssertFalse(vm.hrpProfileStartInEditMode)
        XCTAssertNil(vm.hrpProfileSaveError)
    }

    // MARK: - CRM Mobile Đợt 2 — Omnichannel Inbox (Zalo OA & Fanpage) Native iOS XCTests

    @MainActor
    func testCrmInbox_RoleTabsRbacCopyHygieneAndZeroBodPartnerCalls() async throws {
        // 1. CRM_AGENT (`canManageCrm: false`) -> STRICTLY 1 TAB: `MY_ASSIGNED` -> "Hội thoại của tôi" + 0 forbidden strings
        let agentTabs = CrmInboxContract.getInboxTabsForRole(canManageCrm: false)
        XCTAssertEqual(agentTabs.count, 1)
        XCTAssertEqual(agentTabs.first?.bucket, .myAssigned)
        XCTAssertEqual(agentTabs.first?.labelVi, "Hội thoại của tôi")

        let counts = CrmInboxBucketCounts(
            all: 40,
            needsAssignment: 5,
            botActive: 7,
            humanActive: 11,
            capturedOrConverted: 14,
            myAssigned: 3,
            claimableQueue: 9
        )
        XCTAssertEqual(agentTabs.first?.count(from: counts), 3)

        let forbiddenGlobalInboxSubstrings = [
            "CLAIMABLE_QUEUE",
            "Kho chờ",
            "Kho chờ tự nhận",
            "Nhận hội thoại tiếp theo",
            "Tự nhận việc",
            "Nhận chăm sóc",
            "Kho Lead chung",
            "Convert"
        ]
        for label in agentTabs.map(\.labelVi) + CrmInboxLabels.allUserFacingLabels {
            for forbidden in forbiddenGlobalInboxSubstrings {
                XCTAssertFalse(
                    label.localizedCaseInsensitiveContains(forbidden),
                    "Inbox label '\(label)' MUST NOT contain forbidden string '\(forbidden)'"
                )
            }
        }

        // 2. CRM_MANAGER (`canManageCrm: true`) -> STRICTLY 4 TABS with exact Vietnamese labels (HUMAN_ACTIVE MUST be "Đang tư vấn", NEVER "Đang phụ trách")
        let managerTabs = CrmInboxContract.getInboxTabsForRole(canManageCrm: true)
        for tabLabel in (agentTabs + managerTabs).map(\.labelVi) {
            XCTAssertFalse(
                tabLabel.localizedCaseInsensitiveContains("Đang phụ trách"),
                "Inbox bucket tab '\(tabLabel)' MUST NEVER use 'Đang phụ trách'"
            )
        }
        XCTAssertEqual(managerTabs.map(\.bucket), [.needsAssignment, .botActive, .humanActive, .capturedOrConverted])
        XCTAssertEqual(
            managerTabs.map(\.labelVi),
            [
                "Chưa gán / Cần hỗ trợ",
                "Bot đang trả lời",
                "Đang tư vấn",
                "Đã có SĐT / Chốt việc"
            ]
        )
        XCTAssertEqual(managerTabs.map { $0.count(from: counts) }, [5, 7, 11, 14])

        // 3. Query builder enforces strict RBAC, allowed keys ONLY, no duplicate keys, control-char stripping & <= 120 search length
        let staffUuid = "11111111-2222-4333-8444-555555555511"
        let longSearchWithCtrl = "Nguyễn\nVăn\tA\u{0007} " + String(repeating: "x", count: 140)
        let rawQuery = CrmInboxConversationsQuery(
            bucket: .needsAssignment,
            channelKind: .zaloOa,
            assignedAppUserId: staffUuid,
            onlySlaBreached: true,
            search: longSearchWithCtrl,
            page: 2,
            pageSize: 20
        )

        let agentQueryItems = CrmInboxContract.buildConversationsQueryItems(rawQuery, canManageCrm: false)
        let agentKeys = agentQueryItems.map(\.name)
        XCTAssertEqual(agentKeys.count, Set(agentKeys).count, "No duplicate query keys allowed")
        XCTAssertEqual(agentQueryItems.first(where: { $0.name == "bucket" })?.value, "MY_ASSIGNED")
        XCTAssertNil(agentQueryItems.first(where: { $0.name == "assigned_app_user_id" }), "Agent query MUST omit assigned_app_user_id")
        let cleanSearch = try XCTUnwrap(agentQueryItems.first(where: { $0.name == "search" })?.value)
        XCTAssertLessThanOrEqual(cleanSearch.count, 120)
        XCTAssertFalse(cleanSearch.contains("\n"))
        XCTAssertFalse(cleanSearch.contains("\t"))
        XCTAssertFalse(cleanSearch.contains("\u{0007}"))

        let allowedInboxKeys: Set<String> = [
            "bucket", "channel_kind", "assigned_app_user_id", "only_sla_breached", "search", "page", "page_size"
        ]
        let managerQueryItems = CrmInboxContract.buildConversationsQueryItems(rawQuery, canManageCrm: true)
        XCTAssertTrue(Set(managerQueryItems.map(\.name)).isSubset(of: allowedInboxKeys))
        XCTAssertEqual(managerQueryItems.first(where: { $0.name == "bucket" })?.value, "NEEDS_ASSIGNMENT")
        XCTAssertEqual(managerQueryItems.first(where: { $0.name == "assigned_app_user_id" })?.value, staffUuid)
        XCTAssertEqual(managerQueryItems.first(where: { $0.name == "channel_kind" })?.value, "ZALO_OA")
        XCTAssertEqual(managerQueryItems.first(where: { $0.name == "only_sla_breached" })?.value, "true")

        // 4. CRM_BOD_VIEWER & Partner/CTV accounts fire ZERO requests to `/api/crm/inbox/**`
        let baseUrl = "https://inbox-rbac-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let bodCtx = makeIsolatedAppContext(scopePrefix: "inbox.bod", baseUrl: baseUrl)
        defer { bodCtx.cleanup() }
        let bodVm = bodCtx.viewModel
        bodVm.currentUser = MiniBiUser(id: "bod-1", username: "bod.viewer", fullName: "Ban Giám Đốc")
        bodVm.isAuthenticated = true
        bodVm.crmAccessLoaded = true
        bodVm.crmAccess = CrmAccessContext(
            canAccess: true,
            roles: [.crmBodViewer],
            canOperateLeads: false,
            canManageCrm: false,
            canResolveDisputes: false,
            canAdminCrm: false,
            canViewBodAnalytics: true
        )
        XCTAssertTrue(bodVm.crmAccess.isPureBodViewer)
        XCTAssertFalse(bodVm.canOperateCrmInbox)

        let convUuid = "22222222-3333-4444-8555-666666666622"
        let cycleUuid = "33333333-4444-4555-8666-777777777733"
        let contactUuid = "44444444-5555-4666-8777-888888888844"

        await bodVm.loadCrmInboxConversations(reset: true)
        await bodVm.loadCrmInboxThread(conversationId: convUuid)
        await bodVm.loadCrmLeadEmbeddedThread(careCycleId: cycleUuid)
        await bodVm.loadCrmInboxQuickRepliesIfNeeded(force: true)
        _ = await bodVm.sendCrmInboxMessage(conversationId: convUuid, bodyText: "Xin chào")
        _ = await bodVm.assignCrmInboxConversation(conversationId: convUuid, action: .claim)
        _ = await bodVm.claimNextCrmInboxConversation()
        _ = await bodVm.attachPhoneToCrmInboxConversation(conversationId: convUuid, phone: "0912345678")
        _ = await bodVm.sendCrmInboxZnsInvite(careCycleId: cycleUuid, contactId: contactUuid, channelAccountId: nil, phone: "0912345678")
        bodVm.startCrmInboxListPolling(isSceneActive: true)
        XCTAssertFalse(bodVm.isCrmInboxListPollingActive)

        let bodInboxRequests = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/crm/inbox") }
        XCTAssertTrue(bodInboxRequests.isEmpty, "CRM_BOD_VIEWER MUST make 0 requests to /api/crm/inbox/**; got \(bodInboxRequests)")

        // Partner fail-closed guard (`0` calls to `/api/crm/**`)
        let partnerCtx = makeIsolatedAppContext(scopePrefix: "inbox.partner", baseUrl: baseUrl)
        defer { partnerCtx.cleanup() }
        let partnerVm = partnerCtx.viewModel
        var partnerUser = MiniBiUser(id: "pt-1", username: "vendor.01", fullName: "Vendor")
        partnerUser.partnerAccount = PartnerAccount(
            partnerKind: "VENDOR",
            partnerCode: "VD01",
            accountState: "ACTIVE",
            mustChangePassword: false
        )
        partnerVm.currentUser = partnerUser
        partnerVm.isAuthenticated = true
        partnerVm.crmAccessLoaded = true
        partnerVm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmManager], canOperateLeads: true, canManageCrm: true)

        MockURLProtocol.resetRecordedUrls()
        await partnerVm.loadCrmInboxConversations(reset: true)
        _ = await partnerVm.sendCrmInboxMessage(conversationId: convUuid, bodyText: "Test")
        partnerVm.openNativeCrmInbox(conversationId: convUuid)
        let partnerCrmRequests = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/crm") }
        XCTAssertTrue(partnerCrmRequests.isEmpty, "isPartner account MUST make 0 requests to /api/crm/**; got \(partnerCrmRequests)")
    }

    @MainActor
    func testCrmInbox_Sec03ManagerUnassignedGuardAndOneTapClaimUnlocksComposer() async throws {
        let baseUrl = "https://inbox-sec03-\(UUID().uuidString.prefix(8).lowercased()).test"
        let convId = "11111111-2222-4333-8444-5555555555aa"
        let cycleId = "22222222-3333-4444-8555-6666666666bb"
        let contactId = "33333333-4444-4555-8666-7777777777cc"
        var isClaimedOnServer = false

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"

            if path == "/api/crm/inbox/conversations/\(convId)" && method == "GET" {
                let queueState = isClaimedOnServer ? "ASSIGNED" : "QUEUED"
                let phoneMasked = isClaimedOnServer ? "false" : "true"
                let phoneVal = isClaimedOnServer ? "0987654321" : "09****4321"
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "conversation": {
                          "conversation_id": "\(convId)",
                          "channel_account_id": "44444444-5555-4666-8777-8888888888dd",
                          "channel_kind": "ZALO_OA",
                          "external_display_name": "Nguyễn Thị Lan",
                          "has_phone": true,
                          "primary_phone": "\(phoneVal)",
                          "phone_masked": \(phoneMasked),
                          "free_window_open": true,
                          "window_free_until": "2099-12-31T10:00:00Z"
                        },
                        "contact": {
                          "contact_id": "\(contactId)",
                          "full_name": "Nguyễn Thị Lan",
                          "primary_phone": "\(phoneVal)",
                          "do_not_contact": false
                        },
                        "cycle": {
                          "care_cycle_id": "\(cycleId)",
                          "queue_state": "\(queueState)",
                          "stage": "NEW",
                          "version": 1
                        },
                        "messages": [],
                        "free_window_open": true,
                        "window_free_until": "2099-12-31T10:00:00Z",
                        "api_window_open": true,
                        "human_active": false,
                        "sla_breached": true,
                        "phone_masked": \(phoneMasked)
                      }
                    }
                    """
                )
            }

            if path == "/api/crm/inbox/conversations/\(convId)/assign" && method == "POST" {
                isClaimedOnServer = true
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversation_id":"\#(convId)","care_cycle_id":"\#(cycleId)","queue_state":"ASSIGNED","claimed":true}}"#
                )
            }

            if path == "/api/crm/inbox/conversations/\(convId)/messages" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: #"{"ok":true,"data":{"message_id":"msg-1","conversation_id":"\#(convId)","sender_kind":"OUTBOUND_AGENT","content_type":"TEXT","delivery_status":"SENT","created_at":"2026-12-14T10:00:00Z"}}"#
                )
            }

            if path == "/api/crm/inbox/conversations" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"items":[],"pagination":{"page":1,"page_size":20,"total_count":0,"total_pages":0},"bucket_counts":{"needs_assignment":0}}}"#
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "inbox.sec03", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "mgr-1", username: "crm.manager", fullName: "Quản Lý CRM")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(
            canAccess: true,
            roles: [.crmManager],
            canOperateLeads: true,
            canManageCrm: true
        )

        // Step 1: Manager opens unassigned + masked thread
        await vm.selectCrmInboxConversation(convId)
        let unassignedThread = try XCTUnwrap(vm.crmInboxActiveThread)
        XCTAssertFalse(unassignedThread.isSec03Satisfied)
        XCTAssertTrue(unassignedThread.requiresManagerClaimOrAssign(canManageCrm: true))
        XCTAssertFalse(unassignedThread.canSendComposerMessage())
        XCTAssertFalse(unassignedThread.canSendZnsInvite)

        // Attempting send before CLAIM is blocked client-side (0 POST /messages -> prevents raw 403!)
        MockURLProtocol.resetRecordedUrls()
        let blockedSend = await vm.sendCrmInboxMessage(conversationId: convId, bodyText: "Chào chị Lan")
        XCTAssertFalse(blockedSend)
        XCTAssertEqual(vm.crmInboxThreadMutationError, CrmInboxLabels.sec03HelperText)
        XCTAssertFalse(
            Self.recordedUrls(forBaseUrl: baseUrl).contains(where: { $0.hasSuffix("/messages") }),
            "SEC-03 guard MUST block POST .../messages on unassigned conversation"
        )

        // Step 2: Manager taps "Nhận tư vấn ngay" (`CLAIM`) -> unlocks composer immediately
        MockURLProtocol.resetRecordedUrls()
        let claimOk = await vm.assignCrmInboxConversation(conversationId: convId, action: .claim)
        XCTAssertTrue(claimOk)

        let claimReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.url.hasSuffix("/assign") }))
        XCTAssertEqual(claimReq.method, "POST")
        let claimIdem = try XCTUnwrap(Self.headerValue(claimReq.headers, name: "Idempotency-Key"))
        XCTAssertTrue(claimIdem.hasPrefix("crm_"))
        XCTAssertNotNil(Self.headerValue(claimReq.headers, name: "Origin"))
        let claimBody = try XCTUnwrap(Self.parseJsonDictionary(claimReq.bodyString))
        XCTAssertEqual(claimBody["action"] as? String, "CLAIM")
        XCTAssertNil(claimBody["idempotency_key"])

        let claimedThread = try XCTUnwrap(vm.crmInboxActiveThread)
        XCTAssertTrue(claimedThread.isSec03Satisfied)
        XCTAssertFalse(claimedThread.requiresManagerClaimOrAssign(canManageCrm: true))
        XCTAssertTrue(claimedThread.canSendComposerMessage())
        XCTAssertTrue(claimedThread.canSendZnsInvite)

        let sendOk = await vm.sendCrmInboxMessage(conversationId: convId, bodyText: "Chào chị Lan")
        XCTAssertTrue(sendOk)
    }

    func testCrmInbox_FiveWindowStatusBannersAndSlashQuickReplyReplacement() throws {
        let now = try XCTUnwrap(CrmInboxContract.parseIsoDate("2026-12-14T10:00:00Z"))
        let baseConv = CrmInboxConversationSummary(
            conversationId: "11111111-2222-4333-8444-555555555501",
            channelKind: .zaloOa
        )

        // 1. conversation == nil
        let s1 = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(conversation: nil),
            now: now
        )
        XCTAssertEqual(s1.kind, .noConversation)
        XCTAssertEqual(s1.title, "Chưa có hội thoại Zalo OA / Facebook")
        XCTAssertFalse(s1.canSendMessage)
        XCTAssertTrue(s1.recommendZnsInvite)

        // 2. !free_window_open && !api_window_open
        let s2 = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: false,
                apiWindowOpen: false
            ),
            now: now
        )
        XCTAssertEqual(s2.kind, .windowExpired)
        XCTAssertEqual(s2.title, "Đã hết cửa sổ chat tự do — Gửi lời mời ZNS để mở lại")
        XCTAssertFalse(s2.canSendMessage)
        XCTAssertTrue(s2.recommendZnsInvite)

        // 3a. human_active with active countdown (+25 minutes)
        let s3Countdown = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: true,
                freeWindowExpiresAt: "2026-12-14T18:30:00Z",
                apiWindowOpen: true,
                humanActive: true,
                humanActiveUntil: "2026-12-14T10:25:00Z"
            ),
            now: now
        )
        XCTAssertEqual(s3Countdown.kind, .humanActive)
        XCTAssertEqual(s3Countdown.title, "Đang nhường nhân viên tư vấn (Bot tạm dừng · còn 25p)")
        XCTAssertEqual(s3Countdown.secondaryText, "Phiên chat miễn phí · còn 8 giờ")
        XCTAssertTrue(s3Countdown.canSendMessage)

        // 3b. human_active without countdown (nil / expired)
        let s3NoCountdown = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: false,
                apiWindowOpen: true,
                apiWindowExpiresAt: "2026-12-18T10:00:00Z",
                humanActive: true,
                humanActiveUntil: nil
            ),
            now: now
        )
        XCTAssertEqual(s3NoCountdown.title, "Đang nhường nhân viên tư vấn (Bot tạm dừng)")
        XCTAssertEqual(s3NoCountdown.secondaryText, "Cửa sổ CSKH 7 ngày · còn 4 ngày")
        XCTAssertTrue(s3NoCountdown.canSendMessage)

        // 4a. free_window_open (hours)
        let s4Hours = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: true,
                freeWindowExpiresAt: "2026-12-14T16:15:00Z",
                apiWindowOpen: true
            ),
            now: now
        )
        XCTAssertEqual(s4Hours.kind, .freeWindowOpen)
        XCTAssertEqual(s4Hours.title, "Phiên chat miễn phí · còn 6 giờ")
        XCTAssertTrue(s4Hours.canSendMessage)

        // 4b. free_window_open (minutes)
        let s4Minutes = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: true,
                freeWindowExpiresAt: "2026-12-14T10:35:00Z",
                apiWindowOpen: true
            ),
            now: now
        )
        XCTAssertEqual(s4Minutes.title, "Phiên chat miễn phí · còn 35 phút")
        XCTAssertTrue(s4Minutes.canSendMessage)

        // 5. api_window_open (free window closed)
        let s5 = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: false,
                apiWindowOpen: true,
                apiWindowExpiresAt: "2026-12-19T10:00:00Z"
            ),
            now: now
        )
        XCTAssertEqual(s5.kind, .apiWindowOpen)
        XCTAssertEqual(s5.title, "Cửa sổ CSKH 7 ngày · còn 5 ngày")
        XCTAssertEqual(s5.secondaryText, "Phiên chat miễn phí 24h/48h đã hết · gửi theo chế độ CSKH")
        XCTAssertTrue(s5.canSendMessage)

        // 6. `/` Quick-Reply detection, project prioritization & trailing `/command` replacement
        XCTAssertEqual(CrmInboxContract.extractTrailingSlashQuery(from: "/"), "")
        XCTAssertEqual(CrmInboxContract.extractTrailingSlashQuery(from: "/luong"), "luong")
        XCTAssertEqual(CrmInboxContract.extractTrailingSlashQuery(from: "Chào bạn /cong"), "cong")
        XCTAssertNil(CrmInboxContract.extractTrailingSlashQuery(from: "https://hrpartner.vn/jobs"))
        XCTAssertNil(CrmInboxContract.extractTrailingSlashQuery(from: "Ngày 14/12 đi làm"))

        let snippets: [CrmInboxQuickReply] = [
            CrmInboxQuickReply(snippetId: "g1", shortcut: "luong", title: "Lương chung", body: "Thu nhập từ 8-12 triệu/tháng.", projectId: nil, sortOrder: 10),
            CrmInboxQuickReply(snippetId: "p1", shortcut: "luong", title: "Lương Luxshare", body: "Luxshare thu nhập 10-14 triệu/tháng + bao ăn ở.", projectId: "PRJ_LUXSHARE", sortOrder: 20),
            CrmInboxQuickReply(snippetId: "p2", shortcut: "luong", title: "Lương Dự Án Khác", body: "Dự án khác 9 triệu.", projectId: "PRJ_OTHER", sortOrder: 1)
        ]
        let prioritized = CrmInboxContract.filterAndPrioritizeQuickReplies(
            snippets: snippets,
            preferredProjectId: "PRJ_LUXSHARE",
            slashQuery: "luo"
        )
        XCTAssertEqual(
            prioritized.map(\.snippetId),
            ["p1", "g1", "p2"],
            "Target project quick replies MUST sort first WITHOUT dropping other projects' snippets"
        )

        XCTAssertEqual(
            CrmInboxContract.applyQuickReply(to: "Dạ chào anh, /luo", snippetBody: prioritized[0].body),
            "Dạ chào anh, Luxshare thu nhập 10-14 triệu/tháng + bao ăn ở."
        )
        XCTAssertEqual(
            CrmInboxContract.applyQuickReply(to: "/luong", snippetBody: prioritized[0].body),
            "Luxshare thu nhập 10-14 triệu/tháng + bao ăn ở."
        )
    }

    @MainActor
    func testCrmInbox_SendMessage201And200StickyIdempotencyAttachPhoneAndErrorCodes() async throws {
        // 1. Verify all 19 Inbox Vietnamese error codes & MAINTENANCE_MODE exclusion & domain 404 isNotFoundEndpoint == false
        let requiredInboxErrorCodes = [
            "CRM_WINDOW_EXPIRED",
            "ZNS_TEMPLATE_NOT_CONFIGURED",
            "ZNS_PHONE_NOT_AVAILABLE",
            "CRM_CONVERSATION_MESSAGE_IMMUTABLE",
            "CHANNEL_ACCOUNT_NOT_FOUND",
            "CONVERSATION_NOT_FOUND",
            "CONTACT_NOT_FOUND",
            "CHANNEL_ACCOUNT_CONFLICT",
            "CONVERSATION_ALREADY_CLAIMED",
            "CONVERSATION_ALREADY_ASSIGNED",
            "CHANNEL_INACTIVE",
            "ZALO_CS_SEND_FAILED",
            "ZALO_ZNS_SEND_FAILED",
            "FACEBOOK_SEND_FAILED",
            "CHANNEL_TRANSPORT_ERROR",
            "CHANNEL_SEND_FAILED",
            "CHANNEL_TOKEN_MISSING",
            "CRM_TOKEN_CRYPTO_NOT_CONFIGURED",
            "CRM_TOKEN_DECRYPT_FAILED"
        ]
        for code in requiredInboxErrorCodes {
            XCTAssertNotNil(BackendHttpClient.codeMessagesVi[code], "Missing Vietnamese error mapping for \(code)")
        }
        XCTAssertNil(
            BackendHttpClient.codeMessagesVi["MAINTENANCE_MODE"],
            "MAINTENANCE_MODE MUST stay OUT of codeMessagesVi so dynamic 503 server messages pass through verbatim"
        )

        for domain404Code in ["CONVERSATION_NOT_FOUND", "CHANNEL_ACCOUNT_NOT_FOUND", "CONTACT_NOT_FOUND"] {
            let resp = BackendHttpResponse(statusCode: 404, errorCode: domain404Code, errorMessage: "Not found")
            XCTAssertFalse(resp.isNotFoundEndpoint, "\(domain404Code) MUST NOT trip isNotFoundEndpoint")
        }

        // 2. Live mock server testing POST .../messages (timeout -> sticky retry 200 -> input change rotation -> 201), attach-phone reassigned_to_protected_owner, and zns-invite
        let baseUrl = "https://inbox-proto-\(UUID().uuidString.prefix(8).lowercased()).test"
        let convId = "55555555-6666-4777-8888-999999999911"
        let cycleId = "66666666-7777-4888-8999-aaaaaaaaaa22"
        let contactId = "77777777-8888-4999-8aaa-bbbbbbbbbb33"
        let channelAccountId = "88888888-9999-4aaa-8bbb-cccccccccc44"

        var sendBehavior = "timeout_once"
        var didTimeoutOnce = false
        var failNextSilentThreadGet = false

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"

            if path == "/api/crm/inbox/conversations/\(convId)/messages" && method == "POST" {
                if sendBehavior == "timeout_once" && !didTimeoutOnce {
                    didTimeoutOnce = true
                    throw URLError(.timedOut)
                }
                if sendBehavior == "replay_200" {
                    failNextSilentThreadGet = true
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"replayed":true,"message_id":"m-200","conversation_id":"\#(convId)","sender_kind":"OUTBOUND_AGENT","content_type":"TEXT","delivery_status":"DELIVERED","created_at":"2026-12-14T10:01:00Z"}}"#
                    )
                }
                if sendBehavior == "window_expired_400" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 400,
                        json: #"{"ok":false,"error":{"code":"CRM_WINDOW_EXPIRED","message":"Window expired"}}"#
                    )
                }
                failNextSilentThreadGet = true
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: #"{"ok":true,"data":{"message_id":"m-201","conversation_id":"\#(convId)","sender_kind":"OUTBOUND_AGENT","content_type":"TEXT","delivery_status":"SENT","created_at":"2026-12-14T10:02:00Z"}}"#
                )
            }

            if path == "/api/crm/inbox/conversations/\(convId)/attach-phone" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "conversation_id": "\(convId)",
                        "contact_id": "\(contactId)",
                        "care_cycle_id": "\(cycleId)",
                        "phone": "0912345678",
                        "reassigned_to_protected_owner": true,
                        "protected_owner_display_name": "Trần Văn Bảo Hộ"
                      }
                    }
                    """
                )
            }

            if path == "/api/crm/inbox/zns-invite" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: #"{"ok":true,"data":{"message_id":"zns-1","conversation_id":"\#(convId)","care_cycle_id":"\#(cycleId)","delivery_status":"SENT"}}"#
                )
            }

            if path == "/api/crm/inbox/conversations/\(convId)" && method == "GET" {
                if failNextSilentThreadGet {
                    failNextSilentThreadGet = false
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 503,
                        json: #"{"ok":false,"error":{"code":"INTERNAL_ERROR","message":"Transient reload delay"}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "conversation": {
                          "conversation_id": "\(convId)",
                          "channel_account_id": "\(channelAccountId)",
                          "channel_kind": "ZALO_OA",
                          "has_phone": false,
                          "free_window_open": true,
                          "window_free_until": "2099-12-31T10:00:00Z"
                        },
                        "contact": {
                          "contact_id": "\(contactId)",
                          "full_name": "Lê Văn Ứng Viên",
                          "primary_phone": "0912345678",
                          "do_not_contact": false
                        },
                        "cycle": {
                          "care_cycle_id": "\(cycleId)",
                          "queue_state": "ASSIGNED",
                          "stage": "CONTACTING",
                          "version": 1
                        },
                        "messages": [
                          {
                            "message_id": "m-in-1",
                            "conversation_id": "\(convId)",
                            "sender_kind": "INBOUND_CUSTOMER",
                            "content_type": "TEXT",
                            "body_text": "SĐT của em là 0912345678 ạ",
                            "extracted_phone_normalized": "0912345678",
                            "created_at": "2026-12-14T10:00:00Z"
                          }
                        ],
                        "free_window_open": true,
                        "api_window_open": true,
                        "human_active": true,
                        "phone_masked": false
                      }
                    }
                    """
                )
            }

            if path == "/api/crm/inbox/conversations" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"items":[],"pagination":{"page":1,"page_size":20,"total_count":0,"total_pages":0},"bucket_counts":{"my_assigned":1}}}"#
                )
            }

            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "inbox.proto", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "ag-1", username: "crm.agent1", fullName: "TVV 1")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmAgent], canOperateLeads: true, canManageCrm: false)

        await vm.selectCrmInboxConversation(convId)
        let activeThread = try XCTUnwrap(vm.crmInboxActiveThread)
        XCTAssertTrue(activeThread.canAttachPhone(canManageCrm: false))
        XCTAssertEqual(activeThread.messages.first?.extractedPhoneNormalized, "0912345678")

        // Attempt 1: timeout on "Xin chào ứng viên\u{0007}" (control char stripped)
        MockURLProtocol.resetRecordedUrls()
        sendBehavior = "timeout_once"
        let ok1 = await vm.sendCrmInboxMessage(conversationId: convId, bodyText: "  Xin chào ứng viên\u{0007}  ")
        XCTAssertFalse(ok1)
        let req1 = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "POST" }))
        let idem1 = try XCTUnwrap(Self.headerValue(req1.headers, name: "Idempotency-Key"))
        XCTAssertTrue(idem1.hasPrefix("crm_"))
        XCTAssertEqual(Self.headerValue(req1.headers, name: "Origin"), baseUrl)
        for forbiddenHeader in BackendHttpClient.forbiddenAuthorityHeaders {
            XCTAssertNil(Self.headerValue(req1.headers, name: forbiddenHeader), "Forbidden header \(forbiddenHeader) must never be sent")
        }
        let body1 = try XCTUnwrap(Self.parseJsonDictionary(req1.bodyString))
        XCTAssertEqual(Set(body1.keys), ["body_text", "content_type"])
        XCTAssertEqual(body1["body_text"] as? String, "Xin chào ứng viên")
        XCTAssertEqual(body1["content_type"] as? String, "TEXT")
        XCTAssertNil(body1["idempotency_key"])

        // Attempt 2: same-payload retry -> preserves exact Idempotency-Key and accepts HTTP 200 replay
        MockURLProtocol.resetRecordedUrls()
        sendBehavior = "replay_200"
        let ok2 = await vm.sendCrmInboxMessage(conversationId: convId, bodyText: "Xin chào ứng viên")
        XCTAssertTrue(ok2)
        let req2 = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "POST" }))
        XCTAssertEqual(Self.headerValue(req2.headers, name: "Idempotency-Key"), idem1, "Same-payload retry MUST preserve Idempotency-Key")
        let appendedReplayMsg = try XCTUnwrap(vm.crmInboxActiveThread?.messages.first(where: { $0.messageId == "m-200" }))
        XCTAssertEqual(appendedReplayMsg.bodyText, "Xin chào ứng viên", "POST .../messages omits body_text in response; fallbackBodyText MUST populate sent bubble text immediately")

        // Attempt 3: failed 400 CRM_WINDOW_EXPIRED on draft A -> edit input to draft B -> MUST rotate Idempotency-Key & succeed with 201
        MockURLProtocol.resetRecordedUrls()
        sendBehavior = "window_expired_400"
        let okExpired = await vm.sendCrmInboxMessage(conversationId: convId, bodyText: "Bản nháp A")
        XCTAssertFalse(okExpired)
        XCTAssertEqual(vm.crmInboxLastSendErrorCode, "CRM_WINDOW_EXPIRED")
        XCTAssertEqual(vm.crmInboxThreadMutationError, BackendHttpClient.codeMessagesVi["CRM_WINDOW_EXPIRED"])
        let reqExpired = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "POST" }))
        let idemDraftA = try XCTUnwrap(Self.headerValue(reqExpired.headers, name: "Idempotency-Key"))
        XCTAssertNotEqual(idemDraftA, idem1)

        MockURLProtocol.resetRecordedUrls()
        sendBehavior = "created_201"
        let okEdited = await vm.sendCrmInboxMessage(conversationId: convId, bodyText: "Tin nhắn thứ hai")
        XCTAssertTrue(okEdited)
        let reqEdited = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "POST" }))
        let idemDraftB = try XCTUnwrap(Self.headerValue(reqEdited.headers, name: "Idempotency-Key"))
        XCTAssertNotEqual(idemDraftB, idemDraftA, "Changing input text MUST rotate Idempotency-Key")
        let appendedCreatedMsg = try XCTUnwrap(vm.crmInboxActiveThread?.messages.first(where: { $0.messageId == "m-201" }))
        XCTAssertEqual(appendedCreatedMsg.bodyText, "Tin nhắn thứ hai", "Sent bubble MUST display sanitizedBody immediately even when CrmRecordOutboundMessageResult omits body_text")

        // Over-4000-char message rejected client-side with 0 HTTP calls
        MockURLProtocol.resetRecordedUrls()
        let overLimitRes = await vm.crmInboxService.sendMessage(
            conversationId: convId,
            bodyText: String(repeating: "a", count: 4001)
        )
        if case .success = overLimitRes { XCTFail("Expected >4000 char message to fail validation") }
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty)

        // 3. 1-tap `attach-phone` + `reassigned_to_protected_owner == true` banner & conversation list refresh
        MockURLProtocol.resetRecordedUrls()
        let attachRes = await vm.attachPhoneToCrmInboxConversation(
            conversationId: convId,
            phone: "0912345678",
            isSharedPhone: false
        )
        let unwrappedAttach = try XCTUnwrap(attachRes)
        XCTAssertTrue(unwrappedAttach.reassignedToProtectedOwner)
        XCTAssertEqual(vm.crmInboxProtectedOwnerBanner, CrmInboxLabels.protectedOwnerReassignedBanner)
        let attachReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.url.hasSuffix("/attach-phone") }))
        XCTAssertNotNil(Self.headerValue(attachReq.headers, name: "Idempotency-Key"))
        let attachBody = try XCTUnwrap(Self.parseJsonDictionary(attachReq.bodyString))
        XCTAssertEqual(attachBody["phone"] as? String, "0912345678")
        XCTAssertEqual(attachBody["is_shared_phone"] as? Bool, false)
        XCTAssertNil(attachBody["idempotency_key"])
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).contains(where: { $0.contains("/api/crm/inbox/conversations?") }),
            "attach-phone MUST refresh conversations list"
        )

        // 4. ZNS Invite POST contract
        MockURLProtocol.resetRecordedUrls()
        let znsOk = await vm.sendCrmInboxZnsInvite(
            careCycleId: cycleId,
            contactId: contactId,
            channelAccountId: channelAccountId,
            phone: "0912345678"
        )
        XCTAssertTrue(znsOk)
        let znsReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.url.hasSuffix("/api/crm/inbox/zns-invite") }))
        XCTAssertEqual(znsReq.method, "POST")
        XCTAssertNotNil(Self.headerValue(znsReq.headers, name: "Idempotency-Key"))
        let znsBody = try XCTUnwrap(Self.parseJsonDictionary(znsReq.bodyString))
        XCTAssertEqual(znsBody["care_cycle_id"] as? String, cycleId)
        XCTAssertEqual(znsBody["contact_id"] as? String, contactId)
        XCTAssertEqual(znsBody["channel_account_id"] as? String, channelAccountId)
        XCTAssertEqual(znsBody["phone"] as? String, "0912345678")
        XCTAssertNil(znsBody["idempotency_key"])
    }

    @MainActor
    func testCrmInbox_MaskedPhoneGuardDeepLinksManagementBridgeAndPollingCancellation() async throws {
        let baseUrl = "https://inbox-poll-\(UUID().uuidString.prefix(8).lowercased()).test"
        let convA = "aaaaaaaa-1111-4111-8111-111111111111"
        let convB = "bbbbbbbb-2222-4222-8222-222222222222"
        let cycleId = "cccccccc-3333-4333-8333-333333333333"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/crm/inbox/conversations/\(convA)" {
                // Simulate slower response for convA to test stale-response rejection
                Thread.sleep(forTimeInterval: 0.08)
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversation":{"conversation_id":"\#(convA)","channel_kind":"ZALO_OA","contact_full_name":"Khách A"},"messages":[]}}"#
                )
            }
            if path == "/api/crm/inbox/conversations/\(convB)" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversation":{"conversation_id":"\#(convB)","channel_kind":"FACEBOOK_PAGE","contact_full_name":"Khách B"},"messages":[]}}"#
                )
            }
            if path == "/api/crm/inbox/thread" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversation":null,"messages":[],"free_window_open":false,"api_window_open":false,"phone_masked":false}}"#
                )
            }
            return Self.makeJsonResponse(
                req,
                statusCode: 200,
                json: #"{"ok":true,"data":{"items":[],"pagination":{"page":1,"page_size":20,"total_count":0,"total_pages":0},"bucket_counts":{"my_assigned":0}}}"#
            )
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "inbox.poll", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-inbox-1",
            username: "crm.staff",
            fullName: "Nhân sự CRM",
            permissions: ["entry_read"],
            allowedWorkerTabs: ["recruited"]
        )
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmManager], canOperateLeads: true, canManageCrm: true)

        // 1. Masked phone dial block (`phoneMasked == true` OR `*` in phone) vs unmasked PendingCrmDialSession
        let maskedFlagThread = CrmInboxThreadDetail(
            contact: CrmInboxThreadContact(contactId: "c1", fullName: "Ứng viên 1", primaryPhone: "0987654321"),
            cycle: CrmInboxThreadCycle(careCycleId: cycleId, queueState: .assigned),
            phoneMasked: true
        )
        XCTAssertNil(maskedFlagThread.dialableUnmaskedPrimaryPhone)
        vm.startCrmInboxPhoneCall(thread: maskedFlagThread)
        XCTAssertNil(vm.crmPendingDialSession)

        let starredPhoneThread = CrmInboxThreadDetail(
            contact: CrmInboxThreadContact(contactId: "c2", fullName: "Ứng viên 2", primaryPhone: "09****4321"),
            cycle: CrmInboxThreadCycle(careCycleId: cycleId, queueState: .assigned),
            phoneMasked: false
        )
        XCTAssertNil(starredPhoneThread.dialableUnmaskedPrimaryPhone)
        vm.startCrmInboxPhoneCall(thread: starredPhoneThread)
        XCTAssertNil(vm.crmPendingDialSession)

        let unmaskedThread = CrmInboxThreadDetail(
            contact: CrmInboxThreadContact(contactId: "c3", fullName: "Ứng viên Rõ Số", primaryPhone: "0987654321"),
            cycle: CrmInboxThreadCycle(careCycleId: cycleId, queueState: .assigned),
            phoneMasked: false
        )
        XCTAssertEqual(unmaskedThread.dialableUnmaskedPrimaryPhone, "0987654321")
        vm.startCrmInboxPhoneCall(thread: unmaskedThread)
        XCTAssertEqual(vm.crmPendingDialSession?.careCycleId, cycleId)
        XCTAssertEqual(vm.crmPendingDialSession?.phoneNumber, "0987654321")
        vm.crmPendingDialSession = nil

        // 2. `/crm/management` Web bridge fix & native `/crm/inbox` deep-link + Smart Quick-Launch `"crm-inbox"`
        XCTAssertEqual(CrmContract.managementWebBridgePath, "/crm/management")
        vm.openWebPath(CrmContract.managementWebBridgePath)
        XCTAssertEqual(vm.activeSafariWebUrl?.path, "/crm/management")

        let qlInboxItem = try XCTUnwrap(HomeQuickLaunchStore.catalogById["crm-inbox"])
        XCTAssertEqual(qlInboxItem.routeKind, .native(.crm, subTab: "inbox"))

        vm.openWebPath("/crm/inbox?conversation_id=\(convB)")
        XCTAssertNil(vm.activeSafariWebUrl, "/crm/inbox MUST route to Native CRM Tab Hộp thư instead of HrpSafariSheet")
        XCTAssertEqual(vm.currentDestination, .crm)
        XCTAssertEqual(vm.crmSelectedSubTab, .inbox)
        XCTAssertEqual(vm.crmInboxSelectedConversationId, convB)
        try await Task.sleep(nanoseconds: 35_000_000)

        // 3. 360° Lead embedded thread (`GET /api/crm/inbox/thread?care_cycle_id=...&limit=15`)
        MockURLProtocol.resetRecordedUrls()
        await vm.loadCrmLeadEmbeddedThread(careCycleId: cycleId, limit: 15)
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).contains(where: {
                $0.contains("/api/crm/inbox/thread?") && $0.contains("care_cycle_id=\(cycleId)") && $0.contains("limit=15")
            })
        )
        let embedded = try XCTUnwrap(vm.crmLeadEmbeddedThread)
        XCTAssertNil(embedded.conversation)
        XCTAssertEqual(CrmInboxContract.resolveInboxWindowStatus(thread: embedded).title, "Chưa có hội thoại Zalo OA / Facebook")

        // 4. Stale response rejection when `selectedConversationId` changes mid-flight
        let taskA = Task { await vm.selectCrmInboxConversation(convA) }
        try await Task.sleep(nanoseconds: 15_000_000)
        await vm.selectCrmInboxConversation(convB)
        await taskA.value
        XCTAssertEqual(vm.crmInboxSelectedConversationId, convB)
        XCTAssertEqual(vm.crmInboxActiveThread?.conversation?.conversationId, convB, "Stale convA response MUST be ignored after switching to convB")

        // 5. Lifecycle-safe foreground polling (`scenePhase != .active` paused, `.onDisappear` immediate cancellation)
        vm.startCrmInboxListPolling(isSceneActive: false)
        XCTAssertFalse(vm.isCrmInboxListPollingActive, "Polling MUST NOT start when scenePhase != .active")

        vm.crmInboxThreadPollIntervalNanoseconds = 50_000_000 // 50ms for fast deterministic verification
        MockURLProtocol.resetRecordedUrls()
        vm.startCrmInboxThreadPolling(conversationId: convB, isSceneActive: true)
        XCTAssertTrue(vm.isCrmInboxThreadPollingActive)
        try await Task.sleep(nanoseconds: 120_000_000)
        let activePollCount = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/crm/inbox/conversations/\(convB)") }.count
        XCTAssertGreaterThanOrEqual(activePollCount, 1)

        vm.stopCrmInboxThreadPolling()
        XCTAssertFalse(vm.isCrmInboxThreadPollingActive)
        let countAtStop = Self.recordedUrls(forBaseUrl: baseUrl).count
        try await Task.sleep(nanoseconds: 110_000_000)
        XCTAssertEqual(Self.recordedUrls(forBaseUrl: baseUrl).count, countAtStop, "Cancelled polling task MUST fire 0 requests after stop")
    }

    func testCrmInbox_QuickReplyProjectGroupsWindowWireFieldsAndZeroFabricatedCountdowns() throws {
        // 1. Real Backend `CrmQuickReplyProjectGroup[]` JSON flattening + cross-project sorting + `/` metadata search
        let quickReplyGroupsJson = """
        {
          "ok": true,
          "data": {
            "items": [
              {
                "project_id": "PRJ_GOERTEK",
                "project_name": "Goertek Quế Võ",
                "brief_id": "BR_GOERTEK_01",
                "customer_name": "Goertek Vina",
                "industrial_park_name": "KCN Quế Võ",
                "province_name": "Bắc Ninh",
                "snippets": [
                  {
                    "command": "luong",
                    "title": "Thu nhập Goertek",
                    "body": "Goertek Quế Võ thu nhập 9-13 triệu/tháng."
                  }
                ]
              },
              {
                "project_id": "PRJ_LUXSHARE",
                "project_name": "Luxshare Quang Châu",
                "brief_id": "BR_LUX_02",
                "customer_name": "Luxshare ICT",
                "industrial_park_name": "KCN Quang Châu",
                "province_name": "Bắc Giang",
                "snippets": [
                  {
                    "command": "luong",
                    "title": "Thu nhập Luxshare",
                    "body": "Luxshare Quang Châu thu nhập 10-14 triệu/tháng + KTX miễn phí."
                  },
                  {
                    "command": "ktx",
                    "title": "Ký túc xá Luxshare",
                    "body": "Có KTX điều hòa cách xưởng 500m."
                  }
                ]
              }
            ]
          }
        }
        """
        let rootObj = try XCTUnwrap(Self.parseJsonDictionary(quickReplyGroupsJson))
        let flattened = CrmInboxContract.parseQuickReplies(rootObj)
        XCTAssertEqual(flattened.count, 3)
        XCTAssertEqual(flattened[0].projectId, "PRJ_GOERTEK")
        XCTAssertEqual(flattened[0].customerName, "Goertek Vina")
        XCTAssertEqual(flattened[0].industrialParkName, "KCN Quế Võ")
        XCTAssertEqual(flattened[1].projectId, "PRJ_LUXSHARE")
        XCTAssertEqual(flattened[1].industrialParkName, "KCN Quang Châu")
        XCTAssertEqual(flattened[1].provinceName, "Bắc Giang")

        // Preferred project sorts to top while keeping other projects' snippets for cross-project consulting
        let sortedLuong = CrmInboxContract.filterAndPrioritizeQuickReplies(
            snippets: flattened,
            preferredProjectId: "PRJ_LUXSHARE",
            slashQuery: "luong"
        )
        XCTAssertEqual(sortedLuong.map(\.projectId), ["PRJ_LUXSHARE", "PRJ_GOERTEK"])

        // `/` search matches `industrial_park_name` and `customer_name` even when command differs
        let byPark = CrmInboxContract.filterAndPrioritizeQuickReplies(
            snippets: flattened,
            preferredProjectId: "PRJ_LUXSHARE",
            slashQuery: "que vo"
        )
        XCTAssertEqual(byPark.map(\.projectId), ["PRJ_GOERTEK"])

        let byCustomer = CrmInboxContract.filterAndPrioritizeQuickReplies(
            snippets: flattened,
            preferredProjectId: nil,
            slashQuery: "luxshare ict"
        )
        XCTAssertEqual(byCustomer.count, 2)

        // 2. Real Backend `window_free_until`, `window_api_until`, and `effective_handover_mode` parsing
        let humanSummaryDict = try XCTUnwrap(Self.parseJsonDictionary("""
        {
          "conversation_id": "11111111-2222-4333-8444-555555555501",
          "channel_kind": "ZALO_OA",
          "effective_handover_mode": "HUMAN_TALKING",
          "free_window_open": true,
          "window_free_until": "2026-12-14T15:00:00Z",
          "api_window_open": true,
          "window_api_until": "2026-12-20T10:00:00Z"
        }
        """))
        let humanSummary = try XCTUnwrap(CrmInboxContract.parseConversationSummary(humanSummaryDict))
        XCTAssertTrue(humanSummary.humanActive)
        XCTAssertFalse(humanSummary.botActive)
        XCTAssertEqual(humanSummary.freeWindowExpiresAt, "2026-12-14T15:00:00Z")
        XCTAssertEqual(humanSummary.apiWindowExpiresAt, "2026-12-20T10:00:00Z")

        let botSummaryDict = try XCTUnwrap(Self.parseJsonDictionary("""
        {
          "conversation_id": "11111111-2222-4333-8444-555555555502",
          "channel_kind": "FACEBOOK_PAGE",
          "effective_handover_mode": "BOT_ACTIVE",
          "free_window_open": true
        }
        """))
        let botSummary = try XCTUnwrap(CrmInboxContract.parseConversationSummary(botSummaryDict))
        XCTAssertFalse(botSummary.humanActive)
        XCTAssertTrue(botSummary.botActive)

        // 3. Zero fabricated countdowns when `window_free_until` / `window_api_until` is nil or `<= now`
        let now = try XCTUnwrap(CrmInboxContract.parseIsoDate("2026-12-14T10:00:00Z"))
        let freeNilTs = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: botSummary,
                freeWindowOpen: true,
                freeWindowExpiresAt: nil,
                apiWindowOpen: true
            ),
            now: now
        )
        XCTAssertEqual(freeNilTs.title, "Phiên chat miễn phí")
        XCTAssertFalse(freeNilTs.title.contains("48 giờ"))
        XCTAssertFalse(freeNilTs.title.contains("1 phút"))

        let freePastTs = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: botSummary,
                freeWindowOpen: true,
                freeWindowExpiresAt: "2026-12-14T09:59:59Z",
                apiWindowOpen: true
            ),
            now: now
        )
        XCTAssertEqual(freePastTs.title, "Phiên chat miễn phí · sắp hết")
        XCTAssertFalse(freePastTs.title.contains("1 phút"))

        let apiNilTs = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: botSummary,
                freeWindowOpen: false,
                apiWindowOpen: true,
                apiWindowExpiresAt: nil
            ),
            now: now
        )
        XCTAssertEqual(apiNilTs.title, "Cửa sổ CSKH 7 ngày")
        XCTAssertFalse(apiNilTs.title.contains("1 ngày"))

        let apiPastTs = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: botSummary,
                freeWindowOpen: false,
                apiWindowOpen: true,
                apiWindowExpiresAt: "2026-12-14T10:00:00Z"
            ),
            now: now
        )
        XCTAssertEqual(apiPastTs.title, "Trong cửa sổ CSKH 7 ngày")
        XCTAssertFalse(apiPastTs.title.contains("1 ngày"))
    }

    @MainActor
    func testCrmInbox_AuthorizedAttachedPhonesZnsGuardFailedErrorCodeAndRuntimeCopyHygiene() async throws {
        let convId = "99999999-1111-4222-8333-444444444401"
        let cycleId = "99999999-1111-4222-8333-444444444402"
        let contactId = "99999999-1111-4222-8333-444444444403"

        // 1. `authorizedAttachedPhones` strictly includes active contact phones, excluding inactive phones & unattached conversation.primaryPhone
        let unattachedConv = CrmInboxConversationSummary(
            conversationId: convId,
            channelKind: .zaloOa,
            primaryPhone: "0999888777",
            phoneMasked: false,
            hasPhone: false
        )
        let contactNoActive = CrmInboxThreadContact(
            contactId: contactId,
            fullName: "Khách Chưa Gắn SĐT",
            primaryPhone: nil,
            phones: [
                CrmContactPhone(contactPhoneId: "p-inactive", phoneNormalized: "0901112222", isPrimary: true, active: false)
            ],
            doNotContact: false
        )
        let expiredUnattachedThread = CrmInboxThreadDetail(
            conversation: unattachedConv,
            contact: contactNoActive,
            cycle: CrmInboxThreadCycle(careCycleId: cycleId, queueState: .assigned),
            freeWindowOpen: false,
            apiWindowOpen: false,
            phoneMasked: false
        )
        XCTAssertTrue(expiredUnattachedThread.authorizedAttachedPhones.isEmpty, "Inactive contact phones & unattached conversation.primaryPhone MUST NOT enter authorizedAttachedPhones")
        XCTAssertFalse(expiredUnattachedThread.canSendZnsInvite)
        XCTAssertTrue(
            expiredUnattachedThread.shouldOfferAttachPhoneBeforeZns(canManageCrm: false),
            "Expired window with SEC-03 satisfied & 0 active attached phones MUST offer '+ Gắn SĐT' CTA first"
        )

        let contactMultiActive = CrmInboxThreadContact(
            contactId: contactId,
            fullName: "Khách Đa SĐT",
            primaryPhone: "+84 912 345 678",
            phones: [
                CrmContactPhone(contactPhoneId: "p1", phoneNormalized: "0912345678", isPrimary: true, active: true),
                CrmContactPhone(contactPhoneId: "p2", phoneNormalized: "0987654321", isPrimary: false, active: true),
                CrmContactPhone(contactPhoneId: "p3", phoneNormalized: "0933444555", isPrimary: false, active: false)
            ],
            doNotContact: false
        )
        let multiPhoneThread = CrmInboxThreadDetail(
            conversation: CrmInboxConversationSummary(conversationId: convId, channelKind: .zaloOa, hasPhone: true),
            contact: contactMultiActive,
            cycle: CrmInboxThreadCycle(careCycleId: cycleId, queueState: .assigned),
            freeWindowOpen: false,
            apiWindowOpen: false,
            phoneMasked: false
        )
        XCTAssertEqual(multiPhoneThread.authorizedAttachedPhones, ["0912345678", "0987654321"])
        XCTAssertTrue(multiPhoneThread.canSendZnsInvite)
        XCTAssertFalse(multiPhoneThread.shouldOfferAttachPhoneBeforeZns(canManageCrm: false))

        // 2. FAILED message `error_code` -> Vietnamese `BackendHttpClient.codeMessagesVi` (zero raw uppercase code leakage)
        let failedKnownDict = try XCTUnwrap(Self.parseJsonDictionary("""
        {
          "message_id": "m-fail-1",
          "conversation_id": "\(convId)",
          "sender_kind": "OUTBOUND_AGENT",
          "content_type": "TEXT",
          "body_text": "Tin nhắn lỗi",
          "delivery_status": "FAILED",
          "error_code": "ZALO_CS_SEND_FAILED",
          "created_at": "2026-12-14T10:05:00Z"
        }
        """))
        let failedKnownMsg = try XCTUnwrap(CrmInboxContract.parseMessageItem(failedKnownDict))
        XCTAssertTrue(failedKnownMsg.isFailedDelivery)
        XCTAssertEqual(failedKnownMsg.deliveryErrorCode, "ZALO_CS_SEND_FAILED")
        XCTAssertNil(failedKnownMsg.deliveryErrorMessage)
        XCTAssertEqual(failedKnownMsg.resolvedDeliveryFailureReasonVi, BackendHttpClient.codeMessagesVi["ZALO_CS_SEND_FAILED"])

        let failedUnknownMsg = CrmInboxMessageItem(
            messageId: "m-fail-2",
            senderKind: .outboundAgent,
            bodyText: "Tin nhắn lỗi mã lạ",
            deliveryStatus: "FAILED",
            deliveryErrorCode: "SOME_NEW_VENDOR_ERR_CODE"
        )
        let unknownReason = try XCTUnwrap(failedUnknownMsg.resolvedDeliveryFailureReasonVi)
        XCTAssertFalse(unknownReason.contains("SOME_NEW_VENDOR_ERR_CODE"), "MUST NOT leak raw uppercase error code on bubble")
        XCTAssertEqual(unknownReason, BackendHttpClient.codeMessagesVi["CHANNEL_SEND_FAILED"])

        // 3. `crmAccess.isManagerOrAdmin` consistency (`canAdminCrm: true, canManageCrm: false`) & `claimNextCrmInboxConversation` banner copy hygiene
        let baseUrl = "https://inbox-admin-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/crm/inbox/conversations/next/assign" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"claimed":true,"conversation_id":"\#(convId)","care_cycle_id":"\#(cycleId)","queue_state":"ASSIGNED"}}"#
                )
            }
            if path == "/api/crm/inbox/conversations/\(convId)" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversation":{"conversation_id":"\#(convId)","channel_kind":"ZALO_OA"},"cycle":{"care_cycle_id":"\#(cycleId)","queue_state":"ASSIGNED"},"messages":[],"free_window_open":true,"phone_masked":false}}"#
                )
            }
            return Self.makeJsonResponse(
                req,
                statusCode: 200,
                json: #"{"ok":true,"data":{"items":[],"pagination":{"page":1,"page_size":20,"total_count":0,"total_pages":0},"bucket_counts":{"needs_assignment":0}}}"#
            )
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "inbox.admin", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "adm-1", username: "crm.admin", fullName: "Admin CRM")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(
            canAccess: true,
            roles: [.crmAdmin],
            canOperateLeads: false,
            canManageCrm: false,
            canResolveDisputes: true,
            canAdminCrm: true,
            canViewBodAnalytics: false
        )
        XCTAssertTrue(vm.crmAccess.isManagerOrAdmin)
        XCTAssertTrue(vm.canOperateCrmInbox)
        vm.reconcileCrmInboxQueryForCurrentRole()
        XCTAssertEqual(vm.crmInboxQuery.bucket, .needsAssignment, "Pure CRM_ADMIN MUST receive Manager Inbox buckets via isManagerOrAdmin")

        let claimedConvId = await vm.claimNextCrmInboxConversation()
        XCTAssertEqual(claimedConvId, convId)
        XCTAssertEqual(vm.bannerMessage, "Đã nhận tư vấn hội thoại.")
        XCTAssertFalse(vm.bannerMessage?.localizedCaseInsensitiveContains("nhận hội thoại tiếp theo") == true)

        // Source-level hygiene check across ViewModel + Screens + Service when readable on Simulator host
        let repoRoot = URL(fileURLWithPath: String(describing: #filePath))
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let checkedSourcePaths = [
            "HRPBI/UI/MiniBiViewModel.swift",
            "HRPBI/UI/Screens/CrmInboxScreen.swift",
            "HRPBI/UI/Screens/CrmHubScreen.swift",
            "HRPBI/UI/Screens/HomeScreen.swift",
            "HRPBI/Data/CrmInboxService.swift"
        ]
        for relPath in checkedSourcePaths {
            let fileUrl = repoRoot.appendingPathComponent(relPath)
            if FileManager.default.isReadableFile(atPath: fileUrl.path) {
                let source = try String(contentsOf: fileUrl, encoding: .utf8)
                XCTAssertFalse(
                    source.localizedCaseInsensitiveContains("nhận hội thoại tiếp theo"),
                    "\(relPath) MUST have 0 occurrences of forbidden string 'nhận hội thoại tiếp theo'"
                )
            }
        }
    }

    @MainActor
    func testCrmInbox_CareCycleAndContactDeepLinkResolutionAndListPollingPauseDuringThread() async throws {
        let baseUrl = "https://inbox-dl-\(UUID().uuidString.prefix(8).lowercased()).test"
        let cycleWithConv = "12121212-3434-4545-8686-787878787801"
        let cycleNoConv = "12121212-3434-4545-8686-787878787802"
        let contactWithConv = "12121212-3434-4545-8686-787878787803"
        let resolvedConvFromCycle = "abababab-1111-4222-8333-cdcdcdcdcd01"
        let resolvedConvFromContact = "abababab-1111-4222-8333-cdcdcdcdcd02"

        // 1. Contract deep-link parser preserves `careCycleId` & `contactId` on `.inbox(...)`
        let parsedTarget = CrmContract.parseNotificationDeepLink(
            path: "/crm/inbox?care_cycle_id=\(cycleWithConv)&contact_id=\(contactWithConv)",
            careCycleId: nil
        )
        XCTAssertEqual(
            parsedTarget,
            CrmNotificationDeepLinkTarget.inbox(conversationId: nil, careCycleId: cycleWithConv, contactId: contactWithConv)
        )

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let query = req.url?.query ?? ""

            if path == "/api/crm/inbox/thread" {
                if query.contains("care_cycle_id=\(cycleWithConv)") {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"conversation":{"conversation_id":"\#(resolvedConvFromCycle)","channel_kind":"ZALO_OA","contact_full_name":"Khách Từ Cycle"},"cycle":{"care_cycle_id":"\#(cycleWithConv)","queue_state":"ASSIGNED"},"messages":[],"free_window_open":true,"phone_masked":false}}"#
                    )
                }
                if query.contains("contact_id=\(contactWithConv)") {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"conversation":{"conversation_id":"\#(resolvedConvFromContact)","channel_kind":"FACEBOOK_PAGE","contact_full_name":"Khách Từ Contact"},"messages":[],"free_window_open":true,"phone_masked":false}}"#
                    )
                }
                if query.contains("care_cycle_id=\(cycleNoConv)") {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"conversation":null,"cycle":{"care_cycle_id":"\#(cycleNoConv)","queue_state":"ASSIGNED"},"messages":[],"free_window_open":false,"api_window_open":false,"phone_masked":false}}"#
                    )
                }
            }

            if path == "/api/crm/leads/\(cycleNoConv)" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"care_cycle":{"care_cycle_id":"\#(cycleNoConv)","contact_id":"\#(contactWithConv)","full_name":"Ứng Viên Chưa Có Chat","queue_state":"ASSIGNED","stage":"NEW","version":1}}}"#
                )
            }

            if path == "/api/crm/inbox/conversations/\(resolvedConvFromCycle)" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversation":{"conversation_id":"\#(resolvedConvFromCycle)","channel_kind":"ZALO_OA"},"messages":[]}}"#
                )
            }

            return Self.makeJsonResponse(
                req,
                statusCode: 200,
                json: #"{"ok":true,"data":{"items":[],"pagination":{"page":1,"page_size":20,"total_count":0,"total_pages":0},"bucket_counts":{"my_assigned":1}}}"#
            )
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "inbox.dl", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "ag-dl", username: "crm.agent.dl", fullName: "TVV DeepLink")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmAgent], canOperateLeads: true, canManageCrm: false)

        // 2a. `/crm/inbox?care_cycle_id=<uuid>` resolves conversation via `GET /api/crm/inbox/thread` and opens thread sheet
        vm.openWebPath("/crm/inbox?care_cycle_id=\(cycleWithConv)")
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(vm.currentDestination, .crm)
        XCTAssertEqual(vm.crmSelectedSubTab, .inbox)
        XCTAssertEqual(vm.crmInboxSelectedConversationId, resolvedConvFromCycle)
        XCTAssertEqual(vm.crmInboxActiveThread?.conversation?.conversationId, resolvedConvFromCycle)

        // 2b. `/crm/inbox?contact_id=<uuid>` resolves conversation via `GET /api/crm/inbox/thread?contact_id=...`
        vm.closeCrmInboxThread()
        vm.openWebPath("/crm/inbox?contact_id=\(contactWithConv)")
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(vm.crmInboxSelectedConversationId, resolvedConvFromContact)

        // 2c. `/crm/inbox?care_cycle_id=<uuid>` when `thread.conversation == nil` falls back to 360° Lead detail
        vm.closeCrmInboxThread()
        MockURLProtocol.resetRecordedUrls()
        vm.openWebPath("/crm/inbox?care_cycle_id=\(cycleNoConv)")
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertNil(vm.crmInboxSelectedConversationId)
        XCTAssertEqual(vm.crmSelectedSubTab, .profiles)
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).contains(where: { $0.contains("/api/crm/leads/\(cycleNoConv)") }),
            "When /api/crm/inbox/thread has conversation == nil, deep-link MUST fall back to 360° Lead detail"
        )

        // 3. List polling pauses automatically while thread detail sheet is open and resumes after close
        vm.crmSelectedSubTab = .inbox
        vm.crmInboxListPollIntervalNanoseconds = 50_000_000
        vm.startCrmInboxListPolling(isSceneActive: true)
        XCTAssertTrue(vm.isCrmInboxListPollingActive)

        await vm.selectCrmInboxConversation(resolvedConvFromCycle)
        XCTAssertFalse(vm.isCrmInboxListPollingActive, "Opening thread detail MUST pause background Inbox list polling")

        vm.startCrmInboxListPolling(isSceneActive: true)
        XCTAssertFalse(vm.isCrmInboxListPollingActive, "List polling MUST NOT start while crmInboxSelectedConversationId != nil")

        vm.closeCrmInboxThread()
        vm.startCrmInboxListPolling(isSceneActive: true)
        XCTAssertTrue(vm.isCrmInboxListPollingActive, "List polling MUST resume once thread detail closes")
        vm.stopCrmInboxListPolling()
        XCTAssertFalse(vm.isCrmInboxListPollingActive)
    }

    func testCrmInbox_CompactWindowBannerLabelsAndLocalReadStoreClockSkewIsolation() throws {
        // 1. Compact single-line window status titles (`compactTitle`) + compact SLA / 360° / Web-OA labels
        XCTAssertEqual(CrmInboxLabels.slaBreachedCompactBadge, "Quá hạn >10p")
        XCTAssertEqual(CrmInboxLabels.openProfile360CompactChip, "Hồ sơ 360°")
        XCTAssertEqual(CrmLabels.newInboundTouchWebOaBadgeLabel, "Web/OA mới tương tác")

        let now = try XCTUnwrap(CrmInboxContract.parseIsoDate("2026-12-15T01:00:00Z"))
        let baseConv = CrmInboxConversationSummary(
            conversationId: "11111111-2222-4333-8444-555555555599",
            channelKind: .zaloOa
        )

        let compactNoConv = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(conversation: nil),
            now: now
        )
        XCTAssertEqual(compactNoConv.compactTitle, "Chưa có hội thoại OA / Fanpage")

        let compactExpired = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(conversation: baseConv, freeWindowOpen: false, apiWindowOpen: false),
            now: now
        )
        XCTAssertEqual(compactExpired.compactTitle, "Hết phiên chat tự do")

        let compactFree42h = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: true,
                freeWindowExpiresAt: "2026-12-16T19:20:00Z",
                apiWindowOpen: true
            ),
            now: now
        )
        XCTAssertEqual(compactFree42h.compactTitle, "Miễn phí · còn 42g")

        let compactFree35m = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: true,
                freeWindowExpiresAt: "2026-12-15T01:35:00Z",
                apiWindowOpen: true
            ),
            now: now
        )
        XCTAssertEqual(compactFree35m.compactTitle, "Miễn phí · còn 35p")

        let compactFreeNil = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(conversation: baseConv, freeWindowOpen: true, freeWindowExpiresAt: nil),
            now: now
        )
        XCTAssertEqual(compactFreeNil.compactTitle, "Miễn phí")

        let compactHuman = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: true,
                humanActive: true,
                humanActiveUntil: "2026-12-15T01:25:00Z"
            ),
            now: now
        )
        XCTAssertEqual(compactHuman.compactTitle, "Nhường TVV · còn 25p")

        let compactApi5d = CrmInboxContract.resolveInboxWindowStatus(
            thread: CrmInboxThreadDetail(
                conversation: baseConv,
                freeWindowOpen: false,
                apiWindowOpen: true,
                apiWindowExpiresAt: "2026-12-20T01:00:00Z"
            ),
            now: now
        )
        XCTAssertEqual(compactApi5d.compactTitle, "CSKH 7 ngày · còn 5 ngày")

        // 2. PA 2B `CrmInboxLocalReadStore`: ISO8601 with/without fractional seconds, clock-skew safety, and host/account isolation
        let suiteName = "hrpb.tests.inbox.read.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let convId = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeee01"
        let storeProdUserA = CrmInboxLocalReadStore(
            serverHost: "https://bi.hrpartner.vn",
            actorUserId: "user-A",
            userDefaults: defaults
        )

        // Initial unread item (no fractional seconds on ISO8601 timestamp, SLA breached == true)
        let unreadSummaryV1 = CrmInboxConversationSummary(
            conversationId: convId,
            channelKind: .zaloOa,
            lastInboundAt: "2026-12-15T01:20:30Z",
            lastMessageAt: "2026-12-15T01:20:30Z",
            slaBreached: true,
            unreadCount: 1
        )
        XCTAssertEqual(storeProdUserA.effectiveUnreadCount(for: unreadSummaryV1), 1)

        // Mark read using server timestamp -> effectiveUnreadCount becomes 0 immediately while slaBreached stays true
        let wm1 = try XCTUnwrap(storeProdUserA.markConversationRead(unreadSummaryV1))
        XCTAssertEqual(storeProdUserA.effectiveUnreadCount(for: unreadSummaryV1), 0)
        XCTAssertTrue(unreadSummaryV1.slaBreached, "SLA breach flag MUST NEVER be suppressed by local read watermark")

        // Equivalent instant expressed with +07:00 timezone and .000 fractional seconds -> still <= watermark -> 0
        let sameInstantOffsetSummary = CrmInboxConversationSummary(
            conversationId: convId,
            channelKind: .zaloOa,
            lastMessageAt: "2026-12-15T08:20:30.000+07:00",
            unreadCount: 1
        )
        XCTAssertEqual(storeProdUserA.effectiveUnreadCount(for: sameInstantOffsetSummary), 0)

        // Customer sends a newer message with sub-second fractional timestamp (+450ms: 01:20:30.450Z > 01:20:30Z) -> badge reappears!
        let newerSubSecondSummary = CrmInboxConversationSummary(
            conversationId: convId,
            channelKind: .zaloOa,
            lastInboundAt: "2026-12-15T01:20:30.450Z",
            lastMessageAt: "2026-12-15T01:20:30.450Z",
            unreadCount: 2
        )
        XCTAssertEqual(
            storeProdUserA.effectiveUnreadCount(for: newerSubSecondSummary),
            2,
            "Sub-second newer server message MUST cause unread badge to reappear"
        )

        // Clock-skew guard: even if server clock is ahead of device clock (e.g. year 2099), watermark uses ONLY server timestamp, never Date()
        let futureThread = CrmInboxThreadDetail(
            conversation: newerSubSecondSummary,
            messages: [
                CrmInboxMessageItem(
                    messageId: "m-future",
                    conversationId: convId,
                    senderKind: .inboundCustomer,
                    bodyText: "Tin nhắn mới",
                    createdAt: "2099-05-01T12:00:00.123456Z"
                )
            ]
        )
        let wmFuture = try XCTUnwrap(storeProdUserA.markThreadRead(futureThread))
        XCTAssertGreaterThan(wmFuture, wm1)
        let summaryAtFuture = CrmInboxConversationSummary(
            conversationId: convId,
            channelKind: .zaloOa,
            lastMessageAt: "2099-05-01T12:00:00.123456Z",
            unreadCount: 1
        )
        XCTAssertEqual(storeProdUserA.effectiveUnreadCount(for: summaryAtFuture), 0)

        // Older timestamp never moves watermark backwards (monotonic invariant)
        let wmAfterOlder = try XCTUnwrap(storeProdUserA.markConversationRead(unreadSummaryV1))
        XCTAssertEqual(wmAfterOlder, wmFuture)

        // Persistence across fresh store instance for same (serverHost, actorUserId)
        let reloadedStoreUserA = CrmInboxLocalReadStore(
            serverHost: "bi.hrpartner.vn",
            actorUserId: "USER-A",
            userDefaults: defaults
        )
        XCTAssertEqual(reloadedStoreUserA.effectiveUnreadCount(for: summaryAtFuture), 0)

        // Strict isolation across different actorUserId AND different serverHost
        let storeProdUserB = CrmInboxLocalReadStore(
            serverHost: "https://bi.hrpartner.vn",
            actorUserId: "user-B",
            userDefaults: defaults
        )
        XCTAssertEqual(storeProdUserB.effectiveUnreadCount(for: unreadSummaryV1), 1, "User B MUST NOT inherit User A's read watermarks")

        let storeUatUserA = CrmInboxLocalReadStore(
            serverHost: "https://bi.x-ai.click",
            actorUserId: "user-A",
            userDefaults: defaults
        )
        XCTAssertEqual(storeUatUserA.effectiveUnreadCount(for: unreadSummaryV1), 1, "Different server host MUST NOT share read watermarks")

        // Logout / account-switch memory clear
        storeProdUserA.clearMemoryState()
        XCTAssertNil(storeProdUserA.currentScopeKey)
        XCTAssertEqual(storeProdUserA.inMemoryEntryCount, 0)

        // 3. `updated_at` metadata MUST NOT pollute `lastMessageAt`, and `parseThreadDetail` MUST preserve `hasPhone == false` for `canAttachPhone`
        let updatedOnlySummary = try XCTUnwrap(CrmInboxContract.parseConversationSummary([
            "conversation_id": convId,
            "channel_kind": "ZALO_OA",
            "updated_at": "2099-12-31T00:00:00Z"
        ]))
        XCTAssertNil(updatedOnlySummary.lastMessageAt, "Metadata updated_at MUST NOT be treated as lastMessageAt")

        let unattachedThreadParsed = CrmInboxContract.parseThreadDetail([
            "ok": true,
            "data": [
                "conversation": [
                    "conversation_id": convId,
                    "channel_kind": "ZALO_OA",
                    "has_phone": false
                ],
                "contact": [
                    "contact_id": "11111111-2222-4333-8444-555555555512",
                    "full_name": "Khách Chưa Gắn",
                    "primary_phone": "0912345678"
                ],
                "cycle": [
                    "care_cycle_id": "11111111-2222-4333-8444-555555555513",
                    "queue_state": "ASSIGNED"
                ],
                "sla_breached": true,
                "phone_masked": false
            ]
        ])
        XCTAssertEqual(unattachedThreadParsed.conversation?.hasPhone, false)
        XCTAssertNil(unattachedThreadParsed.conversation?.primaryPhone)
        XCTAssertTrue(unattachedThreadParsed.canAttachPhone(canManageCrm: false))
        XCTAssertEqual(unattachedThreadParsed.conversation?.slaBreached, true)
    }

    @MainActor
    func testCrmInbox_ViewModelUnreadWatermarkLifecyclePollAdvanceAndLogoutIsolation() async throws {
        let baseUrl = "https://inbox-pa2b-\(UUID().uuidString.prefix(8).lowercased()).test"
        let convId = "dededede-1111-4222-8333-eeeeeeee0001"
        var serverLatestMsgAt = "2026-12-15T01:30:00Z"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/crm/inbox/conversations" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "items": [
                          {
                            "conversation_id": "\(convId)",
                            "channel_kind": "ZALO_OA",
                            "contact_full_name": "Phạm Thị Thu",
                            "has_phone": true,
                            "primary_phone": "0912345678",
                            "queue_state": "ASSIGNED",
                            "assigned_display_name": "TVV 01",
                            "last_message_preview": "Cho em hỏi ca làm việc ạ",
                            "last_inbound_at": "\(serverLatestMsgAt)",
                            "last_message_at": "\(serverLatestMsgAt)",
                            "sla_breached": true,
                            "unread_count": 1
                          }
                        ],
                        "pagination": { "page": 1, "page_size": 20, "total_count": 1, "total_pages": 1 },
                        "bucket_counts": { "my_assigned": 1 }
                      }
                    }
                    """
                )
            }
            if path == "/api/crm/inbox/conversations/\(convId)" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "conversation": {
                          "conversation_id": "\(convId)",
                          "channel_kind": "ZALO_OA",
                          "has_phone": true,
                          "last_message_preview": "Cho em hỏi ca làm việc ạ",
                          "last_inbound_at": "\(serverLatestMsgAt)",
                          "last_message_at": "\(serverLatestMsgAt)",
                          "unread_count": 1
                        },
                        "contact": {
                          "contact_id": "dededede-1111-4222-8333-eeeeeeee0002",
                          "full_name": "Phạm Thị Thu",
                          "primary_phone": "0912345678",
                          "do_not_contact": false
                        },
                        "cycle": {
                          "care_cycle_id": "dededede-1111-4222-8333-eeeeeeee0003",
                          "queue_state": "ASSIGNED",
                          "stage": "CONTACTING",
                          "assigned_display_name": "TVV 01",
                          "version": 1
                        },
                        "window": {
                          "free_window_open": true,
                          "window_free_until": "2026-12-16T19:30:00Z",
                          "effective_handover_mode": "HUMAN_TALKING"
                        },
                        "messages": [
                          {
                            "message_id": "m-1",
                            "conversation_id": "\(convId)",
                            "sender_kind": "INBOUND_CUSTOMER",
                            "content_type": "TEXT",
                            "body_text": "Cho em hỏi ca làm việc ạ",
                            "created_at": "\(serverLatestMsgAt)"
                          }
                        ],
                        "sla_breached": true,
                        "phone_masked": false
                      }
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "inbox.pa2b", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "agent-01", username: "tvv.01", fullName: "TVV 01")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmAgent], canOperateLeads: true, canManageCrm: false)

        // 1. Before opening thread: unread badge is 1
        await vm.loadCrmInboxConversations(reset: true)
        let initialItem = try XCTUnwrap(vm.crmInboxConversations.first)
        XCTAssertEqual(vm.effectiveCrmInboxUnreadCount(for: initialItem), 1)
        XCTAssertEqual(vm.crmInboxEffectiveUnreadThreadCount, 1)

        // 2. Open thread -> watermark recorded immediately AND root `data` fields (`sla_breached`, `contact`, `cycle`) remain intact BEFORE list reload!
        await vm.selectCrmInboxConversation(convId)
        let immediateAfterOpenItem = try XCTUnwrap(vm.crmInboxConversations.first)
        XCTAssertTrue(immediateAfterOpenItem.slaBreached, "Root data.sla_breached MUST NOT reset to false after selectCrmInboxConversation")
        XCTAssertEqual(immediateAfterOpenItem.contactFullName, "Phạm Thị Thu")
        XCTAssertEqual(immediateAfterOpenItem.queueState, .assigned)
        XCTAssertEqual(immediateAfterOpenItem.assignedDisplayName, "TVV 01")
        XCTAssertEqual(immediateAfterOpenItem.primaryPhone, "0912345678")
        XCTAssertEqual(vm.effectiveCrmInboxUnreadCount(for: immediateAfterOpenItem), 0)

        await vm.loadCrmInboxConversations(reset: true)
        let afterReadItem = try XCTUnwrap(vm.crmInboxConversations.first)
        XCTAssertEqual(afterReadItem.unreadCount, 1, "Raw server DTO still reports unread_count == 1")
        XCTAssertEqual(vm.effectiveCrmInboxUnreadCount(for: afterReadItem), 0, "PA 2B local watermark MUST clear unread badge to 0")
        XCTAssertEqual(vm.crmInboxEffectiveUnreadThreadCount, 0)
        XCTAssertTrue(afterReadItem.slaBreached, "SLA breach indicator MUST remain intact after reading")

        // 3. Customer sends a newer message while user is back on the list -> unread badge reappears automatically!
        vm.closeCrmInboxThread()
        serverLatestMsgAt = "2026-12-15T01:35:12.780Z"
        await vm.loadCrmInboxConversations(reset: true)
        let newerItem = try XCTUnwrap(vm.crmInboxConversations.first)
        XCTAssertEqual(vm.effectiveCrmInboxUnreadCount(for: newerItem), 1, "Newer server message MUST re-surface unread badge")
        XCTAssertEqual(vm.crmInboxEffectiveUnreadThreadCount, 1)

        // 4. Re-opening / polling active thread advances watermark to `01:35:12.780Z` -> clears badge again
        await vm.selectCrmInboxConversation(convId)
        XCTAssertEqual(vm.effectiveCrmInboxUnreadCount(for: newerItem), 0)
        XCTAssertEqual(vm.crmInboxEffectiveUnreadThreadCount, 0)

        // 5. Logout clears in-memory read store state, and switching to `agent-02` does NOT inherit `agent-01`'s read watermark
        await vm.performLogout()
        XCTAssertNil(vm.crmInboxLocalReadStore.currentScopeKey)
        XCTAssertEqual(vm.crmInboxLocalReadStore.inMemoryEntryCount, 0)

        vm.currentUser = MiniBiUser(id: "agent-02", username: "tvv.02", fullName: "TVV 02")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmAgent], canOperateLeads: true, canManageCrm: false)
        await vm.loadCrmInboxConversations(reset: true)
        let otherAgentItem = try XCTUnwrap(vm.crmInboxConversations.first)
        XCTAssertEqual(vm.effectiveCrmInboxUnreadCount(for: otherAgentItem), 1, "Different user account MUST NOT inherit previous user's read state")
    }

    // MARK: - Direct APNs Push, App Icon Badge, Lock-Screen Quick Reply & Server Read Sync Tests

    private final class MockPushNotificationBridge: PushSystemBridge, @unchecked Sendable {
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

    @MainActor
    func testApnsPush_HexEncodingDeviceRegistrationDedupeRbacGuardsAndLogoutHostSwitch401Unregister() async throws {
        // 1. Lowercase hex APNs device token encoding
        XCTAssertEqual(PushNotificationContract.encodeDeviceTokenHex(Data()), "")
        let rawTokenA = Data([0x00, 0x0A, 0xBC, 0xEF, 0x10, 0x9F, 0x42, 0x05])
        let tokenHexA = PushNotificationContract.encodeDeviceTokenHex(rawTokenA)
        XCTAssertEqual(tokenHexA, "000abcef109f4205")
        let rawTokenB = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02, 0x03, 0x04])
        let tokenHexB = PushNotificationContract.encodeDeviceTokenHex(rawTokenB)
        XCTAssertEqual(tokenHexB, "deadbeef01020304")

        let baseUrl = "https://push-reg-\(UUID().uuidString.prefix(8).lowercased()).test"
        let cookieUrl = try XCTUnwrap(URL(string: baseUrl))
        var requestSequence: [String] = []
        let seqLock = NSLock()

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let method = req.httpMethod ?? "GET"
            let path = req.url?.path ?? ""
            seqLock.lock()
            requestSequence.append("\(method) \(path)")
            seqLock.unlock()

            if path == "/api/push/devices" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"registered":true}}"#)
            }
            if path == "/api/push/devices" && method == "DELETE" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"unregistered":true}}"#)
            }
            if path == "/api/auth/logout" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true}"#)
            }
            if path == "/api/crm/access" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"can_access":true,"roles":["CRM_AGENT"],"can_operate_leads":true,"can_manage_crm":false}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let client = makeMockHttpClientForHost(baseUrl)
        let sessionCookie = try XCTUnwrap(HTTPCookie(properties: [
            .domain: cookieUrl.host!,
            .path: "/",
            .name: "hrp_session",
            .value: "tok_staff_01",
            .secure: true
        ]))
        client.cookieStore.saveCookies([sessionCookie], for: cookieUrl)

        let pushKeychain = KeychainStore(serviceName: "com.aistudio.minibi.push.test.\(UUID().uuidString)")
        let suiteName = "com.aistudio.minibi.push.test.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let bridge = MockPushNotificationBridge()
        let pushManager = PushNotificationManager(
            httpClient: client,
            keychain: pushKeychain,
            userDefaults: testDefaults,
            systemBridge: bridge,
            apnsEnvironmentProvider: { "production" },
            bundleIdProvider: { "com.aistudio.minibi.hrpbia" },
            appVersionProvider: { "1.1.9.15122026" }
        )

        // Stable per-install device_id persisted across re-instantiation
        let deviceId1 = pushManager.getOrCreateDeviceId()
        XCTAssertFalse(deviceId1.isEmpty)
        let rehydratedPushManager = PushNotificationManager(
            httpClient: client,
            keychain: pushKeychain,
            userDefaults: testDefaults,
            systemBridge: bridge
        )
        XCTAssertEqual(rehydratedPushManager.getOrCreateDeviceId(), deviceId1)

        // 2. Partner & CRM_BOD_VIEWER MUST make 0 calls to /api/push/devices and never prompt permission
        pushManager.didRegisterForRemoteNotifications(deviceToken: rawTokenA)
        try await Task.sleep(nanoseconds: 30_000_000)

        pushManager.updateSessionContext(PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "partner-01",
            isPartner: true,
            isBodViewer: false,
            crmAccessLoaded: true
        ))
        pushManager.requestAuthorizationAndRegisterIfEligible()
        let partnerOk = await pushManager.registerDeviceIfEligible()
        XCTAssertFalse(partnerOk)
        XCTAssertEqual(bridge.requestAuthCallCount, 0)

        pushManager.updateSessionContext(PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "bod-01",
            isPartner: false,
            isBodViewer: true,
            crmAccessLoaded: true
        ))
        pushManager.requestAuthorizationAndRegisterIfEligible()
        let bodOk = await pushManager.registerDeviceIfEligible()
        XCTAssertFalse(bodOk)
        XCTAssertEqual(bridge.requestAuthCallCount, 0)

        // Unloaded CRM access also waits before registering (prevents BOD viewer leak before loadCrmAccess completes)
        pushManager.updateSessionContext(PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "staff-01",
            isPartner: false,
            isBodViewer: false,
            crmAccessLoaded: false
        ))
        let unloadedOk = await pushManager.registerDeviceIfEligible()
        XCTAssertFalse(unloadedOk)
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/push/devices") }.isEmpty,
            "Partner, CRM_BOD_VIEWER, and unloaded-access sessions MUST make 0 calls to /api/push/devices"
        )

        // 3. Eligible HRP staff registers device once -> exact payload + Origin + Cookie + 0 forbidden authority headers
        let staffContext = PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "staff-01",
            isPartner: false,
            isBodViewer: false,
            crmAccessLoaded: true
        )
        pushManager.updateSessionContext(staffContext)
        pushManager.requestAuthorizationAndRegisterIfEligible()
        XCTAssertEqual(bridge.requestAuthCallCount, 1)

        let firstRegOk = await pushManager.registerDeviceIfEligible()
        XCTAssertTrue(firstRegOk)
        let postReqsAfterFirst = Self.recordedRequests(forBaseUrl: baseUrl).filter {
            $0.method == "POST" && $0.url.contains("/api/push/devices")
        }
        XCTAssertEqual(postReqsAfterFirst.count, 1)
        let regReq = try XCTUnwrap(postReqsAfterFirst.first)
        XCTAssertEqual(Self.headerValue(regReq.headers, name: "Origin"), baseUrl)
        XCTAssertEqual(Self.headerValue(regReq.headers, name: "Cookie"), "hrp_session=tok_staff_01")
        for forbidden in BackendHttpClient.forbiddenAuthorityHeaders {
            XCTAssertNil(Self.headerValue(regReq.headers, name: forbidden), "Forbidden header \(forbidden) must not be sent")
        }
        let regBody = try XCTUnwrap(Self.parseJsonDictionary(regReq.bodyString))
        XCTAssertEqual(regBody["platform"] as? String, "ios_apns")
        XCTAssertEqual(regBody["device_id"] as? String, deviceId1)
        XCTAssertEqual(regBody["push_token"] as? String, tokenHexA)
        XCTAssertEqual(regBody["apns_environment"] as? String, "production")
        XCTAssertEqual(regBody["app_bundle_id"] as? String, "com.aistudio.minibi.hrpbia")
        XCTAssertEqual(regBody["app_version"] as? String, "1.1.9.15122026")

        // 4. Deduplication by (host, appUserId, token): duplicate call fires 0 new POSTs; token rotation fires 1 new POST
        let dedupedOk = await pushManager.registerDeviceIfEligible()
        XCTAssertTrue(dedupedOk)
        XCTAssertEqual(
            Self.recordedRequests(forBaseUrl: baseUrl).filter { $0.method == "POST" && $0.url.contains("/api/push/devices") }.count,
            1,
            "Same (host, appUserId, token) MUST be deduplicated"
        )

        pushManager.didRegisterForRemoteNotifications(deviceToken: rawTokenB)
        try await Task.sleep(nanoseconds: 50_000_000)
        let postReqsAfterRotate = Self.recordedRequests(forBaseUrl: baseUrl).filter {
            $0.method == "POST" && $0.url.contains("/api/push/devices")
        }
        XCTAssertEqual(postReqsAfterRotate.count, 2, "Rotated APNs token MUST re-register via POST /api/push/devices")
        let rotatedReq = try XCTUnwrap(postReqsAfterRotate.last)
        let rotatedBody = try XCTUnwrap(Self.parseJsonDictionary(rotatedReq.bodyString))
        XCTAssertEqual(rotatedBody["push_token"] as? String, tokenHexB)

        // 5. Logout calls DELETE /api/push/devices?platform=ios_apns&device_id=<id> BEFORE POST /api/auth/logout and resets badge = 0
        let repo = MiniBiRepository(httpClient: client, keychain: pushKeychain)
        let remMgr = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "push.rem.\(UUID().uuidString)",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false
        )
        let vm = MiniBiViewModel(
            repository: repo,
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: remMgr,
            draftStoreDefaults: testDefaults,
            pushNotificationManager: pushManager
        )
        _ = client.setBaseUrl(baseUrl)
        vm.currentUser = MiniBiUser(id: "staff-01", username: "tvv.01", fullName: "TVV 01")
        vm.isAuthenticated = true
        await pushManager.syncBadgeCountAsync(5)
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 5)

        seqLock.lock()
        requestSequence.removeAll()
        seqLock.unlock()
        MockURLProtocol.resetRecordedUrls()

        await vm.performLogout()

        let deleteReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "DELETE" && $0.url.contains("/api/push/devices") })
        )
        XCTAssertTrue(deleteReq.url.contains("platform=ios_apns"))
        XCTAssertTrue(deleteReq.url.contains("device_id=\(deviceId1)"))
        XCTAssertEqual(Self.headerValue(deleteReq.headers, name: "Origin"), baseUrl)
        XCTAssertEqual(Self.headerValue(deleteReq.headers, name: "Cookie"), "hrp_session=tok_staff_01")
        XCTAssertNil(Self.headerValue(deleteReq.headers, name: "Content-Type"), "Bodyless DELETE MUST omit Content-Type")
        for forbidden in BackendHttpClient.forbiddenAuthorityHeaders {
            XCTAssertNil(Self.headerValue(deleteReq.headers, name: forbidden))
        }

        seqLock.lock()
        let snapshotSeq = requestSequence
        seqLock.unlock()
        let deleteIdx = try XCTUnwrap(snapshotSeq.firstIndex(of: "DELETE /api/push/devices"))
        let logoutIdx = try XCTUnwrap(snapshotSeq.firstIndex(of: "POST /api/auth/logout"))
        XCTAssertLessThan(deleteIdx, logoutIdx, "DELETE /api/push/devices MUST run BEFORE POST /api/auth/logout clears session")
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 0)
        XCTAssertEqual(remMgr.lastSyncedAppBadgeCount, 0)
        XCTAssertEqual(bridge.badgeHistory.last, 0)

        // 6. Host switch (selectEnvironmentVariant) fires DELETE with old host/cookie BEFORE clearing credentials and resets badge = 0
        client.cookieStore.saveCookies([sessionCookie], for: cookieUrl)
        pushManager.updateSessionContext(staffContext)
        let hostSwitchRegOk = await pushManager.registerDeviceIfEligible()
        XCTAssertTrue(hostSwitchRegOk)
        await pushManager.syncBadgeCountAsync(4)
        MockURLProtocol.resetRecordedUrls()

        vm.selectEnvironmentVariant(.staging)
        if let unregisterTask = vm.lastPushUnregisterTask {
            _ = await unregisterTask.value
        }
        let hostSwitchDelete = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "DELETE" && $0.url.contains("/api/push/devices") })
        )
        XCTAssertEqual(Self.headerValue(hostSwitchDelete.headers, name: "Origin"), baseUrl)
        XCTAssertEqual(Self.headerValue(hostSwitchDelete.headers, name: "Cookie"), "hrp_session=tok_staff_01")
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 0)
        XCTAssertEqual(bridge.badgeHistory.last, 0)

        // 7. HTTP 401 expiry triggers DELETE /api/push/devices before clearing cookies and resets badge = 0
        _ = client.setBaseUrl(baseUrl)
        client.cookieStore.saveCookies([sessionCookie], for: cookieUrl)
        vm.currentUser = MiniBiUser(id: "staff-01", username: "tvv.01", fullName: "TVV 01")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmAgent], canOperateLeads: true, canManageCrm: false)
        pushManager.updateSessionContext(staffContext)
        let expiryRegOk = await pushManager.registerDeviceIfEligible()
        XCTAssertTrue(expiryRegOk)
        await pushManager.syncBadgeCountAsync(3)

        MockURLProtocol.resetRecordedUrls()
        let prevHandler = MockURLProtocol.requestHandler
        MockURLProtocol.requestHandler = { req in
            if req.url?.path == "/api/crm/inbox/conversations" {
                return Self.makeJsonResponse(req, statusCode: 401, json: #"{"ok":false,"error":{"code":"UNAUTHENTICATED"}}"#)
            }
            return try prevHandler!(req)
        }
        await vm.loadCrmInboxConversations(reset: true)
        if let unregister401Task = vm.lastPushUnregisterTask {
            _ = await unregister401Task.value
        }
        let delete401 = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "DELETE" && $0.url.contains("/api/push/devices") })
        )
        XCTAssertEqual(Self.headerValue(delete401.headers, name: "Origin"), baseUrl)
        XCTAssertEqual(Self.headerValue(delete401.headers, name: "Cookie"), "hrp_session=tok_staff_01")
        XCTAssertFalse(vm.isAuthenticated)
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 0)
        XCTAssertEqual(bridge.badgeHistory.last, 0)

        // 8. Stale lastRegisteredKey from previous staff user MUST NOT trigger DELETE /api/push/devices when CRM_BOD_VIEWER logs out
        _ = client.setBaseUrl(baseUrl)
        client.cookieStore.saveCookies([sessionCookie], for: cookieUrl)
        testDefaults.set("\(CrmInboxLocalReadStore.normalizeServerHost(baseUrl))|staff-01|\(tokenHexB)", forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        testDefaults.set("staff-01", forKey: PushNotificationContract.lastActorUserIdDefaultsKey)
        let bodPushManager = PushNotificationManager(
            httpClient: client,
            keychain: pushKeychain,
            userDefaults: testDefaults,
            systemBridge: bridge
        )
        let bodVm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: pushKeychain),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: remMgr,
            draftStoreDefaults: testDefaults,
            pushNotificationManager: bodPushManager
        )
        _ = client.setBaseUrl(baseUrl)
        bodVm.currentUser = MiniBiUser(id: "bod-99", username: "bod.99", fullName: "BOD 99")
        bodVm.isAuthenticated = true
        bodVm.crmAccessLoaded = true
        bodVm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmBodViewer], canOperateLeads: false, canManageCrm: false, canViewBodAnalytics: true)
        bodVm.syncPushNotificationRegistration(requestPermission: false)
        await bodPushManager.syncBadgeCountAsync(4)

        MockURLProtocol.resetRecordedUrls()
        await bodVm.performLogout()
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/push/devices") }.isEmpty,
            "CRM_BOD_VIEWER logout with stale lastRegisteredKey MUST make 0 calls to /api/push/devices"
        )
        XCTAssertNil(testDefaults.string(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey))
        XCTAssertNil(testDefaults.string(forKey: PushNotificationContract.lastActorUserIdDefaultsKey))
        XCTAssertEqual(bodPushManager.lastSyncedBadgeCount, 0)
        XCTAssertEqual(bridge.badgeHistory.last, 0)

        // 9. bootstrapSession() HTTP 401 wipes stale push keys & resets badge = 0 with 0 calls to /api/push/devices
        _ = client.setBaseUrl(baseUrl)
        client.cookieStore.saveCookies([sessionCookie], for: cookieUrl)
        testDefaults.set("\(CrmInboxLocalReadStore.normalizeServerHost(baseUrl))|staff-01|\(tokenHexB)", forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        testDefaults.set("staff-01", forKey: PushNotificationContract.lastActorUserIdDefaultsKey)
        let bootPushManager = PushNotificationManager(
            httpClient: client,
            keychain: pushKeychain,
            userDefaults: testDefaults,
            systemBridge: bridge
        )
        await bootPushManager.syncBadgeCountAsync(6)
        let bootVm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: pushKeychain),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: remMgr,
            draftStoreDefaults: testDefaults,
            pushNotificationManager: bootPushManager
        )
        _ = client.setBaseUrl(baseUrl)
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            if req.url?.path == "/api/auth/session" {
                return Self.makeJsonResponse(req, statusCode: 401, json: #"{"ok":false,"error":{"code":"UNAUTHENTICATED"}}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }
        await bootVm.bootstrapSession()
        XCTAssertFalse(bootVm.isAuthenticated)
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/push/devices") }.isEmpty,
            "bootstrapSession 401 MUST NOT call /api/push/devices"
        )
        XCTAssertNil(testDefaults.string(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey))
        XCTAssertNil(testDefaults.string(forKey: PushNotificationContract.lastActorUserIdDefaultsKey))
        XCTAssertEqual(bootPushManager.lastSyncedBadgeCount, 0)
        XCTAssertEqual(bridge.badgeHistory.last, 0)

        // 10. Partner closure (403 AUTH_LOGIN_MODE_MISMATCH) clears stale push keys & resets badge = 0 with 0 calls to /api/push/devices
        testDefaults.set("\(CrmInboxLocalReadStore.normalizeServerHost(baseUrl))|staff-01|\(tokenHexB)", forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey)
        testDefaults.set("staff-01", forKey: PushNotificationContract.lastActorUserIdDefaultsKey)
        await bootPushManager.syncBadgeCountAsync(4)
        MockURLProtocol.resetRecordedUrls()
        let closedPartner = bootVm.handlePartnerClosureForbiddenIfNeeded(httpStatus: 403, errorCode: "AUTH_LOGIN_MODE_MISMATCH")
        XCTAssertTrue(closedPartner)
        try await Task.sleep(nanoseconds: 25_000_000)
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/push/devices") }.isEmpty,
            "Partner closure MUST NOT call /api/push/devices"
        )
        XCTAssertNil(testDefaults.string(forKey: PushNotificationContract.lastRegisteredKeyDefaultsKey))
        XCTAssertNil(testDefaults.string(forKey: PushNotificationContract.lastActorUserIdDefaultsKey))
        XCTAssertEqual(bootPushManager.lastSyncedBadgeCount, 0)
        XCTAssertEqual(bridge.badgeHistory.last, 0)
    }

    @MainActor
    func testApnsPush_ServerReadSyncEndpointDedupeAndAppIconBadgeSync() async throws {
        let baseUrl = "https://push-read-\(UUID().uuidString.prefix(8).lowercased()).test"
        let conv1 = "aaaa1111-1111-4111-8111-111111111101"
        let conv2 = "aaaa2222-2222-4222-8222-222222222202"
        var conv1MsgAt = "2026-12-15T04:00:00.250Z"
        var readEndpointMode = "ok_unread_4"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let method = req.httpMethod ?? "GET"
            let path = req.url?.path ?? ""
            let query = req.url?.query ?? ""

            if path == "/api/bulletins" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"items":[],"unread_count":2,"has_more":false}}"#
                )
            }

            if path == "/api/crm/inbox/conversations" && method == "GET" {
                if query.contains("search=") {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"items":[],"pagination":{"page":1,"page_size":20,"total_count":0,"total_pages":1},"bucket_counts":{"my_assigned":2}}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "items": [
                          {
                            "conversation_id": "\(conv1)",
                            "channel_kind": "ZALO_OA",
                            "contact_full_name": "Nguyễn Thị Mai",
                            "has_phone": true,
                            "primary_phone": "0912345678",
                            "queue_state": "ASSIGNED",
                            "last_message_at": "\(conv1MsgAt)",
                            "unread_count": 2
                          },
                          {
                            "conversation_id": "\(conv2)",
                            "channel_kind": "FACEBOOK_PAGE",
                            "contact_full_name": "Trần Văn Hùng",
                            "has_phone": false,
                            "queue_state": "ASSIGNED",
                            "last_message_at": "2026-12-15T03:50:00Z",
                            "unread_count": 1
                          }
                        ],
                        "pagination": { "page": 1, "page_size": 20, "total_count": 2, "total_pages": 1 },
                        "bucket_counts": { "my_assigned": 2 }
                      }
                    }
                    """
                )
            }
            if path == "/api/crm/inbox/conversations/\(conv1)" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "conversation": {
                          "conversation_id": "\(conv1)",
                          "channel_kind": "ZALO_OA",
                          "has_phone": true,
                          "last_message_at": "\(conv1MsgAt)",
                          "unread_count": 2
                        },
                        "contact": { "contact_id": "cccc1111-1111-4111-8111-111111111101", "full_name": "Nguyễn Thị Mai" },
                        "cycle": { "care_cycle_id": "dddd1111-1111-4111-8111-111111111101", "queue_state": "ASSIGNED", "stage": "CONTACTING", "version": 1 },
                        "window": { "free_window_open": true },
                        "messages": [
                          {
                            "message_id": "m-1",
                            "conversation_id": "\(conv1)",
                            "sender_kind": "INBOUND_CUSTOMER",
                            "content_type": "TEXT",
                            "body_text": "Em muốn ứng tuyển",
                            "created_at": "\(conv1MsgAt)"
                          }
                        ],
                        "phone_masked": false
                      }
                    }
                    """
                )
            }
            if path == "/api/crm/inbox/conversations/\(conv1)/read" && method == "POST" {
                if readEndpointMode == "fail_500" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 500,
                        json: #"{"ok":false,"error":{"code":"INTERNAL_ERROR","message":"Lỗi tạm thời"}}"#
                    )
                }
                let authoritativeUnread = (readEndpointMode == "ok_unread_4") ? 4 : 1
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"conversation_id":"\#(conv1)","read_through_at":"\#(conv1MsgAt)","unread_count":\#(authoritativeUnread)}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let client = makeMockHttpClientForHost(baseUrl)
        let suiteName = "com.aistudio.minibi.push.read.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }
        let bridge = MockPushNotificationBridge()
        let pushManager = PushNotificationManager(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.read.\(UUID().uuidString)"),
            userDefaults: testDefaults,
            systemBridge: bridge
        )
        let remMgr = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "push.read.rem.\(UUID().uuidString)",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false
        )
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.read.repo.\(UUID().uuidString)")),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: remMgr,
            draftStoreDefaults: testDefaults,
            pushNotificationManager: pushManager
        )
        _ = client.setBaseUrl(baseUrl)
        vm.currentUser = MiniBiUser(id: "agent-read-1", username: "tvv.read", fullName: "TVV Read")
        vm.isAuthenticated = true
        vm.crmAccessLoaded = true
        vm.crmAccess = CrmAccessContext(canAccess: true, roles: [.crmAgent], canOperateLeads: true, canManageCrm: false)

        // 0. Opening app on Attendance tab (unloaded inbox) + loading bulletins MUST NOT overwrite APNs badge (5 -> stays 5!)
        await pushManager.syncBadgeCountAsync(5)
        vm.currentDestination = .attendance
        await vm.loadBulletins(category: .all, reset: true, notifyNewItems: false)
        XCTAssertEqual(vm.unreadBulletinCount, 2)
        XCTAssertEqual(remMgr.lastSyncedAppBadgeCount, 2, "Bulletin manager tracks bulletin unread separately")
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 5, "Loading bulletins on Attendance tab MUST NOT overwrite APNs CRM badge")
        XCTAssertEqual(bridge.badgeHistory.last, 5)

        // 1. Load unfiltered full page-1 conversations -> total effective unread = 2 + 1 = 3 -> badge synced to 3
        await vm.loadCrmInboxConversations(reset: true)
        XCTAssertEqual(vm.crmInboxEffectiveUnreadTotalCount, 3)
        XCTAssertEqual(vm.serverCrmUnreadBadgeCount, 3)
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 3)
        XCTAssertEqual(bridge.badgeHistory.last, 3)

        // 1b. Filtered/searched empty list MUST NOT reset App Icon Badge from 3 to 0
        vm.crmInboxQuery.search = "khong-ton-tai"
        await vm.loadCrmInboxConversations(reset: true)
        XCTAssertTrue(vm.crmInboxConversations.isEmpty)
        XCTAssertEqual(vm.serverCrmUnreadBadgeCount, 3, "Filtered inbox subset MUST NOT clobber authoritative CRM badge")
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 3)
        XCTAssertEqual(bridge.badgeHistory.last, 3)

        vm.crmInboxQuery.search = nil
        await vm.loadCrmInboxConversations(reset: true)
        XCTAssertEqual(vm.crmInboxConversations.count, 2)

        // 2. Open conv1 -> clears delivered notifications, posts POST .../read, and adopts authoritative result.unreadCount (4)
        await vm.selectCrmInboxConversation(conv1)
        XCTAssertEqual(vm.crmInboxEffectiveUnreadTotalCount, 1)
        XCTAssertEqual(vm.serverCrmUnreadBadgeCount, 4, "POST .../read authoritative unread_count MUST update serverCrmUnreadBadgeCount")
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 4)
        XCTAssertEqual(bridge.badgeHistory.last, 4)
        XCTAssertTrue(bridge.removedConversationIds.contains(conv1))

        let readReqs1 = Self.recordedRequests(forBaseUrl: baseUrl).filter {
            $0.method == "POST" && $0.url.hasSuffix("/api/crm/inbox/conversations/\(conv1)/read")
        }
        XCTAssertEqual(readReqs1.count, 1)
        let readReq1 = try XCTUnwrap(readReqs1.first)
        XCTAssertEqual(Self.headerValue(readReq1.headers, name: "Origin"), baseUrl)
        for forbidden in BackendHttpClient.forbiddenAuthorityHeaders {
            XCTAssertNil(Self.headerValue(readReq1.headers, name: forbidden))
        }
        let readBody1 = try XCTUnwrap(Self.parseJsonDictionary(readReq1.bodyString))
        XCTAssertEqual(readBody1["read_through_at"] as? String, "2026-12-15T04:00:00.250Z")

        // 3. Silent poll with unchanged timestamp does NOT spam duplicate POST .../read
        await vm.loadCrmInboxThread(conversationId: conv1, silent: true)
        let readReqsAfterSamePoll = Self.recordedRequests(forBaseUrl: baseUrl).filter {
            $0.method == "POST" && $0.url.hasSuffix("/api/crm/inbox/conversations/\(conv1)/read")
        }
        XCTAssertEqual(readReqsAfterSamePoll.count, 1)

        // 4. Newer message arrives -> transient 500 error MUST NOT commit watermark so subsequent poll retries and succeeds
        conv1MsgAt = "2026-12-15T04:05:10.000Z"
        readEndpointMode = "fail_500"
        await vm.loadCrmInboxThread(conversationId: conv1, silent: true)
        let readReqsAfter500 = Self.recordedRequests(forBaseUrl: baseUrl).filter {
            $0.method == "POST" && $0.url.hasSuffix("/api/crm/inbox/conversations/\(conv1)/read")
        }
        XCTAssertEqual(readReqsAfter500.count, 2)

        readEndpointMode = "ok_unread_1"
        await vm.loadCrmInboxThread(conversationId: conv1, silent: true)
        let readReqsAfterRetry = Self.recordedRequests(forBaseUrl: baseUrl).filter {
            $0.method == "POST" && $0.url.hasSuffix("/api/crm/inbox/conversations/\(conv1)/read")
        }
        XCTAssertEqual(readReqsAfterRetry.count, 3, "Failed 500 POST .../read MUST be retried on next reload")
        let readReqRetry = try XCTUnwrap(readReqsAfterRetry.last)
        let readBody2 = try XCTUnwrap(Self.parseJsonDictionary(readReqRetry.bodyString))
        XCTAssertEqual(readBody2["read_through_at"] as? String, "2026-12-15T04:05:10.000Z")
        XCTAssertEqual(vm.serverCrmUnreadBadgeCount, 1)
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 1)
        XCTAssertEqual(bridge.badgeHistory.last, 1)
    }

    @MainActor
    func testApnsPush_PayloadParsingCategoriesPreservingTaskRemindersForegroundSuppressionAndSilentSync() async throws {
        let convId = "bbbb1111-1111-4111-8111-111111111101"
        let cycleId = "bbbb2222-2222-4222-8222-222222222202"

        // 1. Parse crm_inbox_message (can_quick_reply = true)
        let msgUserInfo: [AnyHashable: Any] = [
            "aps": [
                "alert": [
                    "title": "Lê Minh Anh · Zalo OA",
                    "subtitle": "Dự án KCN VSIP",
                    "body": "Em muốn đăng ký đi làm tuần sau"
                ],
                "badge": 4,
                "sound": "default",
                "thread-id": convId,
                "category": "CRM_INBOX_REPLY"
            ],
            "event_type": "crm_inbox_message",
            "conversation_id": convId,
            "care_cycle_id": cycleId,
            "channel_kind": "ZALO_OA",
            "sender_name": "Lê Minh Anh",
            "sent_at": "2026-12-15T05:12:00Z",
            "unread_count": 4,
            "can_quick_reply": true,
            "server_host": "bi.hrpartner.vn",
            "future_extra_key": "ignored_forward_compat"
        ]
        let parsedMsg = try XCTUnwrap(CrmPushPayload.parse(userInfo: msgUserInfo))
        XCTAssertEqual(parsedMsg.eventType, .crmInboxMessage)
        XCTAssertEqual(parsedMsg.conversationId, convId)
        XCTAssertEqual(parsedMsg.careCycleId, cycleId)
        XCTAssertEqual(parsedMsg.channelKind, "ZALO_OA")
        XCTAssertEqual(parsedMsg.senderName, "Lê Minh Anh")
        XCTAssertEqual(parsedMsg.sentAt, "2026-12-15T05:12:00Z")
        XCTAssertEqual(parsedMsg.unreadCount, 4)
        XCTAssertTrue(parsedMsg.canQuickReply)
        XCTAssertEqual(parsedMsg.serverHost, "bi.hrpartner.vn")
        XCTAssertEqual(parsedMsg.category, "CRM_INBOX_REPLY")
        XCTAssertEqual(parsedMsg.alertTitle, "Lê Minh Anh · Zalo OA")
        XCTAssertEqual(parsedMsg.alertBody, "Em muốn đăng ký đi làm tuần sau")

        // 2. Parse crm_inbox_assigned (can_quick_reply = false, CRM_INBOX_VIEW)
        let assignedUserInfo: [AnyHashable: Any] = [
            "aps": [
                "alert": ["title": "Hội thoại mới được giao", "body": "Khách hàng cần tư vấn"],
                "badge": 5,
                "thread-id": convId,
                "category": "CRM_INBOX_VIEW"
            ],
            "event_type": "crm_inbox_assigned",
            "conversation_id": convId,
            "can_quick_reply": false
        ]
        let parsedAssigned = try XCTUnwrap(CrmPushPayload.parse(userInfo: assignedUserInfo))
        XCTAssertEqual(parsedAssigned.eventType, .crmInboxAssigned)
        XCTAssertFalse(parsedAssigned.canQuickReply)
        XCTAssertEqual(parsedAssigned.unreadCount, 5)

        // 3. Parse silent push crm_inbox_sync
        let syncUserInfo: [AnyHashable: Any] = [
            "aps": [
                "badge": 2,
                "content-available": 1
            ],
            "event_type": "crm_inbox_sync",
            "conversation_id": convId,
            "unread_count": 2
        ]
        let parsedSync = try XCTUnwrap(CrmPushPayload.parse(userInfo: syncUserInfo))
        XCTAssertEqual(parsedSync.eventType, .crmInboxSync)
        XCTAssertEqual(parsedSync.conversationId, convId)
        XCTAssertEqual(parsedSync.unreadCount, 2)
        XCTAssertTrue(parsedSync.isContentAvailable)

        // Non-CRM task reminder & bulletin payloads MUST return nil so TaskReminderManager / Bulletin flows stay intact
        XCTAssertNil(CrmPushPayload.parse(userInfo: ["reminder_id": "rem-1", "sound_id": "alarm"]))
        XCTAssertNil(CrmPushPayload.parse(userInfo: ["bulletin_id": "bul-1", "type": "HR_BULLETIN"]))

        // 4. Category registration merges CRM_INBOX_REPLY + CRM_INBOX_VIEW WITHOUT overwriting existing TaskReminder categories
        let existingReminderCat = UNNotificationCategory(
            identifier: "TASK_REMINDER_PRESERVED",
            actions: [],
            intentIdentifiers: [],
            options: []
        )
        let bridge = MockPushNotificationBridge()
        bridge.existingCategories = [existingReminderCat]

        let suiteName = "com.aistudio.minibi.push.cat.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let pushManager = PushNotificationManager(
            httpClient: makeMockHttpClient(),
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.cat.\(UUID().uuidString)"),
            userDefaults: testDefaults,
            systemBridge: bridge
        )
        pushManager.configure()
        XCTAssertTrue(bridge.registeredDelegate === pushManager)
        XCTAssertTrue(bridge.registeredCategories.contains(where: { $0.identifier == "TASK_REMINDER_PRESERVED" }))

        let replyCat = try XCTUnwrap(bridge.registeredCategories.first(where: { $0.identifier == "CRM_INBOX_REPLY" }))
        let textAction = try XCTUnwrap(replyCat.actions.first(where: { $0.identifier == "CRM_REPLY_ACTION" }) as? UNTextInputNotificationAction)
        XCTAssertEqual(textAction.title, "Trả lời")
        XCTAssertEqual(textAction.options, [.authenticationRequired])
        XCTAssertEqual(textAction.textInputButtonTitle, "Gửi")
        XCTAssertEqual(textAction.textInputPlaceholder, "Nhập tin nhắn trả lời...")
        let replyOpenAction = try XCTUnwrap(replyCat.actions.first(where: { $0.identifier == "CRM_OPEN_ACTION" }))
        XCTAssertEqual(replyOpenAction.title, "Mở hội thoại")
        XCTAssertEqual(replyOpenAction.options, [.foreground])

        let viewCat = try XCTUnwrap(bridge.registeredCategories.first(where: { $0.identifier == "CRM_INBOX_VIEW" }))
        XCTAssertEqual(viewCat.actions.map(\.identifier), ["CRM_OPEN_ACTION"])

        // 5. Foreground suppression when viewing the SAME conversation; banner shown for DIFFERENT conversation
        var activePushTriggered = false
        pushManager.onForegroundActiveConversationPush = { payload in
            if payload.conversationId == convId {
                activePushTriggered = true
            }
        }
        pushManager.setActiveForegroundState(isAppActive: true, conversationId: convId)
        let sameConvOptions = pushManager.resolveWillPresentOptions(userInfo: msgUserInfo)
        XCTAssertEqual(sameConvOptions, [], "Push for currently open foreground conversation MUST NOT overlap banner")
        try await Task.sleep(nanoseconds: 25_000_000)
        XCTAssertTrue(activePushTriggered)

        pushManager.setActiveForegroundState(isAppActive: true, conversationId: "99999999-1111-4111-8111-111111111199")
        let otherConvOptions = pushManager.resolveWillPresentOptions(userInfo: msgUserInfo)
        XCTAssertEqual(otherConvOptions, [.banner, .list, .sound, .badge])

        // Task reminder & bulletin forwarding through unified delegate still works 100%
        let reminderOptions = pushManager.resolveWillPresentOptions(userInfo: ["reminder_id": "rem-123"])
        XCTAssertEqual(reminderOptions, [.banner, .list, .sound, .badge])

        var openedBulletinId: String?
        let prevBulletinHandler = TaskReminderNotificationDelegate.shared.onOpenBulletinNotification
        defer { TaskReminderNotificationDelegate.shared.onOpenBulletinNotification = prevBulletinHandler }
        TaskReminderNotificationDelegate.shared.onOpenBulletinNotification = { id in
            openedBulletinId = id
        }
        _ = await pushManager.handleNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: ["bulletin_id": "bul-999", "type": "HR_BULLETIN"]
        )
        try await Task.sleep(nanoseconds: 25_000_000)
        XCTAssertEqual(openedBulletinId, "bul-999", "Unified delegate MUST preserve HRPartner Bulletin deep-link forwarding")

        // 6. Silent push crm_inbox_sync updates badge, removes delivered notifications, emits refresh, returns .newData
        var silentSyncReceivedConv: String?
        pushManager.onSilentSyncReceived = { payload in
            silentSyncReceivedConv = payload.conversationId
        }
        let fetchResult = await pushManager.handleRemoteNotification(userInfo: syncUserInfo)
        XCTAssertEqual(fetchResult, .newData)
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 2)
        XCTAssertEqual(bridge.badgeHistory.last, 2)
        XCTAssertTrue(bridge.removedConversationIds.contains(convId))
        XCTAssertEqual(silentSyncReceivedConv, convId)

        // 7. handleRemoteNotification for active foreground conversation routes to active callback (matching willPresent)
        var remoteActiveTriggered = false
        var remoteBgTriggered = false
        pushManager.onForegroundActiveConversationPush = { payload in
            if payload.conversationId == convId { remoteActiveTriggered = true }
        }
        pushManager.onForegroundBackgroundConversationPush = { _ in
            remoteBgTriggered = true
        }
        pushManager.setActiveForegroundState(isAppActive: true, conversationId: convId)
        let activeRemoteResult = await pushManager.handleRemoteNotification(userInfo: msgUserInfo)
        XCTAssertEqual(activeRemoteResult, .newData)
        XCTAssertTrue(remoteActiveTriggered)
        XCTAssertFalse(remoteBgTriggered)
    }

    @MainActor
    func testApnsPush_LockScreenQuickReplySuccessHeaderOnlyIdempotencyAndErrorFallback() async throws {
        let baseUrl = "https://push-qr-\(UUID().uuidString.prefix(8).lowercased()).test"
        let cookieUrl = try XCTUnwrap(URL(string: baseUrl))
        let convId = "cccc1111-1111-4111-8111-111111111101"
        var shouldFailSend = false

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let method = req.httpMethod ?? "GET"
            let path = req.url?.path ?? ""
            if path == "/api/crm/inbox/conversations/\(convId)/messages" && method == "POST" {
                if shouldFailSend {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 400,
                        json: #"{"ok":false,"error":{"code":"CRM_WINDOW_EXPIRED","message":"Đã hết cửa sổ chat"}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "message_id": "msg-qr-201",
                        "conversation_id": "\(convId)",
                        "sender_kind": "OUTBOUND_AGENT",
                        "content_type": "TEXT",
                        "delivery_status": "SENT",
                        "created_at": "2026-12-15T06:00:05.000Z"
                      }
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let client = makeMockHttpClientForHost(baseUrl)
        let sessionCookie = try XCTUnwrap(HTTPCookie(properties: [
            .domain: cookieUrl.host!,
            .path: "/",
            .name: "hrp_session",
            .value: "tok_qr_01",
            .secure: true
        ]))
        client.cookieStore.saveCookies([sessionCookie], for: cookieUrl)

        let suiteName = "com.aistudio.minibi.push.qr.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let bridge = MockPushNotificationBridge()
        bridge.artificialDelayNanoseconds = 15_000_000
        let pushManager = PushNotificationManager(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.qr.\(UUID().uuidString)"),
            userDefaults: testDefaults,
            systemBridge: bridge
        )
        // Wire an unbootstrapped MiniBiViewModel (simulating cold-launch background wake where isAuthenticated == false)
        let remMgr = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "push.qr.rem.\(UUID().uuidString)",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false
        )
        let coldVm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.qr.repo.\(UUID().uuidString)")),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: remMgr,
            draftStoreDefaults: testDefaults,
            pushNotificationManager: pushManager
        )
        _ = client.setBaseUrl(baseUrl)
        XCTAssertFalse(coldVm.isAuthenticated)

        pushManager.updateSessionContext(PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "agent-qr-01",
            isPartner: false,
            isBodViewer: false,
            crmAccessLoaded: true
        ))
        await pushManager.syncBadgeCountAsync(3)

        let pushUserInfo: [AnyHashable: Any] = [
            "aps": [
                "alert": ["title": "Khách hàng Zalo", "body": "Cho em hỏi lương ca đêm ạ"],
                "badge": 3,
                "thread-id": convId,
                "category": "CRM_INBOX_REPLY"
            ],
            "event_type": "crm_inbox_message",
            "conversation_id": convId,
            "sender_name": "Nguyễn Văn Bình",
            "sent_at": "2026-12-15T06:00:00.000Z",
            "unread_count": 3,
            "can_quick_reply": true,
            "server_host": CrmInboxLocalReadStore.normalizeServerHost(baseUrl)
        ]

        // 1. Whitespace-only quick reply is rejected with 0 HTTP calls
        let emptyOk = await pushManager.handleNotificationResponse(
            actionIdentifier: PushNotificationContract.actionCrmReply,
            userInfo: pushUserInfo,
            userText: "   \n\t  "
        )
        XCTAssertFalse(emptyOk)
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty)

        // 2. Valid Lock-Screen Quick Reply in cold-launch background:
        // - Sends POST .../messages with fresh Idempotency-Key header (0 idempotency_key in body, 0 forbidden headers)
        // - Awaits removeDeliveredNotifications + setAppIconBadgeCount BEFORE returning (even with 15ms async bridge delay!)
        // - Unbootstrapped ViewModel returns false -> badge decrements safely from 3 -> 2 (NEVER wiped to 0!)
        let prevRemoveCompleted = bridge.removeCompletedCount
        let prevBadgeCompleted = bridge.badgeSetCompletedCount
        let okReply = await pushManager.handleNotificationResponse(
            actionIdentifier: PushNotificationContract.actionCrmReply,
            userInfo: pushUserInfo,
            userText: "  Chào Bình, ca đêm lương 10-12tr nhé!  "
        )
        XCTAssertTrue(okReply)
        XCTAssertEqual(bridge.removeCompletedCount, prevRemoveCompleted + 1, "removeDeliveredNotifications MUST be awaited before completionHandler")
        XCTAssertEqual(bridge.badgeSetCompletedCount, prevBadgeCompleted + 1, "setAppIconBadgeCount MUST be awaited before completionHandler")
        let sendReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.method == "POST" && $0.url.hasSuffix("/messages") })
        )
        let idemHeader = try XCTUnwrap(Self.headerValue(sendReq.headers, name: "Idempotency-Key"))
        XCTAssertTrue(idemHeader.hasPrefix("crm_"))
        XCTAssertEqual(Self.headerValue(sendReq.headers, name: "Origin"), baseUrl)
        XCTAssertEqual(Self.headerValue(sendReq.headers, name: "Cookie"), "hrp_session=tok_qr_01")
        for forbidden in BackendHttpClient.forbiddenAuthorityHeaders {
            XCTAssertNil(Self.headerValue(sendReq.headers, name: forbidden))
        }
        let sendBody = try XCTUnwrap(Self.parseJsonDictionary(sendReq.bodyString))
        XCTAssertEqual(Set(sendBody.keys), ["body_text", "content_type"])
        XCTAssertEqual(sendBody["body_text"] as? String, "Chào Bình, ca đêm lương 10-12tr nhé!")
        XCTAssertEqual(sendBody["content_type"] as? String, "TEXT")
        XCTAssertNil(sendBody["idempotency_key"], "Idempotency-Key MUST NEVER appear inside JSON body")

        // Delivered notifications cleared, CrmInboxLocalReadStore watermark persisted, badge decremented safely to 2
        XCTAssertTrue(bridge.removedConversationIds.contains(convId))
        XCTAssertEqual(pushManager.lastSyncedBadgeCount, 2)
        XCTAssertEqual(bridge.badgeHistory.last, 2)

        let verifiedReadStore = CrmInboxLocalReadStore(
            serverHost: baseUrl,
            actorUserId: "agent-qr-01",
            userDefaults: testDefaults
        )
        let expectedEpoch = try XCTUnwrap(CrmInboxContract.parseIsoEpoch("2026-12-15T06:00:05.000Z"))
        let storedEpoch = try XCTUnwrap(verifiedReadStore.watermarkEpoch(for: convId))
        XCTAssertEqual(storedEpoch, expectedEpoch, accuracy: 0.001)

        // 3. Failed quick reply awaits posting clean local error notification tapping back to the conversation
        shouldFailSend = true
        let prevPostCompleted = bridge.postLocalCompletedCount
        let failReply = await pushManager.handleNotificationResponse(
            actionIdentifier: PushNotificationContract.actionCrmReply,
            userInfo: pushUserInfo,
            userText: "Tin nhắn bị hết cửa sổ"
        )
        XCTAssertFalse(failReply)
        XCTAssertEqual(bridge.postLocalCompletedCount, prevPostCompleted + 1, "postLocalNotification MUST be awaited before completionHandler")
        let errNotif = try XCTUnwrap(bridge.postedLocalNotifications.last)
        XCTAssertEqual(errNotif.body, "Không gửi được tin nhắn — chạm để mở hội thoại")
        XCTAssertEqual(errNotif.categoryIdentifier, "CRM_INBOX_VIEW")
        XCTAssertEqual(errNotif.threadIdentifier, convId)
        XCTAssertEqual(errNotif.userInfo["conversation_id"] as? String, convId)

        // 4. Host mismatch guard & CRM_BOD_VIEWER / Partner guard MUST block Quick Reply with 0 HTTP calls
        shouldFailSend = false
        MockURLProtocol.resetRecordedUrls()
        var wrongHostInfo = pushUserInfo
        wrongHostInfo["server_host"] = "bi.other-environment.invalid"
        let wrongHostOk = await pushManager.handleNotificationResponse(
            actionIdentifier: PushNotificationContract.actionCrmReply,
            userInfo: wrongHostInfo,
            userText: "Tin nhắn sai host"
        )
        XCTAssertFalse(wrongHostOk)
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty, "Mismatched payload.server_host MUST fire 0 HTTP calls")

        pushManager.updateSessionContext(PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "bod-qr-01",
            isPartner: false,
            isBodViewer: true,
            crmAccessLoaded: true
        ))
        let bodQuickReplyOk = await pushManager.handleNotificationResponse(
            actionIdentifier: PushNotificationContract.actionCrmReply,
            userInfo: pushUserInfo,
            userText: "BOD thử gửi"
        )
        XCTAssertFalse(bodQuickReplyOk)
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty, "CRM_BOD_VIEWER MUST fire 0 HTTP calls on Quick Reply")

        pushManager.updateSessionContext(PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "partner-qr-01",
            isPartner: true,
            isBodViewer: false,
            crmAccessLoaded: true
        ))
        let partnerQuickReplyOk = await pushManager.handleNotificationResponse(
            actionIdentifier: PushNotificationContract.actionCrmReply,
            userInfo: pushUserInfo,
            userText: "Partner thử gửi"
        )
        XCTAssertFalse(partnerQuickReplyOk)
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty, "isPartner MUST fire 0 HTTP calls on Quick Reply")
    }

    @MainActor
    func testApnsPush_DeepLinkColdStartQueueWarmStartAndBodGuard() async throws {
        let baseUrl = "https://push-dl-\(UUID().uuidString.prefix(8).lowercased()).test"
        let convCold = "dddd1111-1111-4111-8111-111111111101"
        let convWarm = "dddd2222-2222-4222-8222-222222222202"
        var accessRole = "CRM_AGENT"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/crm/access" {
                if accessRole == "CRM_BOD_VIEWER" {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: #"{"ok":true,"data":{"can_access":true,"roles":["CRM_BOD_VIEWER"],"can_operate_leads":false,"can_manage_crm":false,"can_view_bod_analytics":true}}"#
                    )
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"can_access":true,"roles":["CRM_AGENT"],"can_operate_leads":true,"can_manage_crm":false}}"#
                )
            }
            if path == "/api/crm/inbox/conversations" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"items":[],"pagination":{"page":1,"page_size":20,"total_count":0,"total_pages":1},"bucket_counts":{"my_assigned":1}}}"#
                )
            }
            if path == "/api/crm/inbox/conversations/\(convCold)" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "conversation": { "conversation_id": "\(convCold)", "channel_kind": "ZALO_OA", "last_message_at": "2026-12-15T07:00:00Z" },
                        "messages": [],
                        "window": { "free_window_open": true },
                        "phone_masked": false
                      }
                    }
                    """
                )
            }
            if path == "/api/crm/inbox/conversations/\(convWarm)" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "conversation": { "conversation_id": "\(convWarm)", "channel_kind": "FACEBOOK_PAGE", "last_message_at": "2026-12-15T07:05:00Z" },
                        "messages": [],
                        "window": { "free_window_open": true },
                        "phone_masked": false
                      }
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let client = makeMockHttpClientForHost(baseUrl)
        let suiteName = "com.aistudio.minibi.push.dl.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let bridge = MockPushNotificationBridge()
        let pushManager = PushNotificationManager(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.dl.\(UUID().uuidString)"),
            userDefaults: testDefaults,
            systemBridge: bridge
        )

        // 1. Cold-start tap arrives BEFORE MiniBiViewModel is even created / authenticated -> queued in pendingDeepLink
        let coldTapHandled = await pushManager.handleNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: [
                "event_type": "crm_inbox_message",
                "conversation_id": convCold
            ]
        )
        XCTAssertTrue(coldTapHandled)
        XCTAssertEqual(pushManager.pendingDeepLink?.conversationId, convCold)

        let remMgr = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "push.dl.rem.\(UUID().uuidString)",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false
        )
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(httpClient: client, keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.dl.repo.\(UUID().uuidString)")),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: remMgr,
            draftStoreDefaults: testDefaults,
            pushNotificationManager: pushManager
        )
        _ = client.setBaseUrl(baseUrl)
        XCTAssertEqual(vm.currentDestination, .attendance, "Before auth completes, cold-start deep-link stays queued")

        // User finishes auth + loadCrmAccess() -> automatically navigates to CRM -> Hộp thư -> convCold
        vm.currentUser = MiniBiUser(id: "agent-dl-1", username: "tvv.dl", fullName: "TVV DeepLink")
        vm.isAuthenticated = true
        await vm.loadCrmAccess()
        try await Task.sleep(nanoseconds: 80_000_000)

        XCTAssertNil(pushManager.pendingDeepLink, "Consumed cold-start deep-link MUST be cleared")
        XCTAssertEqual(bridge.requestAuthCallCount, 1, "Authenticated HRP staff MUST trigger push authorization + registerForRemoteNotifications")
        XCTAssertEqual(vm.currentDestination, .crm)
        XCTAssertEqual(vm.crmSelectedSubTab, .inbox)
        XCTAssertEqual(vm.crmInboxSelectedConversationId, convCold)
        XCTAssertEqual(vm.crmInboxActiveThread?.conversation?.conversationId, convCold)

        // 2. Warm-start CRM_OPEN_ACTION immediately switches to convWarm
        let warmTapHandled = await pushManager.handleNotificationResponse(
            actionIdentifier: PushNotificationContract.actionCrmOpen,
            userInfo: [
                "event_type": "crm_inbox_assigned",
                "conversation_id": convWarm
            ]
        )
        XCTAssertTrue(warmTapHandled)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(vm.currentDestination, .crm)
        XCTAssertEqual(vm.crmSelectedSubTab, .inbox)
        XCTAssertEqual(vm.crmInboxSelectedConversationId, convWarm)
        XCTAssertEqual(vm.crmInboxActiveThread?.conversation?.conversationId, convWarm)

        // 3. Cold-start tap for CRM_BOD_VIEWER is discarded with 0 calls to /api/crm/inbox/**
        await vm.performLogout()
        accessRole = "CRM_BOD_VIEWER"
        MockURLProtocol.resetRecordedUrls()
        _ = await pushManager.handleNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: [
                "event_type": "crm_inbox_message",
                "conversation_id": convCold
            ]
        )
        vm.currentUser = MiniBiUser(id: "bod-dl-1", username: "bod.dl", fullName: "BOD Viewer")
        vm.isAuthenticated = true
        await vm.loadCrmAccess()
        try await Task.sleep(nanoseconds: 60_000_000)
        XCTAssertNil(pushManager.pendingDeepLink)
        XCTAssertEqual(bridge.requestAuthCallCount, 1, "CRM_BOD_VIEWER MUST NOT trigger push authorization or registration")
        XCTAssertNil(vm.crmInboxSelectedConversationId)
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/api/crm/inbox") }.isEmpty,
            "CRM_BOD_VIEWER MUST make 0 calls to /api/crm/inbox/** even after tapping a stale notification"
        )
    }

    func testCrmAssignmentOrigin_PriorityOffboardingVendorPmParsingAndLabel() throws {
        XCTAssertEqual(CrmAssignmentOrigin.fromRaw("PRIORITY_OFFBOARDING_VENDOR_PM"), .priorityOffboardingVendorPm)
        XCTAssertEqual(CrmAssignmentOrigin.fromRaw("  priority_offboarding_vendor_pm \n"), .priorityOffboardingVendorPm)

        let expectedLabel = "Ưu tiên QLDA (NLĐ Vendor nghỉ)"
        XCTAssertEqual(CrmLabels.assignmentOriginLabel(.priorityOffboardingVendorPm), expectedLabel)
        XCTAssertEqual(CrmLabels.assignmentOriginLabel(raw: "PRIORITY_OFFBOARDING_VENDOR_PM"), expectedLabel)
        XCTAssertNotEqual(CrmLabels.assignmentOriginLabel(raw: "PRIORITY_OFFBOARDING_VENDOR_PM"), "Phân công chăm sóc")
        XCTAssertEqual(CrmAssignmentOrigin.priorityOffboardingVendorPm.labelVi, expectedLabel)
        XCTAssertEqual(HrpForbiddenCopyList.violations(in: CrmAssignmentOrigin.priorityOffboardingVendorPm.labelVi), [])

        let item = try XCTUnwrap(CrmContract.parseCareCycleItem([
            "care_cycle_id": "cc-vendor-pm-1",
            "contact_id": "ct-vendor-pm-1",
            "full_name": "Nguyễn Văn Vendor",
            "assignment_origin": "PRIORITY_OFFBOARDING_VENDOR_PM"
        ]))
        XCTAssertEqual(item.assignmentOrigin, .priorityOffboardingVendorPm)

        let detail = try XCTUnwrap(CrmContract.parseLeadDetail([
            "ok": true,
            "data": [
                "cycle": [
                    "care_cycle_id": "cc-vendor-pm-1",
                    "contact_id": "ct-vendor-pm-1",
                    "assignment_origin": "PRIORITY_OFFBOARDING_VENDOR_PM"
                ],
                "contact": [
                    "contact_id": "ct-vendor-pm-1",
                    "full_name": "Nguyễn Văn Vendor"
                ]
            ]
        ]))
        XCTAssertEqual(detail.cycle.assignmentOrigin, .priorityOffboardingVendorPm)
    }

    @MainActor
    func testSalaryAdvanceWorkerPicker_InitialQuickPickPaginationEmptyFallbackAndClear() async throws {
        let baseUrl = "https://sa-picker-\(UUID().uuidString.prefix(8).lowercased()).test"
        MockURLProtocol.resetRecordedUrls()
        defer {
            MockURLProtocol.requestHandler = nil
            MockURLProtocol.resetRecordedUrls()
        }

        let contextJson = """
        {
          "ok": true,
          "data": {
            "app_user_id": "pm-picker-01",
            "display_name": "QLDA Kiểm Thử",
            "authorization_date": "2026-12-18",
            "is_project_manager": true,
            "managed_projects": [
              {"project_id": "PRJ_01", "display_name": "Dự án 1", "active": true, "has_active_accountant": true},
              {"project_id": "PRJ_EMPTY", "display_name": "Dự án Trống", "active": true, "has_active_accountant": true}
            ]
          }
        }
        """

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let query = req.url?.query ?? ""
            if path == "/api/salary-advance/context" {
                return Self.makeJsonResponse(req, statusCode: 200, json: contextJson)
            }
            if path == "/api/salary-advance/requests" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"requests":[],"has_more":false,"next_cursor":null}}"#)
            }
            if path == "/api/salary-advance/projects/PRJ_01/workers" {
                if query.contains("cursor=c1") {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "data": {
                            "project_id": "PRJ_01",
                            "has_more": false,
                            "next_cursor": null,
                            "workers": [
                              {"worker_entry_id": "w-2", "employee_code": "hrp-2", "display_name": "Trần Văn Hai", "employment_status": "ON", "first_work_date": "2026-10-02", "provider_type": "hrp", "has_portrait": false, "is_eligible": true, "ineligible_reasons": [], "bank_transfer_eligible": false}
                            ]
                          }
                        }
                        """
                    )
                }
                if query.contains("search=khongco") {
                    return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"project_id":"PRJ_01","has_more":false,"next_cursor":null,"workers":[]}}"#)
                }
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "project_id": "PRJ_01",
                        "has_more": true,
                        "next_cursor": "c1",
                        "workers": [
                          {"worker_entry_id": "w-off", "employee_code": "hrp-off", "display_name": "NLĐ Nghỉ", "employment_status": "OFF", "first_work_date": "2026-09-01", "provider_type": "hrp", "has_portrait": true, "is_eligible": false, "ineligible_reasons": ["WORKER_STATUS_OFF"], "bank_transfer_eligible": false},
                          {"worker_entry_id": "w-1", "employee_code": "hrp-1", "display_name": "Nguyễn Văn Một", "employment_status": "ON", "first_work_date": "2026-10-01", "provider_type": "hrp", "has_portrait": true, "is_eligible": true, "ineligible_reasons": [], "bank_transfer_eligible": true}
                        ]
                      }
                    }
                    """
                )
            }
            if path == "/api/salary-advance/projects/PRJ_EMPTY/workers" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"project_id":"PRJ_EMPTY","has_more":false,"next_cursor":null,"workers":[]}}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "sa.picker", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "pm-picker-01", username: "pm.picker", fullName: "QLDA Kiểm Thử", permissions: ["entry_read"], allowedWorkerTabs: ["managed"])
        vm.isAuthenticated = true
        vm.salaryAdvanceContext = SalaryAdvanceActorContext(
            appUserId: "pm-picker-01",
            displayName: "QLDA Kiểm Thử",
            authorizationDate: "2026-12-18",
            isProjectManager: true,
            managedProjects: [
                SalaryAdvanceManagedProjectOption(projectId: "PRJ_01", displayName: "Dự án 1"),
                SalaryAdvanceManagedProjectOption(projectId: "PRJ_EMPTY", displayName: "Dự án Trống")
            ]
        )

        // 1. Opening sheet immediately loads initial quick-pick workers omitting search=
        await vm.openSalaryAdvanceSheet()
        XCTAssertEqual(vm.salaryAdvanceWorkers.map(\.workerEntryId), ["w-1"])
        XCTAssertTrue(vm.salaryAdvanceWorkersHasMore)
        let initialUrls = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/PRJ_01/workers") }
        XCTAssertEqual(initialUrls.count, 1)
        XCTAssertFalse(initialUrls[0].contains("search="))

        // 2. loadMore works with empty search
        await vm.loadMoreSalaryAdvanceWorkers()
        XCTAssertEqual(vm.salaryAdvanceWorkers.map(\.workerEntryId), ["w-1", "w-2"])
        XCTAssertFalse(vm.salaryAdvanceWorkersHasMore)
        let afterMoreUrls = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/PRJ_01/workers") }
        XCTAssertEqual(afterMoreUrls.count, 2)
        XCTAssertTrue(afterMoreUrls[1].contains("cursor=c1"))
        XCTAssertFalse(afterMoreUrls[1].contains("search="))

        // Verify portrait & bank fields are preserved on loaded workers for row display
        let w1 = try XCTUnwrap(vm.salaryAdvanceWorkers.first(where: { $0.workerEntryId == "w-1" }))
        let w2 = try XCTUnwrap(vm.salaryAdvanceWorkers.first(where: { $0.workerEntryId == "w-2" }))
        XCTAssertTrue(w1.hasPortrait)
        XCTAssertTrue(w1.bankTransferEligible)
        XCTAssertFalse(w2.hasPortrait)
        XCTAssertFalse(w2.bankTransferEligible)

        // 3. Switching to empty project fires strictly 1 request (no page_size=100 fallback when search is empty)
        MockURLProtocol.resetRecordedUrls()
        await vm.selectSalaryAdvanceProject("PRJ_EMPTY")
        XCTAssertTrue(vm.salaryAdvanceWorkers.isEmpty)
        let emptyProjectUrls = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/PRJ_EMPTY/workers") }
        XCTAssertEqual(emptyProjectUrls.count, 1, "Empty project with blank search must NOT fire accent-insensitive fallback")

        // 4. Refresh with empty search still reloads project workers
        MockURLProtocol.resetRecordedUrls()
        await vm.selectSalaryAdvanceProject("PRJ_01")
        MockURLProtocol.resetRecordedUrls()
        await vm.refreshSalaryAdvanceCreateTab()
        let refreshUrls = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/PRJ_01/workers") }
        XCTAssertEqual(refreshUrls.count, 1)
        XCTAssertFalse(refreshUrls[0].contains("search="))

        // 5. Non-empty empty-result search still triggers accent-insensitive fallback (2 calls), then clearing reloads page 1
        MockURLProtocol.resetRecordedUrls()
        await vm.loadSalaryAdvanceProjectWorkers(projectId: "PRJ_01", search: "khongco", cursor: nil, append: false)
        let searchUrls = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/PRJ_01/workers") }
        XCTAssertEqual(searchUrls.count, 2)
        XCTAssertTrue(searchUrls[0].contains("search=khongco"))
        XCTAssertTrue(searchUrls[1].contains("page_size=100"))
        XCTAssertTrue(vm.salaryAdvanceWorkers.isEmpty)

        MockURLProtocol.resetRecordedUrls()
        vm.salaryAdvanceWorkerSearch = "khongco"
        vm.updateSalaryAdvanceWorkerSearch("")
        let deadline = Date().addingTimeInterval(3.0)
        while Date() < deadline && (vm.salaryAdvanceWorkersLoading || vm.salaryAdvanceWorkers.map(\.workerEntryId) != ["w-1"]) {
            try await Task.sleep(nanoseconds: 30_000_000)
        }
        let clearUrls = Self.recordedUrls(forBaseUrl: baseUrl).filter { $0.contains("/PRJ_01/workers") }
        XCTAssertEqual(clearUrls.count, 1)
        XCTAssertFalse(clearUrls[0].contains("search="))
        XCTAssertEqual(vm.salaryAdvanceWorkers.map(\.workerEntryId), ["w-1"])
    }

    // MARK: - PR #132 (Borrowed CCCD) & PR #131 (Multi-photo Evidence Upload)

    private static func readTestRequestJson(_ request: URLRequest) -> [String: Any]? {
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

    private static func makeTinyJpegData() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16))
        let img = renderer.image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        return img.jpegData(compressionQuality: 0.8) ?? Data()
    }

    func testBorrowedCccdErrorCodeMappings() {
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_NAME_REQUIRED"],
            "Vui lòng nhập họ tên người cho mượn CCCD."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_CCCD_INVALID"],
            "Số CCCD người cho mượn phải gồm đúng 12 chữ số hợp lệ (giữ nguyên số 0 ở đầu)."
        )
    }

    func testSalaryAdvanceBorrowedIdParsingBadgesBankLabelAndSearch() throws {
        let workersJson = """
        {
          "ok": true,
          "data": {
            "project_id": "PRJ_01",
            "has_more": false,
            "workers": [
              {
                "worker_entry_id": "w-borrowed",
                "employee_code": "hrp-1226-000101",
                "display_name": "Trần Thị B",
                "employment_status": "ON",
                "first_work_date": "2026-12-01",
                "provider_type": "hrp",
                "has_portrait": true,
                "is_eligible": true,
                "ineligible_reasons": [],
                "bank_transfer_eligible": true,
                "is_borrowed_id": true,
                "borrowed_holder_full_name": "Nguyễn Văn A",
                "borrowed_holder_cccd_masked": "***8901",
                "bank_account": {
                  "has_bank_account": true,
                  "institution_name": "Vietcombank",
                  "account_number": "0123456789",
                  "account_holder_name": "NGUYEN VAN A"
                }
              },
              {
                "worker_entry_id": "w-normal",
                "employee_code": "hrp-1226-000102",
                "display_name": "Lê Văn C",
                "employment_status": "ON",
                "first_work_date": "2026-12-01",
                "provider_type": "hrp",
                "has_portrait": true,
                "is_eligible": true,
                "ineligible_reasons": [],
                "bank_transfer_eligible": true,
                "bank_account": {
                  "has_bank_account": true,
                  "institution_name": "MBBank",
                  "account_number": "999888777",
                  "account_holder_name": "LE VAN C",
                  "is_self_owned": true
                }
              }
            ]
          }
        }
        """
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(workersJson.utf8)) as? [String: Any])
        let page = SalaryAdvanceContract.parseProjectWorkersPage(root)
        XCTAssertEqual(page.workers.count, 2)

        let borrowed = page.workers[0]
        let normal = page.workers[1]

        XCTAssertTrue(borrowed.isBorrowedId)
        XCTAssertEqual(borrowed.borrowedHolderFullName, "Nguyễn Văn A")
        XCTAssertEqual(borrowed.borrowedHolderCccdMasked, "***8901")
        XCTAssertEqual(borrowed.bankAccount?.isSelfOwned, false)

        let badge = SalaryAdvanceContract.formatBorrowedIdBadge(borrowed)
        XCTAssertEqual(badge, "Mượn CCCD: Nguyễn Văn A (***8901)")
        XCTAssertEqual(
            SalaryAdvanceContract.formatBorrowedIdReminder(borrowed),
            "Mượn CCCD: Nguyễn Văn A (***8901) — cho phép CK qua STK người thân/chủ CCCD; QLDA cần tải kèm ảnh chứng minh mối quan hệ (tối đa 5 ảnh)"
        )
        XCTAssertEqual(
            SalaryAdvanceContract.formatBorrowedIdBadge(isBorrowedId: true, holderFullName: nil, holderCccdMasked: nil),
            "Mượn CCCD: Chủ CCCD"
        )
        XCTAssertNil(SalaryAdvanceContract.formatBorrowedIdBadge(normal))
        XCTAssertNil(SalaryAdvanceContract.formatBorrowedIdReminder(normal))

        let borrowedBankDesc = SalaryAdvanceContract.describeWorkerBankTransferEligibility(borrowed)
        XCTAssertTrue(borrowedBankDesc.canUseBankTransfer)
        XCTAssertFalse(borrowedBankDesc.isSelfOwned)
        XCTAssertEqual(borrowedBankDesc.statusLabel, "Hợp lệ (Mượn CCCD · STK người thân/chủ CCCD)")
        XCTAssertEqual(borrowedBankDesc.pickerStatusLabel, "Hợp lệ CK (Mượn CCCD)")
        XCTAssertFalse(borrowedBankDesc.statusLabel.localizedCaseInsensitiveContains("chính chủ"))
        XCTAssertFalse(borrowedBankDesc.pickerStatusLabel.localizedCaseInsensitiveContains("chính chủ"))

        let normalBankDesc = SalaryAdvanceContract.describeWorkerBankTransferEligibility(normal)
        XCTAssertTrue(normalBankDesc.canUseBankTransfer)
        XCTAssertTrue(normalBankDesc.isSelfOwned)
        XCTAssertEqual(normalBankDesc.statusLabel, "Đủ điều kiện chuyển khoản chính chủ")
        XCTAssertEqual(normalBankDesc.pickerStatusLabel, "Có TK chính chủ")

        // Search filter: holder name (normalized), 4-digit suffix, and full 12-digit borrowed CCCD
        XCTAssertTrue(SalaryAdvanceContract.matchesWorkerSearchQuery(worker: borrowed, query: "nguyen van a"))
        XCTAssertTrue(SalaryAdvanceContract.matchesWorkerSearchQuery(worker: borrowed, query: "8901"))
        XCTAssertTrue(SalaryAdvanceContract.matchesWorkerSearchQuery(worker: borrowed, query: "012345678901"))
        XCTAssertFalse(SalaryAdvanceContract.matchesWorkerSearchQuery(worker: borrowed, query: "012345679999"))

        // Request summary parsing
        let reqJson: [String: Any] = [
            "request_id": "req-b-1",
            "project_id": "PRJ_01",
            "worker_entry_id": "w-borrowed",
            "worker_display_name": "Trần Thị B",
            "requested_amount_vnd": "1000000",
            "payment_method": "BANK_TRANSFER",
            "is_borrowed_id": true,
            "borrowed_holder_full_name": "Nguyễn Văn A",
            "borrowed_holder_cccd_masked": "***8901"
        ]
        let reqSummary = SalaryAdvanceContract.parseRequestSummary(reqJson)
        XCTAssertTrue(reqSummary.isBorrowedId)
        XCTAssertEqual(reqSummary.borrowedHolderFullName, "Nguyễn Văn A")
        XCTAssertEqual(reqSummary.borrowedHolderCccdMasked, "***8901")
    }

    @MainActor
    func testSalaryAdvanceMultiPhotoEvidenceSequentialUploadAdvancesVersion() async throws {
        XCTAssertEqual(SalaryAdvanceContract.evidenceMaxPhotosPerBatch, 5)

        let baseUrl = "https://sa-multi-ev.test"
        let lock = NSLock()
        var reserveVersions: [Int] = []
        var finalizeVersions: [Int] = []
        var putCount = 0

        MockURLProtocol.requestHandler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            let path = req.url?.path ?? ""

            if path == "/api/salary-advance/requests/req-1/evidence/reserve" {
                let body = Self.readTestRequestJson(req)
                let ev = (body?["expected_version"] as? Int) ?? -1
                lock.lock()
                reserveVersions.append(ev)
                let idx = reserveVersions.count
                lock.unlock()
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {"ok":true,"data":{"upload_id":"up-\(idx)","upload":{"url":"https://r2-mock.test/obj-\(idx)","required_headers":{}}}}
                    """
                )
            }
            if urlStr.hasPrefix("https://r2-mock.test/") && req.httpMethod == "PUT" {
                lock.lock()
                putCount += 1
                lock.unlock()
                return Self.makeJsonResponse(req, statusCode: 200, json: "{}")
            }
            if path.contains("/api/salary-advance/requests/req-1/evidence/up-") && path.hasSuffix("/finalize") {
                let body = Self.readTestRequestJson(req)
                let ev = (body?["expected_version"] as? Int) ?? -1
                lock.lock()
                finalizeVersions.append(ev)
                let nextVer = ev + 1
                let evVer = finalizeVersions.count
                lock.unlock()
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "request": {
                          "request_id": "req-1",
                          "project_id": "PRJ_01",
                          "worker_entry_id": "w-1",
                          "worker_display_name": "Trần Thị B",
                          "requested_amount_vnd": "1000000",
                          "payment_method": "BANK_TRANSFER",
                          "is_borrowed_id": true,
                          "borrowed_holder_full_name": "Nguyễn Văn A",
                          "borrowed_holder_cccd_masked": "***8901",
                          "request_state": "OPEN",
                          "evidence_review_state": "PENDING_REVIEW",
                          "version": \(nextVer),
                          "allowed_actions": { "can_upload_evidence": true }
                        },
                        "evidence_versions": [
                          { "evidence_version": \(evVer), "event_id": "e-\(evVer)", "mime_type": "image/jpeg", "size_bytes": 1200, "checksum_sha256": "abc" }
                        ],
                        "events": []
                      }
                    }
                    """
                )
            }
            if path == "/api/salary-advance/requests" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"requests":[],"has_more":false}}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "sa.multiev", baseUrl: baseUrl)
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.salaryAdvanceActiveDetail = SalaryAdvanceContract.parseRequestDetail([
            "request": [
                "request_id": "req-1",
                "project_id": "PRJ_01",
                "worker_entry_id": "w-1",
                "worker_display_name": "Trần Thị B",
                "requested_amount_vnd": "1000000",
                "payment_method": "BANK_TRANSFER",
                "is_borrowed_id": true,
                "borrowed_holder_full_name": "Nguyễn Văn A",
                "borrowed_holder_cccd_masked": "***8901",
                "request_state": "OPEN",
                "evidence_review_state": "NOT_UPLOADED",
                "version": 2,
                "allowed_actions": ["can_upload_evidence": true]
            ],
            "events": [],
            "evidence_versions": []
        ])

        let imgData = Self.makeTinyJpegData()
        XCTAssertFalse(imgData.isEmpty)
        let sixPhotos: [(data: Data, fileName: String)] = (1...6).map { (data: imgData, fileName: "p\($0).jpg") }

        await vm.uploadSalaryAdvanceEvidenceBatch(sixPhotos)

        XCTAssertEqual(reserveVersions, [2, 3, 4, 5, 6], "Must cap at 5 photos and advance expected_version sequentially")
        XCTAssertEqual(finalizeVersions, [2, 3, 4, 5, 6])
        XCTAssertEqual(putCount, 5)
        XCTAssertEqual(vm.salaryAdvanceActiveDetail?.request.version, 7)
        XCTAssertFalse(vm.salaryAdvanceEvidenceUploading)
        XCTAssertNil(vm.salaryAdvanceEvidenceUploadProgress)
        XCTAssertNil(vm.salaryAdvanceEvidenceError)
    }

    @MainActor
    func testDirectEntryBorrowedCccdDirectoryFilterAndParsers() async throws {
        let baseUrl = "https://de-borrowed-dir.test"
        MockURLProtocol.requestHandler = { req in
            return Self.makeJsonResponse(
                req,
                statusCode: 200,
                json: """
                {
                  "ok": true,
                  "items": [
                    {
                      "entry_id": "e-1",
                      "employee_code": "hrp-1226-000201",
                      "display_name": "Trần Thị B",
                      "national_id": null,
                      "is_borrowed_id": true,
                      "borrowed_holder_full_name": "Nguyễn Văn A",
                      "borrowed_holder_cccd_masked": "***8901"
                    }
                  ],
                  "summary": { "total_workers": 1 }
                }
                """
            )
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "de.borrowed", baseUrl: baseUrl)
        defer { ctx.cleanup() }

        let resTrue = await ctx.repository.fetchWorkers(scope: "all", borrowedIdOnly: true)
        if case .success(let data, _) = resTrue {
            XCTAssertEqual(data.items.count, 1)
            XCTAssertTrue(data.items[0].isBorrowedId)
            XCTAssertEqual(data.items[0].borrowedHolderFullName, "Nguyễn Văn A")
            XCTAssertEqual(data.items[0].borrowedHolderCccdMasked, "***8901")
            XCTAssertEqual(data.items[0].soCccd, "")
            XCTAssertEqual(data.items[0].borrowedIdBadgeText, "Mượn CCCD: Nguyễn Văn A (***8901)")
        } else {
            XCTFail("Expected fetchWorkers(borrowedIdOnly: true) success")
        }
        let urlsAfterTrue = Self.recordedUrls(forBaseUrl: baseUrl)
        XCTAssertTrue(urlsAfterTrue.last?.contains("borrowed_id_only=true") == true)

        MockURLProtocol.resetRecordedUrls()
        _ = await ctx.repository.fetchWorkers(scope: "all", borrowedIdOnly: false)
        let urlsAfterFalse = Self.recordedUrls(forBaseUrl: baseUrl)
        XCTAssertFalse(urlsAfterFalse.last?.contains("borrowed_id_only") == true)

        // Entry detail parser with null national_id + full borrowedHolderCccd
        let detail = DirectEntryService.parseWorkerEntryDetail([
            "entry": [
                "entry_id": "e-1",
                "employee_code": "hrp-1226-000201",
                "version": 3,
                "is_borrowed_id": true,
                "borrowed_holder_full_name": "Nguyễn Văn A",
                "borrowed_holder_cccd_masked": "***8901",
                "borrowed_holder_cccd": "012345678901",
                "worker_details": [
                    "display_name": "Trần Thị B",
                    "national_id": NSNull()
                ]
            ]
        ])
        XCTAssertNil(detail.nationalId)
        XCTAssertTrue(detail.isBorrowedId)
        XCTAssertEqual(detail.borrowedHolderFullName, "Nguyễn Văn A")
        XCTAssertEqual(detail.borrowedHolderCccdMasked, "***8901")
        XCTAssertEqual(detail.borrowedHolderCccd, "012345678901")

        // Episode summary & Attach result parsers
        let ep = DirectEntryService.parseWorkerProfileEpisodeSummary([
            "entry_id": "e-1",
            "project_id": "p-1",
            "is_borrowed_id": true,
            "borrowed_holder_full_name": "Nguyễn Văn A",
            "borrowed_holder_cccd_masked": "***8901"
        ])
        XCTAssertTrue(ep.isBorrowedId)
        XCTAssertEqual(ep.borrowedIdBadgeText, "Mượn CCCD: Nguyễn Văn A (***8901)")

        let attach = DirectEntryService.parseWorkerProfileAttachResult([
            "outcome": "CREATED",
            "created": true,
            "worker_id": "w-1",
            "worker_code": "NLD-1",
            "is_borrowed_id": true,
            "borrowed_holder_full_name": "Nguyễn Văn A",
            "borrowed_holder_cccd_masked": "***8901"
        ])
        XCTAssertTrue(attach.isBorrowedId)
        XCTAssertEqual(attach.borrowedIdBadgeText, "Mượn CCCD: Nguyễn Văn A (***8901)")
    }

    func testDirectEntryStep1AllowWithoutNationalIdAndStep2AndLegacyFullProfile() async throws {
        let baseUrl = "https://de-borrowed-intake.test"
        var capturedBodies: [[String: Any]] = []
        MockURLProtocol.requestHandler = { req in
            if let body = Self.readTestRequestJson(req) {
                capturedBodies.append(body)
            }
            if req.url?.path == "/api/direct-entry/worker-profiles" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: #"{"outcome":"CREATED","created":true,"profile":{"worker_id":"w-new","worker_code":"NLD-99","display_name":"Trần Thị B","version":1}}"#
                )
            }
            return Self.makeJsonResponse(
                req,
                statusCode: 201,
                json: #"{"outcome":"CREATED","created":true,"worker_id":"w-new","worker_code":"NLD-99","entry_id":"e-new","is_borrowed_id":true,"borrowed_holder_full_name":"Nguyễn Văn A","borrowed_holder_cccd_masked":"***8901"}"#
            )
        }

        let client = makeMockHttpClientForHost(baseUrl)
        let service = DirectEntryService(httpClient: client)

        // Step 1: allowWithoutNationalId == false with nil nationalId fails locally
        let failCreate = await service.createWorkerProfile(
            nationalId: nil,
            displayName: "Trần Thị B",
            allowWithoutNationalId: false,
            idempotencyKey: UUID().uuidString.lowercased()
        )
        if case .failure(_, _, let code, _) = failCreate {
            XCTAssertEqual(code, "WORKER_NATIONAL_ID_INVALID")
        } else {
            XCTFail("Expected failure when allowWithoutNationalId is false and nationalId is nil")
        }

        // Step 1: allowWithoutNationalId == true sends allow_without_national_id: true & national_id: null
        let okCreate = await service.createWorkerProfile(
            nationalId: nil,
            displayName: "Trần Thị B",
            allowWithoutNationalId: true,
            idempotencyKey: UUID().uuidString.lowercased()
        )
        guard case .success = okCreate else {
            return XCTFail("Expected Step 1 create success with allowWithoutNationalId=true")
        }
        XCTAssertEqual(capturedBodies.last?["allow_without_national_id"] as? Bool, true)
        XCTAssertTrue(capturedBodies.last?["national_id"] is NSNull)

        // Step 2: validation failures
        let badNameAttach = await service.attachWorkerProfileToProject(
            workerId: "w-new",
            projectId: "p-1",
            firstWorkDate: "2026-12-20",
            recruiterId: "r-1",
            laborType: "TEMPORARY",
            isBorrowedId: true,
            borrowedHolderFullName: "   ",
            borrowedHolderCccd: "012345678901",
            idempotencyKey: UUID().uuidString.lowercased()
        )
        if case .failure(_, _, let code, _) = badNameAttach {
            XCTAssertEqual(code, "BORROWED_HOLDER_NAME_REQUIRED")
        } else {
            XCTFail("Expected BORROWED_HOLDER_NAME_REQUIRED")
        }

        let badCccdAttach = await service.attachWorkerProfileToProject(
            workerId: "w-new",
            projectId: "p-1",
            firstWorkDate: "2026-12-20",
            recruiterId: "r-1",
            laborType: "TEMPORARY",
            isBorrowedId: true,
            borrowedHolderFullName: "Nguyễn Văn A",
            borrowedHolderCccd: "000000000000",
            idempotencyKey: UUID().uuidString.lowercased()
        )
        if case .failure(_, _, let code, _) = badCccdAttach {
            XCTAssertEqual(code, "BORROWED_HOLDER_CCCD_INVALID")
        } else {
            XCTFail("Expected BORROWED_HOLDER_CCCD_INVALID")
        }

        // Step 2: isBorrowedId == true emits all 3 keys
        let okAttach = await service.attachWorkerProfileToProject(
            workerId: "w-new",
            projectId: "p-1",
            firstWorkDate: "2026-12-20",
            recruiterId: "r-1",
            laborType: "TEMPORARY",
            isBorrowedId: true,
            borrowedHolderFullName: "  Nguyễn   Văn A  ",
            borrowedHolderCccd: "012345678901",
            idempotencyKey: UUID().uuidString.lowercased()
        )
        guard case .success(let attachResult, _) = okAttach else {
            return XCTFail("Expected attach success")
        }
        XCTAssertTrue(attachResult.isBorrowedId)
        XCTAssertEqual(capturedBodies.last?["is_borrowed_id"] as? Bool, true)
        XCTAssertEqual(capturedBodies.last?["borrowed_holder_full_name"] as? String, "Nguyễn Văn A")
        XCTAssertEqual(capturedBodies.last?["borrowed_holder_cccd"] as? String, "012345678901")

        // Step 2: isBorrowedId == false omits all 3 keys
        _ = await service.attachWorkerProfileToProject(
            workerId: "w-new",
            projectId: "p-1",
            firstWorkDate: "2026-12-20",
            recruiterId: "r-1",
            laborType: "TEMPORARY",
            isBorrowedId: false,
            idempotencyKey: UUID().uuidString.lowercased()
        )
        XCTAssertNil(capturedBodies.last?["is_borrowed_id"])
        XCTAssertNil(capturedBodies.last?["borrowed_holder_full_name"])
        XCTAssertNil(capturedBodies.last?["borrowed_holder_cccd"])

        // Legacy full-profile payload & draft validation
        let borrowedDraft = NewWorkerEntryDraft(
            projectId: "p-1",
            hoTen: "Trần Thị B",
            soCccd: "",
            duAn: "Dự án 1",
            recruiterId: "r-1",
            nguoiTuyen: "Recruiter 1",
            allowWithoutNationalId: true,
            isBorrowedId: true,
            borrowedHolderFullName: "Nguyễn Văn A",
            borrowedHolderCccd: "012345678901"
        )
        XCTAssertNil(borrowedDraft.validateIntakeError(isLegacyMode: false))
        XCTAssertNil(borrowedDraft.validateIntakeError(isLegacyMode: true))
        let legacyBorrowedPayload = service.buildFullProfileEntryPayload(borrowedDraft)
        XCTAssertEqual(legacyBorrowedPayload["is_borrowed_id"] as? Bool, true)
        XCTAssertEqual(legacyBorrowedPayload["borrowed_holder_full_name"] as? String, "Nguyễn Văn A")
        XCTAssertEqual(legacyBorrowedPayload["borrowed_holder_cccd"] as? String, "012345678901")
        let legacyWorkerObj = legacyBorrowedPayload["worker"] as? [String: Any]
        let legacyNidObj = legacyWorkerObj?["national_id"] as? [String: Any]
        XCTAssertEqual(legacyNidObj?["state"] as? String, "omitted")

        let normalDraft = NewWorkerEntryDraft(projectId: "p-1", hoTen: "Lê Văn C", soCccd: "001200012345", duAn: "Dự án 1", recruiterId: "r-1")
        let legacyNormalPayload = service.buildFullProfileEntryPayload(normalDraft)
        XCTAssertNil(legacyNormalPayload["is_borrowed_id"])
        XCTAssertNil(legacyNormalPayload["borrowed_holder_full_name"])
        XCTAssertNil(legacyNormalPayload["borrowed_holder_cccd"])
    }

    func testDirectEditBorrowedCccdValidationPatchAndOptimisticApply() {
        let baseNormal = WorkerEntryDetail(
            entryId: "e-1",
            version: 1,
            projectId: "p-1",
            projectDisplay: "Dự án 1",
            firstWorkDate: "2026-12-01",
            employeeCode: "hrp-1226-000100",
            recruiterId: "11111111-1111-1111-1111-111111111111",
            recruiterDisplay: "Tuyển 1",
            laborType: "TEMPORARY",
            displayName: "Trần Thị B"
        )

        var form = DirectEntryService.buildDirectEditFormInput(from: baseNormal)
        XCTAssertFalse(form.isBorrowedId)
        XCTAssertTrue(DirectEntryService.buildDirectEditPatch(baseline: baseNormal, input: form).isEmpty)

        // Toggle false -> true with missing name and invalid CCCD
        form.isBorrowedId = true
        form.borrowedHolderFullName = ""
        form.borrowedHolderCccd = "000000000000"
        let errs = DirectEntryService.validateDirectEditFormFields(baseline: baseNormal, input: form)
        XCTAssertEqual(errs["borrowed_holder_full_name"], "Vui lòng nhập họ tên người cho mượn CCCD.")
        XCTAssertEqual(errs["borrowed_holder_cccd"], "Số CCCD người cho mượn phải gồm đúng 12 chữ số hợp lệ (giữ nguyên số 0 ở đầu).")

        // Valid false -> true patch
        form.borrowedHolderFullName = "Nguyễn Văn A"
        form.borrowedHolderCccd = "012345678901"
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: baseNormal, input: form).isEmpty)
        let enablePatch = DirectEntryService.buildDirectEditPatch(baseline: baseNormal, input: form)
        XCTAssertEqual(enablePatch["is_borrowed_id"] as? Bool, true)
        XCTAssertEqual(enablePatch["borrowed_holder_full_name"] as? String, "Nguyễn Văn A")
        XCTAssertEqual(enablePatch["borrowed_holder_cccd"] as? String, "012345678901")

        let optimisticEnabled = DirectEntryService.applyPrivilegedEditPatchToDetail(baseNormal, patch: enablePatch, newVersion: 2)
        XCTAssertTrue(optimisticEnabled.isBorrowedId)
        XCTAssertEqual(optimisticEnabled.borrowedHolderFullName, "Nguyễn Văn A")
        XCTAssertEqual(optimisticEnabled.borrowedHolderCccd, "012345678901")
        XCTAssertEqual(optimisticEnabled.borrowedHolderCccdMasked, "***8901")
        XCTAssertEqual(optimisticEnabled.version, 2)

        // Toggle true -> false emits explicit nulls
        var disableForm = DirectEntryService.buildDirectEditFormInput(from: optimisticEnabled)
        disableForm.isBorrowedId = false
        let disablePatch = DirectEntryService.buildDirectEditPatch(baseline: optimisticEnabled, input: disableForm)
        XCTAssertEqual(disablePatch["is_borrowed_id"] as? Bool, false)
        XCTAssertTrue(disablePatch["borrowed_holder_full_name"] is NSNull)
        XCTAssertTrue(disablePatch["borrowed_holder_cccd"] is NSNull)

        let optimisticDisabled = DirectEntryService.applyPrivilegedEditPatchToDetail(optimisticEnabled, patch: disablePatch, newVersion: 3)
        XCTAssertFalse(optimisticDisabled.isBorrowedId)
        XCTAssertNil(optimisticDisabled.borrowedHolderFullName)
        XCTAssertNil(optimisticDisabled.borrowedHolderCccd)
        XCTAssertNil(optimisticDisabled.borrowedHolderCccdMasked)

        // Non-PII baseline (masked only, full CCCD nil): editing holder name omits borrowed_holder_cccd (never null)
        let maskedBase = WorkerEntryDetail(
            entryId: "e-2",
            version: 1,
            projectId: "p-1",
            firstWorkDate: "2026-12-01",
            employeeCode: "hrp-1226-000102",
            recruiterId: "11111111-1111-1111-1111-111111111111",
            displayName: "Trần Thị B",
            isBorrowedId: true,
            borrowedHolderFullName: "Nguyễn Văn A",
            borrowedHolderCccdMasked: "***8901",
            borrowedHolderCccd: nil
        )
        var renameForm = DirectEntryService.buildDirectEditFormInput(from: maskedBase)
        renameForm.borrowedHolderFullName = "Nguyễn Văn A2"
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: maskedBase, input: renameForm).isEmpty)
        let renamePatch = DirectEntryService.buildDirectEditPatch(baseline: maskedBase, input: renameForm)
        XCTAssertEqual(renamePatch["is_borrowed_id"] as? Bool, true)
        XCTAssertEqual(renamePatch["borrowed_holder_full_name"] as? String, "Nguyễn Văn A2")
        XCTAssertNil(renamePatch["borrowed_holder_cccd"])
    }
}
