import XCTest
import UIKit
import CoreImage
import PDFKit
import UserNotifications
@testable import HRPBI

extension HRPBTests {

    @MainActor
    func testCrossProjectWorkerIntakePiiRedactedAndEditBlocked() async throws {
        let expectedAccessDeniedMessage = "Hồ sơ gốc này thuộc dự án khác nên bạn chưa thể xem chi tiết hoặc chỉnh sửa thông tin cá nhân tại bước này. Hãy gắn người lao động vào dự án trước rồi cập nhật sau nếu cần."
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["WORKER_PROFILE_ACCESS_DENIED"],
            expectedAccessDeniedMessage
        )

        // 1. Codable (JSONDecoder / JSONEncoder) & DirectEntryService dictionary parsers for pii_redacted = true / false / omitted
        let codableTrueJson = #"{"workerId":"w-1","workerCode":"NLD-01","displayName":"Nguyễn Văn A","pii_redacted":true}"#
        let codableFalseJson = #"{"workerId":"w-2","workerCode":"NLD-02","displayName":"Nguyễn Văn B","pii_redacted":false}"#
        let codableOmittedJson = #"{"workerId":"w-3","workerCode":"NLD-03","displayName":"Nguyễn Văn C"}"#

        let decodedTrue = try JSONDecoder().decode(WorkerProfileSummary.self, from: Data(codableTrueJson.utf8))
        let decodedFalse = try JSONDecoder().decode(WorkerProfileSummary.self, from: Data(codableFalseJson.utf8))
        let decodedOmitted = try JSONDecoder().decode(WorkerProfileSummary.self, from: Data(codableOmittedJson.utf8))
        XCTAssertTrue(decodedTrue.piiRedacted)
        XCTAssertFalse(decodedFalse.piiRedacted)
        XCTAssertFalse(decodedOmitted.piiRedacted)

        let reencodedData = try JSONEncoder().encode(decodedTrue)
        let reencodedJson = try XCTUnwrap(String(data: reencodedData, encoding: .utf8))
        XCTAssertTrue(reencodedJson.contains("\"pii_redacted\":true"))
        let roundTripped = try JSONDecoder().decode(WorkerProfileSummary.self, from: reencodedData)
        XCTAssertEqual(roundTripped, decodedTrue)
        XCTAssertTrue(roundTripped.piiRedacted)

        let parsedSummaryTrue = DirectEntryService.parseWorkerProfileSummary([
            "worker_id": "w-1",
            "display_name": "Nguyễn Văn A",
            "pii_redacted": true,
            "allowed_actions": ["can_intake_edit": false, "can_attach_project": true]
        ])
        let parsedSummaryFalse = DirectEntryService.parseWorkerProfileSummary([
            "worker_id": "w-2",
            "display_name": "Nguyễn Văn B",
            "pii_redacted": false,
            "allowed_actions": ["can_intake_edit": true, "can_attach_project": true]
        ])
        let parsedSummaryOmitted = DirectEntryService.parseWorkerProfileSummary([
            "worker_id": "w-3",
            "display_name": "Nguyễn Văn C"
        ])
        XCTAssertTrue(parsedSummaryTrue.piiRedacted)
        XCTAssertFalse(parsedSummaryTrue.allowedActions.canIntakeEdit)
        XCTAssertTrue(parsedSummaryTrue.allowedActions.canAttachProject)
        XCTAssertFalse(parsedSummaryFalse.piiRedacted)
        XCTAssertTrue(parsedSummaryFalse.allowedActions.canIntakeEdit)
        XCTAssertFalse(parsedSummaryOmitted.piiRedacted)

        let parsedDetailTrue = DirectEntryService.parseWorkerProfileDetail([
            "profile": ["worker_id": "w-1", "pii_redacted": true]
        ])
        let parsedDetailFalse = DirectEntryService.parseWorkerProfileDetail([
            "profile": ["worker_id": "w-2", "pii_redacted": false]
        ])
        let parsedDetailOmitted = DirectEntryService.parseWorkerProfileDetail([
            "profile": ["worker_id": "w-3"]
        ])
        XCTAssertTrue(parsedDetailTrue.piiRedacted)
        XCTAssertFalse(parsedDetailFalse.piiRedacted)
        XCTAssertFalse(parsedDetailOmitted.piiRedacted)

        // 2. ViewModel guards: cross-project lookup (can_intake_edit = false, pii_redacted = true) blocks edit & PATCH, while allowing can_intake_edit = true
        let crossWorkerId = "11111111-1111-4111-8111-000000000701"
        let inScopeWorkerId = "22222222-2222-4222-8222-000000000702"
        let recruiterUuid = "33333333-3333-4333-8333-000000000703"

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/worker-profiles/lookup" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "status": "EXISTING_PROFILE",
                      "cccd_ref": "ref_cross_701",
                      "national_id": "001234567890",
                      "national_id_masked": "0012****7890",
                      "profile": {
                        "worker_id": "\(crossWorkerId)",
                        "worker_code": "NLD-2026-000701",
                        "display_name": "Trần Văn Dự Án Khác",
                        "date_of_birth": null,
                        "gender": "MALE",
                        "phone": "091***678",
                        "phone_masked": true,
                        "address": null,
                        "national_id": "001234567890",
                        "national_id_issued_at": null,
                        "national_id_issued_place": null,
                        "version": 2,
                        "pii_redacted": true,
                        "allowed_actions": {
                          "can_intake_edit": false,
                          "can_attach_project": true
                        },
                        "episode_count": 1,
                        "active_episodes": [
                          {
                            "entry_id": "ent-other-1",
                            "employee_code": "hrp-1226-000701",
                            "project_id": "proj-other",
                            "project_name": "Dự án Beta",
                            "first_work_date": "2026-11-01",
                            "employment_status": "ON"
                          }
                        ]
                      }
                    }
                    """
                )
            }
            if path == "/api/direct-entry/worker-profiles/\(inScopeWorkerId)" && method == "PATCH" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "worker_id": "\(inScopeWorkerId)",
                      "version": 2,
                      "changed_fields": ["phone"],
                      "profile": {
                        "worker_id": "\(inScopeWorkerId)",
                        "worker_code": "NLD-2026-000702",
                        "display_name": "Lê Thị Trong Phạm Vi",
                        "phone": "0988777666",
                        "version": 2,
                        "pii_redacted": false,
                        "allowed_actions": {
                          "can_intake_edit": true,
                          "can_attach_project": true
                        }
                      }
                    }
                    """
                )
            }
            if path == "/api/direct-entry/worker-profiles/\(crossWorkerId)/projects" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {
                      "ok": true,
                      "outcome": "CREATED",
                      "created": true,
                      "replayed": false,
                      "worker_id": "\(crossWorkerId)",
                      "worker_code": "NLD-2026-000701",
                      "entry_id": "ent-attached-701",
                      "employee_code": "hrp-1226-000799",
                      "submission_state": "SUBMITTED",
                      "project_id": "proj-1",
                      "first_work_date": "2026-12-21",
                      "visible": true
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "phase4.cross.project.intake")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(
            id: "u-qlda-cross",
            username: "qlda.alpha",
            fullName: "QLDA Alpha",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["managed", "recruited"]
        )
        vm.isAuthenticated = true
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Alpha")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: recruiterUuid, displayName: "NVTD Một", providerType: "hrp")],
            catalogLaborTypes: [DirectEntryCatalogLaborType(laborTypeKey: "SEASONAL", displayName: "Thời vụ", sortOrder: 10)]
        )

        let crossDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            laborTypeKey: "SEASONAL",
            ngayVaoLam: "21/12/2026",
            nguoiTuyen: "NVTD Một",
            nganhNghe: "Thời vụ"
        )
        let crossRowId = crossDraft.rowId

        let inScopeDraft = NewWorkerEntryDraft(
            hoTen: "Lê Thị Trong Phạm Vi",
            soCccd: "001999888777",
            sdt: "0912345678",
            workerId: inScopeWorkerId,
            workerCode: "NLD-2026-000702",
            profileVersion: 1,
            lookupStatus: .existing,
            lookupProfile: WorkerProfileSummary(
                workerId: inScopeWorkerId,
                workerCode: "NLD-2026-000702",
                displayName: "Lê Thị Trong Phạm Vi",
                phone: "0912345678",
                version: 1,
                allowedActions: WorkerIdentityAllowedActions(canIntakeEdit: true, canAttachProject: true),
                piiRedacted: false
            )
        )
        let inScopeRowId = inScopeDraft.rowId
        vm.newWorkerDraftRows = [crossDraft, inScopeDraft]

        await vm.lookupDirectEntryDraftCccd(rowId: crossRowId, force: true)
        let lookedUpCross = try XCTUnwrap(vm.newWorkerDraftRows.first(where: { $0.rowId == crossRowId }))
        XCTAssertEqual(lookedUpCross.lookupStatus, .existing)
        XCTAssertEqual(lookedUpCross.lookupProfile?.piiRedacted, true)
        XCTAssertEqual(lookedUpCross.lookupProfile?.allowedActions.canIntakeEdit, false)
        XCTAssertEqual(lookedUpCross.lookupProfile?.allowedActions.canAttachProject, true)

        // openIntakeProfileEdit & patchIntakeWorkerProfile MUST block cross-project row without sending PATCH
        MockURLProtocol.resetRecordedUrls()
        vm.openIntakeProfileEdit(rowId: crossRowId)
        XCTAssertNil(vm.intakeProfileEditRowId)

        let blockedPatchOk = await vm.patchIntakeWorkerProfile(
            rowId: crossRowId,
            input: WorkerProfilePersonalEditInput(displayName: "Trần Văn Sửa Trái Phép", phone: "0988111222")
        )
        XCTAssertFalse(blockedPatchOk)
        XCTAssertEqual(vm.intakeProfileEditError, expectedAccessDeniedMessage)
        XCTAssertTrue(
            MockURLProtocol.recordedRequests().filter { $0.method == "PATCH" }.isEmpty,
            "Cross-project row with can_intake_edit == false MUST NEVER send PATCH /worker-profiles/{id}"
        )

        // Older server / multi-episode case (can_intake_edit == false, pii_redacted == false) is ALSO blocked
        let nonRedactedLockedRow = NewWorkerEntryDraft(
            hoTen: "Phạm Văn Đa Đợt",
            soCccd: "001555666777",
            workerId: crossWorkerId,
            workerCode: "NLD-2026-000701",
            profileVersion: 2,
            lookupStatus: .existing,
            lookupProfile: WorkerProfileSummary(
                workerId: crossWorkerId,
                workerCode: "NLD-2026-000701",
                displayName: "Phạm Văn Đa Đợt",
                version: 2,
                allowedActions: WorkerIdentityAllowedActions(canIntakeEdit: false, canAttachProject: true),
                piiRedacted: false
            )
        )
        vm.newWorkerDraftRows.append(nonRedactedLockedRow)
        vm.openIntakeProfileEdit(rowId: nonRedactedLockedRow.rowId)
        XCTAssertNil(vm.intakeProfileEditRowId)
        let lockedPatchOk = await vm.patchIntakeWorkerProfile(
            rowId: nonRedactedLockedRow.rowId,
            input: WorkerProfilePersonalEditInput(displayName: "Phạm Văn Đổi", phone: "0988333444")
        )
        XCTAssertFalse(lockedPatchOk)
        XCTAssertTrue(MockURLProtocol.recordedRequests().filter { $0.method == "PATCH" }.isEmpty)

        // In-scope row (can_intake_edit == true, pii_redacted == false) STILL opens & sends PATCH
        vm.openIntakeProfileEdit(rowId: inScopeRowId)
        XCTAssertEqual(vm.intakeProfileEditRowId, inScopeRowId)
        let allowedPatchOk = await vm.patchIntakeWorkerProfile(
            rowId: inScopeRowId,
            input: WorkerProfilePersonalEditInput(displayName: "Lê Thị Trong Phạm Vi", phone: "0988777666")
        )
        XCTAssertTrue(allowedPatchOk)
        XCTAssertEqual(MockURLProtocol.recordedRequests().filter { $0.method == "PATCH" }.count, 1)
        vm.closeIntakeProfileEdit()

        // Step 2 attach succeeds for cross-project redacted row with ZERO PATCH or Step 1 create requests
        vm.newWorkerDraftRows = [lookedUpCross]
        XCTAssertNil(lookedUpCross.validateIntakeError(isLegacyMode: false))
        MockURLProtocol.resetRecordedUrls()
        await vm.submitNewWorkerDraftBatch()
        let postSubmitRequests = MockURLProtocol.recordedRequests()
        XCTAssertTrue(postSubmitRequests.filter { $0.method == "PATCH" }.isEmpty)
        XCTAssertTrue(postSubmitRequests.filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles") && $0.method == "POST" }.isEmpty)
        XCTAssertEqual(
            postSubmitRequests.filter { $0.url.hasSuffix("/api/direct-entry/worker-profiles/\(crossWorkerId)/projects") && $0.method == "POST" }.count,
            1
        )
    }

    @MainActor
    func testTemporaryLoanIntakeDisabledGuardsAndAssignmentKindInvalidMessage() async throws {
        XCTAssertFalse(DirectEntryService.temporaryLoanIntakeEnabled)
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["ASSIGNMENT_KIND_INVALID"],
            "Hình thức điều động không hợp lệ hoặc tính năng điều động tăng cường đang tạm ẩn."
        )

        let workerId = "11111111-1111-4111-8111-000000000801"
        let recruiterUuid = "33333333-3333-4333-8333-000000000803"
        let homeEntryId = "44444444-4444-4444-8444-000000000804"

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/worker-profiles/lookup" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "status": "EXISTING_PROFILE",
                      "cccd_ref": "ref_loan_801",
                      "national_id": "001234567890",
                      "national_id_masked": "0012****7890",
                      "profile": {
                        "worker_id": "\(workerId)",
                        "worker_code": "NLD-2026-000801",
                        "display_name": "Nguyễn Văn Điều Động",
                        "version": 1,
                        "allowed_actions": {
                          "can_intake_edit": true,
                          "can_attach_project": true
                        },
                        "loan_home_candidates": [
                          {
                            "entry_id": "\(homeEntryId)",
                            "employee_code": "hrp-1226-000801",
                            "project_id": "proj-home",
                            "project_name": "Dự án Gốc",
                            "first_work_date": "2026-11-01"
                          }
                        ]
                      }
                    }
                    """
                )
            }
            if path == "/api/direct-entry/worker-profiles/\(workerId)/projects" && method == "POST" {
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
                      "worker_code": "NLD-2026-000801",
                      "entry_id": "ent-std-801",
                      "employee_code": "hrp-1226-000899",
                      "submission_state": "SUBMITTED",
                      "project_id": "proj-1",
                      "first_work_date": "2026-12-21",
                      "visible": true
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[]}"#)
        }

        let ctx = makeIsolatedAppContext(scopePrefix: "phase4.temp.loan.disabled")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        let user = MiniBiUser(
            id: "u-qlda-loan-disabled",
            username: "qlda.loan",
            fullName: "QLDA Loan",
            permissions: ["submission_create", "entry_create", "entry_read"],
            allowedWorkerTabs: ["managed", "recruited"]
        )

        // 1. Persisted draft with TEMPORARY_LOAN restored on session establish MUST sanitize to STANDARD / nil
        let persistedLoanDraft = NewWorkerEntryDraft(
            projectId: "proj-1",
            hoTen: "Nguyễn Văn Điều Động",
            soCccd: "001234567890",
            duAn: "Dự án Alpha",
            providerType: "hrp",
            sourceMode: .hrpDirect,
            recruiterId: recruiterUuid,
            laborTypeKey: "SEASONAL",
            ngayVaoLam: "21/12/2026",
            nguoiTuyen: "NVTD Một",
            nganhNghe: "Thời vụ",
            workerId: workerId,
            workerCode: "NLD-2026-000801",
            profileVersion: 1,
            lookupStatus: .existing,
            assignmentKind: "TEMPORARY_LOAN",
            loanHomeEntryId: homeEntryId
        )
        DirectEntryDraftStore.save([persistedLoanDraft], forUserId: user.id, defaults: ctx.testDefaults)
        vm.onAuthenticatedSessionEstablished(user: user)
        XCTAssertEqual(vm.newWorkerDraftRows.first?.assignmentKind, "STANDARD")
        XCTAssertNil(vm.newWorkerDraftRows.first?.loanHomeEntryId)

        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-1", displayName: "Dự án Alpha")],
            catalogRecruiters: [DirectEntryCatalogRecruiter(recruiterId: recruiterUuid, displayName: "NVTD Một", providerType: "hrp")],
            catalogLaborTypes: [DirectEntryCatalogLaborType(laborTypeKey: "SEASONAL", displayName: "Thời vụ", sortOrder: 10)]
        )

        // 2. Lookup EXISTING_PROFILE (even with loan_home_candidates) & updateNewWorkerDraftRow attempting TEMPORARY_LOAN stay STANDARD / nil
        let rowId = try XCTUnwrap(vm.newWorkerDraftRows.first?.rowId)
        await vm.lookupDirectEntryDraftCccd(rowId: rowId, force: true)
        XCTAssertEqual(vm.newWorkerDraftRows.first?.lookupStatus, .existing)
        XCTAssertEqual(vm.newWorkerDraftRows.first?.lookupProfile?.loanHomeCandidates.count, 1)
        XCTAssertEqual(vm.newWorkerDraftRows.first?.assignmentKind, "STANDARD")
        XCTAssertNil(vm.newWorkerDraftRows.first?.loanHomeEntryId)

        let candidate = WorkerLoanHomeCandidate(
            entryId: homeEntryId,
            employeeCode: "hrp-1226-000801",
            projectId: "proj-home",
            projectName: "Dự án Gốc",
            firstWorkDate: "2026-11-01"
        )
        vm.updateNewWorkerDraftRow(rowId: rowId) { row in
            row.applyTemporaryLoan(loanCandidates: [candidate])
        }
        XCTAssertEqual(vm.newWorkerDraftRows.first?.assignmentKind, "STANDARD")
        XCTAssertNil(vm.newWorkerDraftRows.first?.loanHomeEntryId)

        // 3. Even a directly-assigned draft carrying TEMPORARY_LOAN submits Step 2 attach as STANDARD without loan_home_entry_id
        vm.newWorkerDraftRows = [persistedLoanDraft]
        MockURLProtocol.resetRecordedUrls()
        await vm.submitNewWorkerDraftBatch()
        let attachReq = try XCTUnwrap(
            MockURLProtocol.recordedRequests().first(where: {
                $0.url.hasSuffix("/api/direct-entry/worker-profiles/\(workerId)/projects") && $0.method == "POST"
            })
        )
        let attachBody = try XCTUnwrap(Self.parseJsonDictionary(attachReq.bodyString))
        XCTAssertEqual(attachBody["assignment_kind"] as? String, "STANDARD")
        XCTAssertNil(attachBody["loan_home_entry_id"])

        await vm.performLogout()
    }

    @MainActor
    func testAttendanceOutboxSandboxUuidRotationAutoRecoversMisflaggedMissingPhotoAndPreservesRealFailures() async throws {
        final class FixedClock: MonotonicClockProviding {
            var monoMs: Int64 = 100_000
            var wallMs: Int64 = 1_766_135_742_000 // 2026-12-19T16:15:42+07:00
            func elapsedRealtimeMs() -> Int64 { monoMs }
            func currentEpochMs() -> Int64 { wallMs }
            func bootSessionId() -> String { "boot-sandbox-uuid-rotation" }
        }

        let clock = FixedClock()
        let client = makeMockHttpClient()
        let keychain = KeychainStore(serviceName: "com.aistudio.minibi.outbox.sandbox.\(UUID().uuidString)")
        let anchorManager = AttendanceTimeAnchorManager(httpClient: client, keychain: keychain, clock: clock)
        anchorManager.seedAnchorForTesting(
            ServerTimeAnchor(
                serverEpochMsAtSync: 1_766_135_700_000,
                serverNowIso: "2026-12-19T16:15:00.000+07:00",
                syncedElapsedRealtimeMs: 58_000,
                syncedDeviceEpochMs: 1_766_135_700_000,
                timeToken: "tok-hoang-van-quyet-1912",
                expiresAtEpochMs: 1_766_135_700_000 + 3_600_000,
                bootSessionId: "boot-sandbox-uuid-rotation"
            )
        )

        let sandboxRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("hrpbi_sandbox_uuid_test_\(UUID().uuidString)", isDirectory: true)
        let containerV1 = sandboxRoot
            .appendingPathComponent("Containers/Data/Application/11111111-AAAA-4111-8111-111111111111/Library/Application Support/HRPBI_Attendance", isDirectory: true)
        let containerV2 = sandboxRoot
            .appendingPathComponent("Containers/Data/Application/22222222-BBBB-4222-8222-222222222222/Library/Application Support/HRPBI_Attendance", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        var checkInShouldSucceed = false
        var uploadedMultipartTexts: [String] = []
        var uploadedBodyByteCounts: [Int] = []

        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/attendance/check-in" {
                let bodyBytes = req.httpBody ?? Data()
                uploadedBodyByteCounts.append(bodyBytes.count)
                uploadedMultipartTexts.append(String(decoding: bodyBytes, as: UTF8.self))
                if checkInShouldSucceed {
                    return Self.makeJsonResponse(
                        req,
                        statusCode: 200,
                        json: """
                        {
                          "ok": true,
                          "checkin": {
                            "checkin_id": "9901912",
                            "server_received_at": "2026-12-21T09:35:00.000Z",
                            "employee_display_name": "Hoàng Văn Quyết"
                          }
                        }
                        """
                    )
                } else {
                    return Self.makeJsonResponse(req, statusCode: 504, json: #"{"ok":false,"code":"GATEWAY_TIMEOUT"}"#)
                }
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"items":[],"data":{}}"#)
        }

        // 1. Offline check-in in containerV1 (16:15:42 - 19/12/2026) -> stores absolute path inside containerV1
        let serviceV1 = AttendanceOutboxService(
            httpClient: client,
            timeAnchorManager: anchorManager,
            customStorageDirectory: containerV1
        )
        let testPhoto = try makeSolidTestJpeg(color: .systemBlue, size: CGSize(width: 320, height: 320))
        let submitRes = await serviceV1.submitCheckIn(
            userKey: "quyet.hv",
            lat: 21.0285,
            lng: 105.8542,
            accuracyM: 12.5,
            locationCapturedAt: nil,
            photoData: testPhoto,
            note: "Ca chiều 19/12"
        )
        let originalItem = submitRes.item
        let originalCapturedAt = originalItem.clientCapturedAt
        let originalSha256 = originalItem.photoSha256
        let oldV1PhotoPath = try XCTUnwrap(originalItem.photoLocalPath)
        XCTAssertTrue(oldV1PhotoPath.contains("11111111-AAAA-4111-8111-111111111111"))
        XCTAssertEqual(originalItem.status, AttendanceContract.statusFailedRetryable)

        // Simulate older build having misflagged this record as FAILED_PERMANENT with nil lastErrorCode and missing-photo message,
        // plus two control records:
        // (a) truly missing photo file (deleted from disk) -> MUST remain FAILED_PERMANENT
        // (b) server-rejected 422 ATTENDANCE_SYNC_WINDOW_EXPIRED (whose local photo still exists) -> MUST remain FAILED_PERMANENT
        var misflaggedItem = originalItem
        misflaggedItem.status = AttendanceContract.statusFailedPermanent
        misflaggedItem.lastErrorCode = nil
        misflaggedItem.lastErrorMessage = "Không tìm thấy tệp ảnh gốc để tải lên. Vui lòng chụp lại."

        let trulyMissingItem = AttendanceOutboxItem(
            localId: "truly-missing-photo-001",
            userKey: "quyet.hv",
            idempotencyKey: "truly-missing-photo-001",
            clientCapturedAt: "2026-12-18T08:00:00.000+07:00",
            timeSource: AttendanceTimeContract.sourceServerAnchored,
            lat: 21.0285,
            lng: 105.8542,
            accuracyM: 15.0,
            photoLocalPath: containerV1.appendingPathComponent("photos/truly-missing-photo-001.jpg").path,
            photoSha256: "missing-sha",
            photoSizeBytes: 1024,
            status: AttendanceContract.statusFailedPermanent,
            attemptCount: 1,
            lastErrorCode: nil,
            lastErrorMessage: "Không tìm thấy tệp ảnh gốc để tải lên. Vui lòng chụp lại.",
            createdAtEpochMs: 1_766_019_600_000
        )

        let serverRejectedLocalId = "server-rejected-422-001"
        let serverRejectedV1PhotoUrl = containerV1.appendingPathComponent("photos/\(serverRejectedLocalId).jpg")
        try testPhoto.write(to: serverRejectedV1PhotoUrl, options: .atomic)
        let serverRejectedItem = AttendanceOutboxItem(
            localId: serverRejectedLocalId,
            userKey: "quyet.hv",
            idempotencyKey: serverRejectedLocalId,
            clientCapturedAt: "2026-12-10T08:00:00.000+07:00",
            timeSource: AttendanceTimeContract.sourceServerAnchored,
            lat: 21.0285,
            lng: 105.8542,
            accuracyM: 15.0,
            photoLocalPath: serverRejectedV1PhotoUrl.path,
            photoSha256: originalSha256,
            photoSizeBytes: Int64(testPhoto.count),
            status: AttendanceContract.statusFailedPermanent,
            attemptCount: 2,
            lastErrorCode: "ATTENDANCE_SYNC_WINDOW_EXPIRED",
            lastErrorMessage: "Quá thời hạn gửi bù chấm công cho phép.",
            createdAtEpochMs: 1_765_328_400_000
        )

        let v1JsonUrl = containerV1.appendingPathComponent("attendance_outbox_v1.json")
        try JSONEncoder().encode([misflaggedItem, trulyMissingItem, serverRejectedItem]).write(to: v1JsonUrl, options: .atomic)

        // 2. Simulate iOS Sandbox UUID rotation on TestFlight update: move entire directory containerV1 -> containerV2 and delete containerV1
        try FileManager.default.createDirectory(at: containerV2.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: containerV1, to: containerV2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldV1PhotoPath), "Old containerV1 path must no longer exist")

        // 3. Initialize AttendanceOutboxService on containerV2 -> auto-heals photoLocalPath & unlocks misflagged record ONLY
        let serviceV2 = AttendanceOutboxService(
            httpClient: client,
            timeAnchorManager: anchorManager,
            customStorageDirectory: containerV2
        )
        let itemsAfterInit = serviceV2.listItemsForUser(userKey: "quyet.hv")
        let recovered = try XCTUnwrap(itemsAfterInit.first(where: { $0.localId == originalItem.localId }))
        XCTAssertEqual(recovered.status, AttendanceContract.statusFailedRetryable)
        XCTAssertNil(recovered.lastErrorCode)
        XCTAssertNil(recovered.lastErrorMessage)
        let expectedV2PhotoPath = containerV2.appendingPathComponent("photos/\(originalItem.localId).jpg").path
        XCTAssertEqual(recovered.photoLocalPath, expectedV2PhotoPath)
        XCTAssertNotNil(serviceV2.loadLocalPhotoData(for: recovered))

        // Control (a): truly missing photo MUST stay FAILED_PERMANENT, and direct processing sets lastErrorCode = MISSING_LOCAL_PHOTO
        let stillMissing = try XCTUnwrap(itemsAfterInit.first(where: { $0.localId == trulyMissingItem.localId }))
        XCTAssertEqual(stillMissing.status, AttendanceContract.statusFailedPermanent)
        let missingProcessRes = await serviceV2.processSingleOutboxItem(localId: trulyMissingItem.localId)
        if case .failure(_, _, let errCode, _) = missingProcessRes {
            XCTAssertEqual(errCode, AttendanceOutboxService.missingLocalPhotoErrorCode)
        } else {
            XCTFail("Expected MISSING_LOCAL_PHOTO failure when photo is genuinely absent")
        }
        let updatedMissing = try XCTUnwrap(serviceV2.listItemsForUser(userKey: "quyet.hv").first(where: { $0.localId == trulyMissingItem.localId }))
        XCTAssertEqual(updatedMissing.status, AttendanceContract.statusFailedPermanent)
        XCTAssertEqual(updatedMissing.lastErrorCode, AttendanceOutboxService.missingLocalPhotoErrorCode)
        XCTAssertEqual(updatedMissing.lastErrorMessage, AttendanceOutboxService.missingLocalPhotoErrorMessage)

        // Control (b): server-rejected 422 item heals its photo path for viewing, but MUST stay FAILED_PERMANENT
        let stillRejected422 = try XCTUnwrap(itemsAfterInit.first(where: { $0.localId == serverRejectedLocalId }))
        XCTAssertEqual(stillRejected422.status, AttendanceContract.statusFailedPermanent)
        XCTAssertEqual(stillRejected422.lastErrorCode, "ATTENDANCE_SYNC_WINDOW_EXPIRED")
        XCTAssertEqual(
            stillRejected422.photoLocalPath,
            containerV2.appendingPathComponent("photos/\(serverRejectedLocalId).jpg").path
        )

        // Removing a rejected item after container rotation deletes the rebased photo file leaving 0 orphans
        serviceV2.removeRejectedItem(localId: serverRejectedLocalId)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: containerV2.appendingPathComponent("photos/\(serverRejectedLocalId).jpg").path)
        )

        // 4. Flush via flushRetryableOutboxWithSummary -> uploads 200 OK SYNCED preserving original client_captured_at & photo_sha256
        checkInShouldSucceed = true
        uploadedMultipartTexts.removeAll()
        uploadedBodyByteCounts.removeAll()

        let flushSummary = await serviceV2.flushRetryableOutboxWithSummary(userKey: "quyet.hv")
        XCTAssertEqual(flushSummary.processedCount, 1)
        XCTAssertEqual(flushSummary.syncedCount, 1)
        XCTAssertEqual(flushSummary.remainingRetryableCount, 0)

        let syncedItems = serviceV2.listItemsForUser(userKey: "quyet.hv")
        let syncedRecord = try XCTUnwrap(syncedItems.first(where: { $0.localId == originalItem.localId }))
        XCTAssertEqual(syncedRecord.status, AttendanceContract.statusSynced)
        XCTAssertEqual(syncedRecord.serverCheckinId, "9901912")
        XCTAssertEqual(uploadedMultipartTexts.count, 1)
        XCTAssertGreaterThan(uploadedBodyByteCounts.first ?? 0, 500)
        let multipartPayload = try XCTUnwrap(uploadedMultipartTexts.first)
        XCTAssertTrue(multipartPayload.contains("\"client_captured_at\":\"\(originalCapturedAt)\""))
        XCTAssertTrue(multipartPayload.contains("\"photo_sha256\":\"\(originalSha256)\""))
    }

    // MARK: - BI Production PR #139 & PR #140 Sync Tests (4 Features)

    @MainActor
    func testPr139_140_SmartOffDateGuidanceAndTransferNotificationDecoding() throws {
        // 1. Decode 3 additive fields on GET /api/direct-entry/workers & GET /api/direct-entry/entries/{entryId}
        let rawEntryJson: [String: Any] = [
            "entry_id": "11111111-1111-4111-8111-111111111111",
            "employee_code": "hrp-1026-000111",
            "first_work_date": "2026-10-01",
            "project_id": "proj-old",
            "project_display": "Luxshare Vân Trung",
            "employment_status": ["status": "ON", "effective_date": "2026-10-01"],
            "suggested_off_date": "2026-10-19",
            "subsequent_episode_first_work_date": "2026-10-20",
            "subsequent_episode_project_name": "Canon Quế Võ"
        ]
        let parsedWorker = MiniBiRepository.parseWorkerItem(rawEntryJson)
        XCTAssertEqual(parsedWorker.suggestedOffDate, "2026-10-19")
        XCTAssertEqual(parsedWorker.subsequentEpisodeFirstWorkDate, "2026-10-20")
        XCTAssertEqual(parsedWorker.subsequentEpisodeProjectName, "Canon Quế Võ")

        let parsedDetail = DirectEntryService.parseWorkerEntryDetail(["entry": rawEntryJson])
        XCTAssertEqual(parsedDetail.suggestedOffDate, "2026-10-19")
        XCTAssertEqual(parsedDetail.subsequentEpisodeFirstWorkDate, "2026-10-20")
        XCTAssertEqual(parsedDetail.subsequentEpisodeProjectName, "Canon Quế Võ")

        // Forward-compatible defaults when absent / null
        let legacyDetail = DirectEntryService.parseWorkerEntryDetail([
            "entry_id": "22222222-2222-4222-8222-222222222222",
            "first_work_date": "2026-10-05"
        ])
        XCTAssertNil(legacyDetail.suggestedOffDate)
        XCTAssertNil(legacyDetail.subsequentEpisodeFirstWorkDate)
        XCTAssertNil(legacyDetail.subsequentEpisodeProjectName)

        // 2. Decode target_first_work_date on transfer notification (both Dictionary parser and Codable)
        let rawNotifDict: [String: Any] = [
            "notification_id": "notif-tr-001",
            "worker_id": "worker-001",
            "worker_display_name": "Trần Thị B",
            "source_entry_id": "22222222-2222-4222-8222-222222222222",
            "source_project_id": "proj-old",
            "source_project_name": "Luxshare Vân Trung",
            "target_entry_id": "33333333-3333-4333-8333-333333333333",
            "target_project_id": "proj-goertek",
            "target_first_work_date": "2026-10-18",
            "created_at": "2026-10-19T02:00:00Z"
        ]
        let parsedNotif = DirectEntryService.parseWorkerTransferNotificationItem(rawNotifDict)
        XCTAssertEqual(parsedNotif.targetFirstWorkDate, "2026-10-18")
        XCTAssertNil(parsedNotif.targetProjectName)

        let notifJsonData = try JSONSerialization.data(withJSONObject: rawNotifDict)
        let codableNotif = try JSONDecoder().decode(WorkerTransferNotificationItem.self, from: notifJsonData)
        XCTAssertEqual(codableNotif.targetFirstWorkDate, "2026-10-18")

        // 3. Priority 1: suggestedOffDate wins + maxDate clamped to min(todayVN, nextStart) + minDate clamped to firstWorkDate + project banner
        let g1 = DirectEntryContract.resolveSmartOffDateGuidance(
            firstWorkDate: "2026-10-01",
            suggestedOffDate: "2026-10-19",
            subsequentEpisodeFirstWorkDate: "2026-10-20",
            subsequentEpisodeProjectName: "Canon Quế Võ",
            todayVN: "2026-10-25"
        )
        XCTAssertEqual(g1.defaultEffectiveDateIso, "2026-10-19")
        XCTAssertEqual(g1.defaultEffectiveDateUi, "19/10/2026")
        XCTAssertEqual(g1.minDateIso, "2026-10-01")
        XCTAssertEqual(g1.maxDateIso, "2026-10-20")
        XCTAssertEqual(
            g1.helperBannerText,
            "NLĐ đã sang dự án Canon Quế Võ từ 20/10/2026. Hệ thống gợi ý ngày nghỉ 19/10/2026 để không trùng đợt làm việc (có thể chọn ngày sớm hơn nếu NLĐ nghỉ trước đó)."
        )

        // 4. Priority 2: Transfer notification targetFirstWorkDate fallback -> max(firstWorkDate, min(todayVN, targetFirstWorkDate)) & banner without project name
        let g2 = DirectEntryContract.resolveSmartOffDateGuidance(
            firstWorkDate: "2026-10-05",
            suggestedOffDate: nil,
            targetFirstWorkDate: "2026-10-18",
            targetProjectName: nil,
            todayVN: "2026-10-25"
        )
        XCTAssertEqual(g2.defaultEffectiveDateIso, "2026-10-18")
        XCTAssertEqual(g2.minDateIso, "2026-10-05")
        XCTAssertEqual(g2.maxDateIso, "2026-10-18")
        XCTAssertEqual(
            g2.helperBannerText,
            "NLĐ đã có đợt làm việc mới từ 18/10/2026. Hệ thống gợi ý ngày nghỉ 18/10/2026 để không trùng đợt làm việc (có thể chọn ngày sớm hơn nếu NLĐ nghỉ trước đó)."
        )

        // When firstWorkDate is nil/empty, default is min(todayVN, targetFirstWorkDate)
        let g2NoStart = DirectEntryContract.resolveSmartOffDateGuidance(
            firstWorkDate: nil,
            suggestedOffDate: nil,
            targetFirstWorkDate: "2026-10-18",
            todayVN: "2026-10-16"
        )
        XCTAssertEqual(g2NoStart.defaultEffectiveDateIso, "2026-10-16")
        XCTAssertNil(g2NoStart.minDateIso)
        XCTAssertEqual(g2NoStart.maxDateIso, "2026-10-16")

        // 5. Priority 3: No subsequent episode or transfer notification -> fallback todayVN & nil banner
        let g3 = DirectEntryContract.resolveSmartOffDateGuidance(
            firstWorkDate: "2026-10-01",
            todayVN: "2026-10-25"
        )
        XCTAssertEqual(g3.defaultEffectiveDateIso, "2026-10-25")
        XCTAssertEqual(g3.minDateIso, "2026-10-01")
        XCTAssertEqual(g3.maxDateIso, "2026-10-25")
        XCTAssertNil(g3.helperBannerText)

        // 6. ViewModel matching transfer notification by sourceEntryId + resolving project display name from catalog
        let ctx = makeIsolatedAppContext(
            scopePrefix: "pr139.offdate.vm",
            baseUrl: "https://pr139-offdate-\(UUID().uuidString.prefix(8).lowercased()).test"
        )
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.directEntryOptions = DirectEntryAssigneeOptions(
            catalogProjects: [DirectEntryCatalogProject(projectId: "proj-goertek", displayName: "Goertek Quế Võ")]
        )
        vm.transferNotifications = [parsedNotif]

        let vmGuidance = vm.resolveSmartOffDateGuidance(for: legacyDetail, todayVN: "2026-10-25")
        XCTAssertEqual(vmGuidance.defaultEffectiveDateIso, "2026-10-18")
        XCTAssertEqual(vmGuidance.maxDateIso, "2026-10-18")
        XCTAssertEqual(vmGuidance.nextProjectName, "Goertek Quế Võ")
        XCTAssertEqual(
            vmGuidance.helperBannerText,
            "NLĐ đã sang dự án Goertek Quế Võ từ 18/10/2026. Hệ thống gợi ý ngày nghỉ 18/10/2026 để không trùng đợt làm việc (có thể chọn ngày sớm hơn nếu NLĐ nghỉ trước đó)."
        )
    }

    @MainActor
    func testPr139_140_CrmStep4ConvertTier1RequiredRootProfileFieldsAndPhoneNullEncoding() async throws {
        let projectId = "proj-canon-qv"
        let cycleId = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
        let baseUrl = "https://pr139-crm-step4-\(UUID().uuidString.prefix(8).lowercased()).test"

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let url = req.url?.absoluteString ?? ""
            if url.contains("/convert-tier1") {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {"ok":true,"data":{"worker_id":"w-new-01","worker_code":"NLD-0009999","created_new_worker":true,"conversion":{"conversion_id":"conv-01","status":"WAITING_ENTRY","target_project_id":"\(projectId)"}}}
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false}"#)
        }
        defer { MockURLProtocol.requestHandler = nil }

        let client = makeMockHttpClientForHost(baseUrl)
        let crm = CrmService(httpClient: client)

        // 1. Validation failures when !hasLinkedCccd12 (useLinkedWorkerCccd: false)
        if case .success = CrmContract.buildConvertTier1Payload(
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "000000000000",
            displayName: "Nguyễn Văn A",
            dateOfBirth: "1999-04-12",
            gender: "MALE"
        ) {
            XCTFail("All-zero CCCD 000000000000 must be rejected")
        }

        if case .success = CrmContract.buildConvertTier1Payload(
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "0340-1234-5678",
            displayName: "Nguyễn Văn A",
            dateOfBirth: "1999-04-12",
            gender: "MALE"
        ) {
            XCTFail("Non-digit characters in CCCD must be rejected")
        }

        let missingDob = CrmContract.buildConvertTier1Payload(
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "034099001234",
            displayName: "Nguyễn Văn A",
            dateOfBirth: "",
            gender: "MALE"
        )
        guard case .failure(let dobErr) = missingDob else { XCTFail("Missing date_of_birth must fail"); return }
        XCTAssertEqual(dobErr.code, "WORKER_DOB_REQUIRED")

        let missingGender = CrmContract.buildConvertTier1Payload(
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "034099001234",
            displayName: "Nguyễn Văn A",
            dateOfBirth: "1999-04-12",
            gender: "   "
        )
        guard case .failure(let genderErr) = missingGender else { XCTFail("Missing gender must fail"); return }
        XCTAssertEqual(genderErr.code, "WORKER_GENDER_REQUIRED")

        let maskedPhoneErr = CrmContract.buildConvertTier1Payload(
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "034099001234",
            displayName: "Nguyễn Văn A",
            dateOfBirth: "1999-04-12",
            gender: "FEMALE",
            phone: "098***5678"
        )
        guard case .failure(let phoneErr) = maskedPhoneErr else { XCTFail("Masked *** phone must never be sent"); return }
        XCTAssertEqual(phoneErr.code, "WORKER_PHONE_INVALID")

        let invalidShortPhoneErr = CrmContract.buildConvertTier1Payload(
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "034099001234",
            displayName: "Trần Thị Hương",
            dateOfBirth: "2001-08-20",
            gender: "FEMALE",
            phone: "091234567"
        )
        guard case .failure(let shortErr) = invalidShortPhoneErr else { XCTFail("Short 9-digit secondary phone must fail"); return }
        XCTAssertEqual(shortErr.code, "WORKER_PHONE_INVALID")
        XCTAssertEqual(shortErr.message, "Số điện thoại phụ chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0).")

        // 2. Gender normalization & primary phone notice formatting
        XCTAssertEqual(CrmContract.normalizeStep4Gender("Nam"), "MALE")
        XCTAssertEqual(CrmContract.normalizeStep4Gender("Nữ"), "FEMALE")
        XCTAssertEqual(CrmContract.normalizeStep4Gender("nu"), "FEMALE")
        XCTAssertEqual(CrmContract.normalizeStep4Gender("Khác"), "OTHER")
        XCTAssertEqual(CrmContract.normalizeStep4Gender("khac"), "OTHER")
        XCTAssertNil(CrmContract.normalizeStep4Gender("unknown"))

        XCTAssertEqual(
            CrmContract.formatStep4PrimaryPhoneNotice(primaryPhone: "0912345678", phoneMasked: false),
            "Mặc định dùng SĐT hiện có (0912345678)"
        )
        XCTAssertEqual(
            CrmContract.formatStep4PrimaryPhoneNotice(primaryPhone: "091***5678", phoneMasked: true),
            "Mặc định dùng SĐT chính đang lưu trên hồ sơ CRM"
        )
        XCTAssertEqual(
            CrmContract.formatStep4PrimaryPhoneNotice(primaryPhone: nil, phoneMasked: false),
            "Mặc định dùng SĐT chính đang lưu trên hồ sơ CRM"
        )

        // 3. Blank secondary phone -> explicit JSON `"phone": null`, exact 9 required/nullable keys
        MockURLProtocol.resetRecordedUrls()
        let blankPhoneRes = await crm.convertTier1(
            careCycleId: cycleId,
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "034099001234",
            displayName: "  Trần Thị Hương  ",
            dateOfBirth: "2001-08-20",
            gender: "Nữ",
            phone: "   ",
            address: nil,
            note: "",
            idempotencyKey: "step4-idem-null-phone"
        )
        if case .failure(let msg, _, _, _) = blankPhoneRes { XCTFail("Expected success, got: \(msg)") }
        let reqNullPhone = try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).last)
        XCTAssertEqual(Self.headerValue(reqNullPhone.headers, name: "Idempotency-Key"), "step4-idem-null-phone")
        let bodyNullPhone = try XCTUnwrap(Self.parseJsonDictionary(reqNullPhone.bodyString))
        XCTAssertEqual(
            Set(bodyNullPhone.keys),
            Set(["cccd", "display_name", "date_of_birth", "gender", "phone", "address", "target_project_id", "note", "idempotency_key"])
        )
        XCTAssertEqual(bodyNullPhone["cccd"] as? String, "034099001234")
        XCTAssertEqual(bodyNullPhone["display_name"] as? String, "Trần Thị Hương")
        XCTAssertEqual(bodyNullPhone["date_of_birth"] as? String, "2001-08-20")
        XCTAssertEqual(bodyNullPhone["gender"] as? String, "FEMALE")
        XCTAssertTrue(bodyNullPhone["phone"] is NSNull, "Blank secondary phone MUST encode explicit JSON null")
        XCTAssertTrue(bodyNullPhone["address"] is NSNull)
        XCTAssertTrue(bodyNullPhone["note"] is NSNull)
        XCTAssertEqual(bodyNullPhone["target_project_id"] as? String, projectId)
        XCTAssertEqual(bodyNullPhone["idempotency_key"] as? String, "step4-idem-null-phone")

        // 4. Filled secondary phone -> validated & normalized (+84 912 345 678 -> 0912345678)
        MockURLProtocol.resetRecordedUrls()
        let secPhoneRes = await crm.convertTier1(
            careCycleId: cycleId,
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "034099001234",
            displayName: "Trần Thị Hương",
            dateOfBirth: "2001-08-20",
            gender: "Khác",
            phone: " +84 912 345 678 ",
            address: " Yên Phong, Bắc Ninh ",
            note: " Nhận việc ca sáng ",
            idempotencyKey: "step4-idem-sec-phone"
        )
        if case .failure(let msg, _, _, _) = secPhoneRes { XCTFail("Expected success, got: \(msg)") }
        let bodySecPhone = try XCTUnwrap(Self.parseJsonDictionary(try XCTUnwrap(Self.recordedRequests(forBaseUrl: baseUrl).last).bodyString))
        XCTAssertEqual(bodySecPhone["gender"] as? String, "OTHER")
        XCTAssertEqual(bodySecPhone["phone"] as? String, "0912345678")
        XCTAssertEqual(bodySecPhone["address"] as? String, "Yên Phong, Bắc Ninh")
        XCTAssertEqual(bodySecPhone["note"] as? String, "Nhận việc ca sáng")

        // Service-level client rejection on invalid secondary phone (zero HTTP call)
        MockURLProtocol.resetRecordedUrls()
        let badSvcPhoneRes = await crm.convertTier1(
            careCycleId: cycleId,
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "034099001234",
            displayName: "Trần Thị Hương",
            dateOfBirth: "2001-08-20",
            gender: "Nữ",
            phone: "091234567"
        )
        guard case .failure(let badMsg, _, let badCode, _) = badSvcPhoneRes else {
            XCTFail("Expected WORKER_PHONE_INVALID failure")
            return
        }
        XCTAssertEqual(badCode, "WORKER_PHONE_INVALID")
        XCTAssertEqual(badMsg, "Số điện thoại phụ chưa hợp lệ (cần 10–11 chữ số bắt đầu bằng 0).")
        XCTAssertTrue(Self.recordedRequests(forBaseUrl: baseUrl).isEmpty)
    }

    func testPr139_140_RootWorkerProfileCreatorAndVietnamTimestampFormatting() throws {
        // 1. Dictionary parser on GET /api/direct-entry/worker-profiles/{workerId}
        let detailJson: [String: Any] = [
            "profile": [
                "worker_id": "w-4272",
                "worker_code": "NLD-0004272",
                "display_name": "Lê Văn Gốc",
                "created_by_display_name": "Nguyễn Thị Tuyển Dụng",
                "created_at": "2026-10-28T07:35:10.450Z",
                "updated_at": "2026-10-28T07:35:10.450Z",
                "episode_count": 0,
                "episodes": []
            ]
        ]
        let detail = DirectEntryService.parseWorkerProfileDetail(detailJson)
        XCTAssertEqual(detail.workerCode, "NLD-0004272")
        XCTAssertEqual(detail.createdByDisplayName, "Nguyễn Thị Tuyển Dụng")
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedByVi(detail.createdByDisplayName), "Nguyễn Thị Tuyển Dụng")
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedAtVi(detail.createdAt), "28/10/2026 14:35")

        // 2. WorkerProfileSummary dictionary parser & Codable snake_case + camelCase compatibility
        let summaryObj = detailJson["profile"] as! [String: Any]
        let summary = DirectEntryService.parseWorkerProfileSummary(summaryObj)
        XCTAssertEqual(summary.createdByDisplayName, "Nguyễn Thị Tuyển Dụng")

        let summaryData = try JSONSerialization.data(withJSONObject: summaryObj)
        let decodedSnake = try JSONDecoder().decode(WorkerProfileSummary.self, from: summaryData)
        XCTAssertEqual(decodedSnake.createdByDisplayName, "Nguyễn Thị Tuyển Dụng")
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedAtVi(decodedSnake.createdAt), "28/10/2026 14:35")

        let reencoded = try JSONEncoder().encode(decodedSnake)
        let roundtripped = try JSONDecoder().decode(WorkerProfileSummary.self, from: reencoded)
        XCTAssertEqual(roundtripped.createdByDisplayName, "Nguyễn Thị Tuyển Dụng")

        // 3. Missing / null fallbacks -> "Chưa ghi nhận" + Postgres timestamp format
        let legacyDetail = DirectEntryService.parseWorkerProfileDetail([
            "worker_id": "w-legacy",
            "worker_code": "NLD-0000001"
        ])
        XCTAssertNil(legacyDetail.createdByDisplayName)
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedByVi(legacyDetail.createdByDisplayName), "Chưa ghi nhận")
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedByVi("   "), "Chưa ghi nhận")
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedAtVi(legacyDetail.createdAt), "Chưa ghi nhận")
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedAtVi(nil), "Chưa ghi nhận")
        XCTAssertEqual(DirectEntryContract.formatProfileCreatedAtVi("2026-10-28 23:05:00+07"), "28/10/2026 23:05")
    }

    func testPr139_140_CrmMultiFanpageFiltersCatalogsAndAdsAttributionParity() throws {
        // 1. GET /api/crm/catalogs branches & channels decoding + forward-compat empty defaults
        let emptyCatalogs = CrmContract.parseCatalogs(["ok": true, "data": [:]])
        XCTAssertTrue(emptyCatalogs.branches.isEmpty)
        XCTAssertTrue(emptyCatalogs.channels.isEmpty)

        let catalogs = CrmContract.parseCatalogs([
            "ok": true,
            "data": [
                "branches": [
                    ["branch_id": "br-bn", "branch_code": "CN-BN", "display_name": "Chi nhánh Bắc Ninh"]
                ],
                "channels": [
                    [
                        "channel_account_id": "ch-fb-bn1",
                        "display_name": "Việc làm HRP Bắc Ninh",
                        "branch_code": "CN-BN",
                        "channel_kind": "FACEBOOK_PAGE",
                        "active": true
                    ],
                    [
                        "channel_account_id": "ch-zalo-hq",
                        "display_name": "Zalo OA HRPartner",
                        "channel_kind": "ZALO_OA",
                        "active": true
                    ]
                ]
            ]
        ])
        XCTAssertEqual(catalogs.branches.count, 1)
        XCTAssertEqual(catalogs.branches[0].pickerLabel, "Chi nhánh Bắc Ninh (CN-BN)")
        XCTAssertEqual(catalogs.channels.count, 2)
        XCTAssertEqual(catalogs.channels[0].pickerLabel, "Việc làm HRP Bắc Ninh · CN-BN")
        XCTAssertEqual(catalogs.channels[1].pickerLabel, "Zalo OA HRPartner")

        // 2. GET /api/crm/leads query params source_branch_id & source_channel_account_id
        let query = CrmLeadsQuery(
            sourceBranchId: "br-bn",
            sourceChannelAccountId: "ch-fb-bn1"
        )
        let queryItems = CrmContract.buildLeadsQueryItems(query, isAgentOnly: false)
        let queryMap = Dictionary(uniqueKeysWithValues: queryItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryMap["source_branch_id"], "br-bn")
        XCTAssertEqual(queryMap["source_channel_account_id"], "ch-fb-bn1")

        // 3. formatCrmAdsSummary parity with Web BI (entryTypeLabel, campaign + adName dedup, numeric/string adId fallback)
        let sLeadForm = formatCrmAdsSummary(
            entryType: "LEAD_FORM",
            fbCampaignName: "Camp Canon T10",
            adName: "Tuyển Nữ KCN Quế Võ"
        )
        XCTAssertEqual(sLeadForm.entryTypeLabel, "Lead Form")
        XCTAssertEqual(sLeadForm.headline, "Camp Canon T10 · Tuyển Nữ KCN Quế Võ")

        // Dedup when adName contains campaignName case-insensitively
        let sDedup = formatCrmAdsSummary(
            entryType: "CLICK_TO_MESSENGER",
            fbCampaignName: "Camp Canon T10",
            adName: "camp canon t10 - nhóm 1"
        )
        XCTAssertEqual(sDedup.entryTypeLabel, "Click-to-Messenger")
        XCTAssertEqual(sDedup.headline, "Camp Canon T10")

        // Fallback to quang_cao and ad_id / quang_cao_id
        let sQuangCao = formatCrmAdsSummary(entryType: "COMMENT", quangCao: "Bài ghim tuyển thời vụ")
        XCTAssertEqual(sQuangCao.entryTypeLabel, "Bình luận Ads")
        XCTAssertEqual(sQuangCao.headline, "Bài ghim tuyển thời vụ")

        let sAdIdOnly = formatCrmAdsSummary(entryType: "ORGANIC_INBOX", quangCaoId: "120214567890123456")
        XCTAssertEqual(sAdIdOnly.entryTypeLabel, "Nhắn tin tự nhiên")
        XCTAssertEqual(sAdIdOnly.headline, "Quảng cáo #120214567890123456")

        let sEmpty = formatCrmAdsSummary(entryType: "UNKNOWN_KIND")
        XCTAssertNil(sEmpty.entryTypeLabel)
        XCTAssertNil(sEmpty.headline)

        // 4. GET /api/crm/leads additive fields & ORGANIC_INBOX chip omission on Lead List
        let leadsPage = CrmContract.parseLeadsPage([
            "ok": true,
            "data": [
                "items": [
                    [
                        "care_cycle_id": "cycle-ads-1",
                        "full_name": "Phạm Văn Ads",
                        "source_channel_account_id": "ch-fb-bn1",
                        "source_channel_name": "Việc làm HRP Bắc Ninh",
                        "source_external_account_id": 109988776655,
                        "source_branch_id": "br-bn",
                        "source_branch_code": "CN-BN",
                        "source_branch_name": "Chi nhánh Bắc Ninh",
                        "unconfigured_facebook_page": true,
                        "latest_entry_type": "CLICK_TO_MESSENGER",
                        "latest_ad_id": 1202998877665544,
                        "latest_ad_name": "Ad Luxshare Ca Ngày",
                        "latest_fb_campaign_name": "Camp Luxshare T10"
                    ],
                    [
                        "care_cycle_id": "cycle-organic-2",
                        "full_name": "Hoàng Thị Tự Nhiên",
                        "source_channel_name": "Việc làm HRP Bắc Ninh",
                        "latest_entry_type": "ORGANIC_INBOX"
                    ]
                ]
            ]
        ])
        XCTAssertEqual(leadsPage.items.count, 2)
        let adsLead = leadsPage.items[0]
        XCTAssertEqual(adsLead.fanpageBranchBadgeText, "Việc làm HRP Bắc Ninh · Chi nhánh Bắc Ninh")
        XCTAssertTrue(adsLead.unconfiguredFacebookPage)
        XCTAssertEqual(adsLead.sourceExternalAccountId, "109988776655")
        XCTAssertEqual(adsLead.latestAdId, "1202998877665544")
        XCTAssertEqual(adsLead.leadListEntryTypeChipLabel, "Click-to-Messenger")
        XCTAssertEqual(adsLead.adsSummary.headline, "Camp Luxshare T10 · Ad Luxshare Ca Ngày")

        let organicLead = leadsPage.items[1]
        XCTAssertEqual(organicLead.fanpageBranchBadgeText, "Việc làm HRP Bắc Ninh")
        XCTAssertNil(organicLead.leadListEntryTypeChipLabel, "Lead List MUST omit entry-type chip for ORGANIC_INBOX")

        // 5. GET /api/crm/leads/{careCycleId} lead_sources[].raw_context (string & numeric values), Header attribution & Timeline subtitle
        let detail = try XCTUnwrap(CrmContract.parseLeadDetail([
            "ok": true,
            "data": [
                "cycle": [
                    "care_cycle_id": "cycle-detail-1",
                    "contact_id": "c-1",
                    "latest_fb_campaign_name": "Legacy Cycle Campaign"
                ],
                "contact": [
                    "contact_id": "c-1",
                    "full_name": "Đỗ Văn Chi Tiết"
                ],
                "lead_sources": [
                    [
                        "lead_source_id": "ls-organic-latest",
                        "source_channel": "FANPAGE",
                        "captured_at": "2026-10-28T09:00:00Z",
                        "raw_context": [
                            "page_ten": "Fanpage Tuyển Dụng Hải Phòng",
                            "entry_type": "ORGANIC_INBOX"
                        ]
                    ],
                    [
                        "lead_source_id": "ls-ad-prev",
                        "source_channel": "FANPAGE",
                        "captured_at": "2026-10-27T08:00:00Z",
                        "raw_context": [
                            "facebook_page_name": "Fanpage Tuyển Dụng Hải Phòng",
                            "entry_type": "COMMENT",
                            "quang_cao_id": 9988776655443322
                        ]
                    ]
                ]
            ]
        ]))
        XCTAssertEqual(detail.leadSources.count, 2)
        XCTAssertEqual(
            CrmContract.formatLeadSourceTimelineSubtitle(detail.leadSources[0]),
            "Trang: Fanpage Tuyển Dụng Hải Phòng · Nhắn tin tự nhiên"
        )
        XCTAssertEqual(
            CrmContract.formatLeadSourceTimelineSubtitle(detail.leadSources[1]),
            "Trang: Fanpage Tuyển Dụng Hải Phòng · Bình luận Ads · Quảng cáo: Quảng cáo #9988776655443322"
        )

        let headerAttr = CrmContract.resolveLeadDetailHeaderAttribution(
            cycle: detail.cycle,
            leadSources: detail.leadSources
        )
        XCTAssertEqual(headerAttr.fanpageName, "Fanpage Tuyển Dụng Hải Phòng")
        XCTAssertEqual(headerAttr.adsHeadline, "Quảng cáo #9988776655443322")

        // Chronological order [AD_SOURCE_OLDER, ORGANIC_INBOX_NEWER]: newest-first sort picks newer fanpageName without shadowing older ad headline
        let ascOrderSources: [CrmLeadSource] = [
            CrmLeadSource(
                leadSourceId: "ls-ad-older",
                sourceChannel: .facebook,
                rawContext: [
                    "facebook_page_name": .string("Fanpage Cũ Tháng 10"),
                    "entry_type": .string("CLICK_TO_MESSENGER"),
                    "fb_campaign_name": .string("Camp KCN Quế Võ"),
                    "ad_name": .string("Tuyển Nam Nữ Đi Làm Ngay")
                ],
                capturedAt: "2026-10-27T08:00:00Z"
            ),
            CrmLeadSource(
                leadSourceId: "ls-organic-newer",
                sourceChannel: .facebook,
                rawContext: [
                    "page_ten": .string("Fanpage Mới Tháng 11"),
                    "entry_type": .string("ORGANIC_INBOX")
                ],
                capturedAt: "2026-10-28T09:00:00Z"
            )
        ]
        let ascHeaderAttr = CrmContract.resolveLeadDetailHeaderAttribution(
            cycle: detail.cycle,
            leadSources: ascOrderSources
        )
        XCTAssertEqual(ascHeaderAttr.fanpageName, "Fanpage Mới Tháng 11")
        XCTAssertEqual(ascHeaderAttr.adsHeadline, "Camp KCN Quế Võ · Tuyển Nam Nữ Đi Làm Ngay")

        // Fallback to cycle's latestFbCampaignName / latestAdName / latestAdId when leadSources have no ad fields
        let legacyFallbackDetail = try XCTUnwrap(CrmContract.parseLeadDetail([
            "ok": true,
            "data": [
                "cycle": [
                    "care_cycle_id": "cycle-legacy-2",
                    "contact_id": "c-2",
                    "source_channel_name": "Fanpage Cũ",
                    "latest_fb_campaign_name": "Chiến Dịch Tháng 9",
                    "latest_ad_name": "Quảng cáo KCN VSIP"
                ],
                "contact": ["contact_id": "c-2", "full_name": "Ứng Viên Cũ"],
                "lead_sources": []
            ]
        ]))
        let fallbackAttr = CrmContract.resolveLeadDetailHeaderAttribution(
            cycle: legacyFallbackDetail.cycle,
            leadSources: legacyFallbackDetail.leadSources
        )
        XCTAssertEqual(fallbackAttr.fanpageName, "Fanpage Cũ")
        XCTAssertEqual(fallbackAttr.adsHeadline, "Chiến Dịch Tháng 9 · Quảng cáo KCN VSIP")
    }

    // MARK: - PR #142 (Migrations #386–#389) Synchronization Tests

    func testPr142Sync_AlphanumericBankAccountValidationAcrossDirectEntryEditAndChangeProposals() throws {
        let expectedError = "Số tài khoản chỉ gồm chữ cái không dấu và chữ số (1–64 ký tự, không chứa dấu cách)."
        XCTAssertEqual(DirectEntryContract.invalidPaymentAccountMessageVi, expectedError)

        // 1. DirectEntryContract helpers: alphanumeric 1..64 allowed; spaces, accents, empty, >64 rejected
        let max64Alnum = String(repeating: "AB12", count: 16) // 64 chars
        let over64Alnum = max64Alnum + "Z" // 65 chars

        XCTAssertTrue(DirectEntryContract.isValidPaymentAccountNumber("AB12345678"))
        XCTAssertTrue(DirectEntryContract.isValidPaymentAccountNumber("0123456789"))
        XCTAssertTrue(DirectEntryContract.isValidPaymentAccountNumber("A"))
        XCTAssertTrue(DirectEntryContract.isValidPaymentAccountNumber(max64Alnum))
        XCTAssertNil(DirectEntryContract.validatePaymentAccountNumber("AB12345678"))
        XCTAssertNil(DirectEntryContract.validatePaymentAccountNumber("", allowEmpty: true))

        for invalid in ["", "   ", "AB 123456", "ÁB123456", "Đ123456", "AB-123456", "AB_123", over64Alnum] {
            XCTAssertFalse(
                DirectEntryContract.isValidPaymentAccountNumber(invalid),
                "Expected '\(invalid)' to be rejected"
            )
            XCTAssertEqual(
                DirectEntryContract.validatePaymentAccountNumber(invalid, allowEmpty: false),
                expectedError
            )
        }

        let sanitized = DirectEntryContract.sanitizePaymentAccountInput(
            " Áb 12-34_56\n" + String(repeating: "Z", count: 70)
        )
        XCTAssertEqual(sanitized.count, 64)
        XCTAssertTrue(sanitized.hasPrefix("b123456ZZZZ"))
        XCTAssertTrue(DirectEntryContract.isValidPaymentAccountNumber(sanitized))

        // 2. NewWorkerEntryDraft intake validation
        var draft = NewWorkerEntryDraft()
        draft.projectId = "proj-1"
        draft.duAn = "Samsung Bắc Ninh"
        draft.recruiterId = "11111111-2222-4333-8444-555555555555"
        draft.nguoiTuyen = "Nguyễn Tuyển Dụng"
        draft.laborTypeKey = "SEASONAL"
        draft.nganhNghe = "Thời vụ"
        draft.ngayVaoLam = "01/12/2026"
        draft.trangThai = "Đang làm"
        draft.soCccd = "034098001234"
        draft.lookupStatus = .notFound
        draft.hoTen = "Nguyễn Văn An"
        draft.nganHang = "Vietcombank"
        draft.bankAccountHolder = "NGUYEN VAN AN"
        draft.soTaiKhoan = "AB12345678"
        XCTAssertNil(draft.validateIntakeError(isLegacyMode: false))
        XCTAssertNil(draft.validateAndroidContractError())

        draft.soTaiKhoan = "AB 123456"
        XCTAssertEqual(draft.validateIntakeError(isLegacyMode: false), expectedError)
        XCTAssertEqual(draft.validateAndroidContractError(), expectedError)

        draft.soTaiKhoan = "ÁB123456"
        XCTAssertEqual(draft.validateIntakeError(isLegacyMode: false), expectedError)

        // 3. DirectEdit validation & Change-Request PAYMENT proposal builder
        let baseline = DirectEntryService.parseWorkerEntryDetail([
            "entry": [
                "id": "eeeeeeee-1111-4111-8111-111111111101",
                "version": 2,
                "project_id": "LUXSHARE-BG",
                "project_display": "Luxshare Bắc Giang",
                "first_work_date": "2026-12-01",
                "employee_code": "hrp-2026-000111",
                "recruiter_id": "11111111-2222-4333-8444-555555555555",
                "recruiter_display": "Trần Tuyển Dụng",
                "provider_type": "hrp",
                "labor_type": "SEASONAL",
                "display_name": "Nguyễn Văn An",
                "payment": [
                    "state": "provided",
                    "bank_id": "VCB",
                    "bank_name": "Vietcombank",
                    "account_number": "0011001234567",
                    "account_holder_name": "NGUYEN VAN AN"
                ],
                "employment_status": [
                    "status": "ON",
                    "effective_date": "2026-12-01",
                    "version": 1
                ]
            ]
        ])

        var form = DirectEntryService.buildDirectEditFormInput(from: baseline)
        form.soTaiKhoan = "AB12345678"
        form.chuTaiKhoan = "NGUYEN VAN AN"
        form.nganHang = "Vietcombank"
        XCTAssertTrue(DirectEntryService.validateDirectEditFormFields(baseline: baseline, input: form).isEmpty)

        let changeReqOk = DirectEntryService.buildChangeRequestPayloads(
            entryId: baseline.entryId,
            expectedVersion: baseline.version,
            baseline: baseline,
            input: form,
            reason: "Cập nhật số tài khoản chữ và số",
            idempotencyKey: "idem-alnum-bank-123456"
        )
        switch changeReqOk {
        case .success(let payloads, _):
            let paymentItem = try XCTUnwrap(
                payloads
                    .compactMap { ($0["items"] as? [[String: Any]])?.first }
                    .first(where: { ($0["target_kind"] as? String) == "PAYMENT" })
            )
            let proposal = try XCTUnwrap(paymentItem["proposal"] as? [String: Any])
            XCTAssertEqual(proposal["account_number"] as? String, "AB12345678")
        case .failure(let msg, _, _, _):
            XCTFail("Expected alphanumeric account_number to succeed, got failure: \(msg)")
        }

        for badAcct in ["AB 123456", "ÁB123456", over64Alnum] {
            var badForm = form
            badForm.soTaiKhoan = badAcct
            let fieldErrors = DirectEntryService.validateDirectEditFormFields(baseline: baseline, input: badForm)
            XCTAssertEqual(fieldErrors["account_number"], expectedError)

            let badChangeReq = DirectEntryService.buildChangeRequestPayloads(
                entryId: baseline.entryId,
                expectedVersion: baseline.version,
                baseline: baseline,
                input: badForm,
                reason: "Thử STK lỗi",
                idempotencyKey: "idem-bad-bank-123456"
            )
            if case .failure(let msg, _, _, _) = badChangeReq {
                XCTAssertEqual(msg, expectedError)
            } else {
                XCTFail("Expected buildChangeRequestPayloads to reject '\(badAcct)'")
            }
        }
    }

    func testPr142Sync_SalaryAdvanceRecentOffWorkersCreatorFilterBankQrDisbursementAndHistoryPreview() async throws {
        // 1. Workers OFF <= 31 days + worker_code (NLD-...) + Codable backward-compatible defaults
        let workersResp = SalaryAdvanceContract.parseProjectWorkersPage([
            "ok": true,
            "data": [
                "workers": [
                    [
                        "worker_entry_id": "w-on-1",
                        "employee_code": "hrp-2026-000101",
                        "worker_code": "NLD-0001234",
                        "display_name": "Nguyễn Đang Làm",
                        "employment_status": "ON",
                        "provider_type": "hrp",
                        "has_portrait": true,
                        "is_eligible": true,
                        "ineligible_reasons": [],
                        "bank_transfer_eligible": true
                    ],
                    [
                        "worker_entry_id": "w-off-recent",
                        "employee_code": "hrp-2026-000102",
                        "worker_code": "NLD-0005678",
                        "display_name": "Trần Vừa Nghỉ",
                        "employment_status": "OFF",
                        "off_leave_date": "2026-12-10",
                        "off_days_since_leave": 15,
                        "is_recent_off_eligible": true,
                        "provider_type": "hrp",
                        "has_portrait": true,
                        "is_eligible": true,
                        "ineligible_reasons": ["WORKER_STATUS_OFF"],
                        "bank_transfer_eligible": true
                    ],
                    [
                        "worker_entry_id": "w-off-old",
                        "employee_code": "hrp-2026-000103",
                        "worker_code": "NLD-0009999",
                        "display_name": "Lê Nghỉ Lâu",
                        "employment_status": "OFF",
                        "off_leave_date": "2026-10-01",
                        "off_days_since_leave": 85,
                        "is_recent_off_eligible": false,
                        "provider_type": "hrp",
                        "has_portrait": true,
                        "is_eligible": false,
                        "ineligible_reasons": ["WORKER_STATUS_OFF"],
                        "bank_transfer_eligible": false
                    ],
                    [
                        "worker_entry_id": "w-unconfirmed",
                        "display_name": "Phạm Chờ Xác Nhận",
                        "employment_status": "UNCONFIRMED",
                        "provider_type": "hrp"
                    ],
                    [
                        "worker_entry_id": "w-vendor",
                        "display_name": "Hoàng Vendor",
                        "employment_status": "ON",
                        "provider_type": "vendor"
                    ]
                ],
                "has_more": false
            ]
        ])

        let selectable = SalaryAdvanceContract.filterSelectableProjectWorkers(workersResp.workers)
        XCTAssertEqual(
            selectable.map(\.workerEntryId),
            ["w-on-1", "w-off-recent"],
            "OFF <= 31 days (is_recent_off_eligible = true) MUST remain visible while OFF > 31 days, UNCONFIRMED, and vendor remain hidden"
        )

        XCTAssertEqual(
            SalaryAdvanceContract.workerIneligibleReasonLabel("WORKER_STATUS_OFF"),
            "NLĐ đã nghỉ việc (OFF) quá 31 ngày"
        )

        let recentOffWorker = try XCTUnwrap(selectable.first(where: { $0.workerEntryId == "w-off-recent" }))
        XCTAssertEqual(recentOffWorker.workerCode, "NLD-0005678")
        XCTAssertEqual(recentOffWorker.offLeaveDate, "2026-12-10")
        XCTAssertEqual(recentOffWorker.offDaysSinceLeave, 15)
        XCTAssertTrue(recentOffWorker.isRecentOffEligible)

        let recentOffDesc = SalaryAdvanceContract.describeWorkerEligibility(recentOffWorker)
        XCTAssertTrue(recentOffDesc.isEligible)
        XCTAssertTrue(recentOffDesc.isWarningTone)
        XCTAssertEqual(recentOffDesc.statusLabel, "Đã nghỉ ≤ 31 ngày (nghỉ 10/12/2026)")
        XCTAssertNil(recentOffDesc.blockingMessage)

        // Search matching by worker_code (NLD-...)
        XCTAssertTrue(SalaryAdvanceContract.matchesWorkerSearchQuery(worker: recentOffWorker, query: "NLD-0005678"))
        XCTAssertTrue(SalaryAdvanceContract.matchesWorkerSearchQuery(worker: recentOffWorker, query: "0005678"))
        XCTAssertFalse(SalaryAdvanceContract.matchesWorkerSearchQuery(worker: recentOffWorker, query: "NLD-0009999"))

        // Codable backward compatibility when additive fields are omitted
        let legacyWorkerJson = #"{"worker_entry_id":"w-legacy","display_name":"NLĐ Cũ","employment_status":"ON","has_portrait":true,"is_eligible":true}"#
        let decodedLegacyWorker = try JSONDecoder().decode(SalaryAdvanceWorkerOption.self, from: Data(legacyWorkerJson.utf8))
        XCTAssertEqual(decodedLegacyWorker.workerEntryId, "w-legacy")
        XCTAssertNil(decodedLegacyWorker.workerCode)
        XCTAssertNil(decodedLegacyWorker.offLeaveDate)
        XCTAssertNil(decodedLegacyWorker.offDaysSinceLeave)
        XCTAssertFalse(decodedLegacyWorker.isRecentOffEligible)

        // 2. Context `accountant_projects`, `supervisory_projects`, `request_creators` + `created_by_user_id` query building
        let ctx = SalaryAdvanceContract.parseContextResponse([
            "ok": true,
            "data": [
                "is_project_accountant": true,
                "accountant_projects": [
                    ["project_id": "proj-1", "display_name": "Samsung Bắc Ninh"],
                    ["project_id": "proj-2", "display_name": "Luxshare Bắc Giang"]
                ],
                "request_creators": [
                    ["user_id": "pm-01", "display_name": "Nguyễn QLDA 01"],
                    ["user_id": "pm-02", "display_name": "Trần QLDA 02"]
                ]
            ]
        ])
        XCTAssertTrue(SalaryAdvanceContract.canOpenSalaryAdvanceWorkspace(ctx))
        XCTAssertEqual(SalaryAdvanceContract.defaultQueue(for: ctx), "ACCOUNTANT")
        XCTAssertEqual(ctx.filterableProjects.map(\.projectId), ["proj-1", "proj-2"])
        XCTAssertEqual(ctx.requestCreators.count, 2)
        XCTAssertEqual(ctx.requestCreators[0].userId, "pm-01")
        XCTAssertEqual(ctx.requestCreators[0].displayName, "Nguyễn QLDA 01")

        let supCtx = SalaryAdvanceContract.parseContextResponse([
            "ok": true,
            "data": [
                "is_supervisory_viewer": true,
                "supervisory_projects": [
                    ["project_id": "proj-sup-1", "display_name": "Foxconn Quang Châu"]
                ]
            ]
        ])
        XCTAssertTrue(SalaryAdvanceContract.canOpenSalaryAdvanceWorkspace(supCtx))
        XCTAssertEqual(SalaryAdvanceContract.defaultQueue(for: supCtx), "SUPERVISORY")
        XCTAssertEqual(supCtx.filterableProjects.map(\.projectId), ["proj-sup-1"])

        let queryWithCreator = SalaryAdvanceContract.buildListRequestsQueryItems(
            queue: "ACCOUNTANT",
            createdByUserId: "pm-01"
        )
        XCTAssertEqual(queryWithCreator.first(where: { $0.name == "created_by_user_id" })?.value, "pm-01")

        let queryAllCreators = SalaryAdvanceContract.buildListRequestsQueryItems(
            queue: "ACCOUNTANT",
            createdByUserId: "ALL"
        )
        XCTAssertNil(queryAllCreators.first(where: { $0.name == "created_by_user_id" }))

        // 3. `worker_bank_qr`, `CONFIRM_DISBURSED`, `DISBURSEMENT_CONFIRMED`, safe unknown event types, & history preview URL
        let detail = SalaryAdvanceContract.parseRequestDetail([
            "ok": true,
            "data": [
                "request": [
                    "request_id": "req-sa-389",
                    "project_id": "proj-1",
                    "project_display_name": "Samsung Bắc Ninh",
                    "worker_entry_id": "w-off-recent",
                    "worker_employee_code": "hrp-2026-000102",
                    "worker_code": "NLD-0005678",
                    "worker_display_name": "Trần Vừa Nghỉ",
                    "requested_amount_vnd": "1500000",
                    "payment_method": "BANK_TRANSFER",
                    "request_state": "APPROVED",
                    "evidence_review_state": "NOT_UPLOADED",
                    "version": 4,
                    "worker_bank_qr": [
                        "document_id": "doc-bankqr-77",
                        "version": 2,
                        "mime_type": "image/png",
                        "size_bytes": 184320
                    ],
                    "can_confirm_disbursed": true,
                    "disbursed_by_user_id": "acc-01",
                    "disbursed_by_display_name": "Lê Kế Toán",
                    "disbursed_at": "2026-12-25T08:30:00Z",
                    "disbursed_note": "Đã chuyển khoản VCB đợt sáng",
                    "allowed_actions": [
                        "can_upload_evidence": true,
                        "can_reject": true,
                        "can_confirm_disbursed": true
                    ]
                ],
                "events": [
                    [
                        "event_id": "ev-disb-1",
                        "event_seq": 1,
                        "event_type": "DISBURSEMENT_CONFIRMED",
                        "actor_user_id": "acc-01",
                        "actor_display_name": "Lê Kế Toán",
                        "actor_role": "PROJECT_ACCOUNTANT",
                        "to_request_state": "APPROVED",
                        "to_evidence_review_state": "NOT_UPLOADED",
                        "message_text": "Đã chuyển khoản VCB đợt sáng",
                        "created_at": "2026-12-25T08:30:00Z"
                    ],
                    [
                        "event_id": "ev-future-2",
                        "event_seq": 2,
                        "event_type": "FUTURE_AUDIT_EVENT_2027",
                        "actor_user_id": "sys",
                        "actor_display_name": "System",
                        "created_at": "2026-12-25T09:00:00Z"
                    ]
                ]
            ]
        ])

        let bankQr = try XCTUnwrap(detail.request.workerBankQr)
        XCTAssertEqual(bankQr.documentId, "doc-bankqr-77")
        XCTAssertEqual(bankQr.version, 2)
        XCTAssertEqual(bankQr.mimeType, "image/png")
        XCTAssertEqual(bankQr.sizeBytes, 184320)
        XCTAssertEqual(
            SalaryAdvanceContract.buildWorkerBankQrPreviewPath(requestId: "req-sa-389", documentId: bankQr.documentId),
            "/api/salary-advance/requests/req-sa-389/bank-qr?doc=doc-bankqr-77"
        )

        XCTAssertTrue(detail.request.canConfirmDisbursed)
        XCTAssertEqual(detail.request.disbursedByUserId, "acc-01")
        XCTAssertEqual(detail.request.disbursedByDisplayName, "Lê Kế Toán")
        XCTAssertEqual(detail.request.disbursedAt, "2026-12-25T08:30:00Z")
        XCTAssertEqual(detail.request.disbursedNote, "Đã chuyển khoản VCB đợt sáng")
        XCTAssertTrue(detail.request.allowedActions.canUploadEvidence)
        XCTAssertTrue(detail.request.allowedActions.canReject)

        XCTAssertEqual(detail.events.count, 2)
        XCTAssertEqual(SalaryAdvanceContract.eventTypeLabel("DISBURSEMENT_CONFIRMED"), "Xác nhận đã chi tiền")
        XCTAssertTrue(SalaryAdvanceContract.eventTypeIsSuccessTone("DISBURSEMENT_CONFIRMED"))
        XCTAssertEqual(detail.events[1].eventType, "FUTURE_AUDIT_EVENT_2027")
        XCTAssertEqual(SalaryAdvanceContract.eventTypeLabel("FUTURE_AUDIT_EVENT_2027"), "FUTURE_AUDIT_EVENT_2027")

        let unknownEventJson = #"{"event_id":"ev-unk-99","event_seq":3,"event_type":"UNKNOWN_FUTURE_TYPE_V3","created_at":"2026-12-25T10:00:00Z"}"#
        let decodedUnknownEvent = try JSONDecoder().decode(SalaryAdvanceEventItem.self, from: Data(unknownEventJson.utf8))
        XCTAssertEqual(decodedUnknownEvent.eventType, "UNKNOWN_FUTURE_TYPE_V3")

        // History items current_evidence_version & exact /[evidenceRef]/preview path
        let history = SalaryAdvanceContract.parseWorkerHistoryResponse([
            "ok": true,
            "data": [
                "worker_entry_id": "w-off-recent",
                "total_count": 2,
                "total_amount_vnd": "3000000",
                "items": [
                    [
                        "request_id": "SA-HIST-100",
                        "created_at": "2026-12-05T03:00:00Z",
                        "requested_amount_vnd": "1500000",
                        "payment_method": "CASH",
                        "request_state": "APPROVED",
                        "evidence_review_state": "REVIEWED",
                        "current_evidence_version": 2,
                        "evidence_kind": "CASH_HANDOVER_PHOTO"
                    ],
                    [
                        "request_id": "SA-HIST-101",
                        "created_at": "2026-12-12T03:00:00Z",
                        "requested_amount_vnd": "1500000",
                        "payment_method": "BANK_TRANSFER",
                        "request_state": "APPROVED",
                        "evidence_review_state": "NOT_UPLOADED"
                    ]
                ]
            ]
        ])
        XCTAssertEqual(history.items.count, 2)
        XCTAssertEqual(history.items[0].currentEvidenceVersion, 2)
        XCTAssertEqual(history.items[0].evidenceKind, "CASH_HANDOVER_PHOTO")
        XCTAssertNil(history.items[1].currentEvidenceVersion)
        XCTAssertEqual(
            SalaryAdvanceContract.buildEvidencePhotoPreviewPath(
                requestId: history.items[0].requestId,
                evidenceVersion: try XCTUnwrap(history.items[0].currentEvidenceVersion)
            ),
            "/api/salary-advance/requests/SA-HIST-100/evidence/2/preview"
        )

        // HTTP verification for CONFIRM_DISBURSED transition action & listRequests created_by_user_id
        let baseUrl = "https://sa-pr142-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(baseUrl)
        let saService = SalaryAdvanceService(httpClient: client)
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            if req.url?.path == "/api/salary-advance/requests" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"requests":[],"has_more":false}}"#)
            }
            if req.url?.path == "/api/salary-advance/requests/req-sa-389/actions" && req.httpMethod == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"request":{"request_id":"req-sa-389","request_state":"APPROVED","version":5,"can_confirm_disbursed":false,"disbursed_at":"2026-12-25T08:35:00Z"}}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false}"#)
        }

        _ = await saService.listRequests(queue: "ACCOUNTANT", createdByUserId: "pm-01")
        let listReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: { $0.url.contains("/api/salary-advance/requests?") })
        )
        XCTAssertTrue(listReq.url.contains("created_by_user_id=pm-01"))

        let confirmRes = await saService.submitTransitionAction(
            requestId: "req-sa-389",
            action: "CONFIRM_DISBURSED",
            expectedVersion: 4,
            messageText: "Đã chi tiền mặt cho QLDA",
            idempotencyKey: "idem-confirm-disb-0001"
        )
        guard case .success(let updatedDetail, _) = confirmRes else {
            XCTFail("Expected CONFIRM_DISBURSED to succeed")
            return
        }
        XCTAssertEqual(updatedDetail.request.version, 5)
        let actionReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.method == "POST" && $0.url.hasSuffix("/api/salary-advance/requests/req-sa-389/actions")
            })
        )
        XCTAssertEqual(Self.headerValue(actionReq.headers, name: "Idempotency-Key"), "idem-confirm-disb-0001")
        let actionBody = try XCTUnwrap(Self.parseJsonDictionary(actionReq.bodyString))
        XCTAssertEqual(actionBody["action"] as? String, "CONFIRM_DISBURSED")
        XCTAssertEqual(actionBody["expected_version"] as? Int, 4)
        XCTAssertEqual(actionBody["message_text"] as? String, "Đã chi tiền mặt cho QLDA")
        XCTAssertNil(actionBody["note"], "POST .../actions enforces strict allowedKeys and MUST NOT include 'note'")
        XCTAssertEqual(
            Set(actionBody.keys),
            Set(["action", "expected_version", "message_text", "idempotency_key"])
        )
    }

    func testPr142Sync_DirectEntryBankQrLeaveMetadataAdminDeleteEpisodeAndSelfApproverSkipReason() async throws {
        // 1. BANK_QR Document Type & strict JPEG/PNG <= 10 MiB validation (NO PDF)
        XCTAssertTrue(DirectEntryContract.allSupportedDocumentTypes.contains("BANK_QR"))
        XCTAssertEqual(
            DirectEntryContract.documentTypeLabelVi("BANK_QR"),
            "Ảnh mã QR nhận tiền (Bank / ZaloPay / MoMo)"
        )

        let validJpeg = Self.makeTinyJpegData()
        let validPng = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01])
        let fakePdfBytes = Data("%PDF-1.7 fake qr pdf".utf8)

        XCTAssertNil(
            DirectEntryContract.validateDocumentUpload(
                docType: "BANK_QR",
                mimeType: "image/jpeg",
                sizeBytes: validJpeg.count,
                rawData: validJpeg
            )
        )
        XCTAssertNil(
            DirectEntryContract.validateDocumentUpload(
                docType: "BANK_QR",
                mimeType: "image/png",
                sizeBytes: validPng.count,
                rawData: validPng
            )
        )

        let pdfMimeRejected = try XCTUnwrap(
            DirectEntryContract.validateDocumentUpload(
                docType: "BANK_QR",
                mimeType: "application/pdf",
                sizeBytes: fakePdfBytes.count,
                rawData: fakePdfBytes
            )
        )
        XCTAssertEqual(pdfMimeRejected.errorCode, "UNSUPPORTED_MEDIA_TYPE")

        let pdfMagicDisguisedRejected = try XCTUnwrap(
            DirectEntryContract.validateDocumentUpload(
                docType: "BANK_QR",
                mimeType: "image/jpeg",
                sizeBytes: fakePdfBytes.count,
                rawData: fakePdfBytes
            )
        )
        XCTAssertEqual(pdfMagicDisguisedRejected.errorCode, "UNSUPPORTED_MEDIA_TYPE")

        let oversizedRejected = try XCTUnwrap(
            DirectEntryContract.validateDocumentUpload(
                docType: "BANK_QR",
                mimeType: "image/png",
                sizeBytes: DirectEntryContract.bankQrMaxBytes + 1
            )
        )
        XCTAssertEqual(oversizedRejected.errorCode, "FILE_TOO_LARGE")

        let baseUrl = "https://de-pr142-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(baseUrl)
        let deService = DirectEntryService(httpClient: client)
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/entries/ep-388/documents" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "document_id": "doc-qr-1",
                      "entry_version": 3,
                      "upload": {
                        "url": "\(baseUrl)/r2-put/doc-qr-1"
                      }
                    }
                    """
                )
            }
            if path == "/r2-put/doc-qr-1" && method == "PUT" {
                return Self.makeJsonResponse(req, statusCode: 200, json: "{}")
            }
            if path == "/api/direct-entry/entries/ep-388/documents/doc-qr-1/finalize" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"entry_version":4}"#)
            }
            if path == "/api/direct-entry/entries/ep-388/admin-delete" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"result":{"deleted":true}}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false}"#)
        }

        // Upload service rejects PDF for BANK_QR with 0 HTTP requests
        let pdfAtt = LocalAttachmentItem(fileName: "qr.pdf", mimeType: "application/pdf", data: fakePdfBytes)
        let (pdfUploadRes, _) = await deService.uploadEntryDocumentAttachmentsWithVersion(
            entryIdUuid: "ep-388",
            docType: DirectEntryContract.docTypeBankQr,
            attachments: [pdfAtt],
            initialEntryVersion: 2
        )
        if case .failure(_, _, let code, _) = pdfUploadRes {
            XCTAssertEqual(code, "UNSUPPORTED_MEDIA_TYPE")
        } else {
            XCTFail("BANK_QR upload MUST reject PDF attachments")
        }
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty)

        // Upload service accepts single JPEG for BANK_QR
        let jpgAtt = LocalAttachmentItem(fileName: "bank-qr.jpg", mimeType: "image/jpeg", data: validJpeg)
        let (jpgUploadRes, nextVer) = await deService.uploadEntryDocumentAttachmentsWithVersion(
            entryIdUuid: "ep-388",
            docType: DirectEntryContract.docTypeBankQr,
            attachments: [jpgAtt],
            initialEntryVersion: 2
        )
        if case .success(let docId, _) = jpgUploadRes {
            XCTAssertEqual(docId, "doc-qr-1")
            XCTAssertEqual(nextVer, 4)
        } else {
            XCTFail("Valid JPEG BANK_QR upload should succeed")
        }

        // 2. Explicit `leave_date`, `leave_reason`, & `can_admin_delete_episode` decoding
        let offDetail = DirectEntryService.parseWorkerEntryDetail([
            "entry": [
                "id": "ep-388",
                "version": 4,
                "display_name": "Đặng Văn Nghỉ",
                "employment_status": [
                    "status": "OFF",
                    "effective_date": "2026-12-20",
                    "leave_date": "2026-12-20",
                    "leave_reason": "Về quê có việc gia đình",
                    "version": 2
                ],
                "can_admin_delete_episode": true,
                "documents": [
                    [
                        "document_id": "doc-qr-1",
                        "document_type": "BANK_QR",
                        "mime_type": "image/jpeg",
                        "version": 1
                    ]
                ]
            ]
        ])
        XCTAssertEqual(offDetail.employmentStatus, "OFF")
        XCTAssertEqual(offDetail.employmentLeaveDate, "2026-12-20")
        XCTAssertEqual(offDetail.leaveDate, "2026-12-20")
        XCTAssertEqual(offDetail.employmentLeaveReason, "Về quê có việc gia đình")
        XCTAssertEqual(offDetail.leaveReason, "Về quê có việc gia đình")
        XCTAssertTrue(offDetail.canAdminDeleteEpisode)
        let parsedQrDoc = try XCTUnwrap(offDetail.documents.first(where: { $0.documentType == "BANK_QR" }))
        XCTAssertEqual(
            parsedQrDoc.previewPath,
            "/api/direct-entry/entries/ep-388/documents/doc-qr-1/download"
        )

        let defaultDetail = DirectEntryService.parseWorkerEntryDetail(["entry": ["id": "ep-default"]])
        XCTAssertFalse(defaultDetail.canAdminDeleteEpisode)
        XCTAssertNil(defaultDetail.employmentLeaveDate)

        let directoryRow = MiniBiRepository.parseWorkerItem([
            "entry_id": "ep-388",
            "display_name": "Đặng Văn Nghỉ",
            "employment_status": [
                "status": "OFF",
                "leave_date": "2026-12-20",
                "leave_reason": "Về quê có việc gia đình"
            ],
            "can_admin_delete_episode": true
        ])
        XCTAssertTrue(directoryRow.canAdminDeleteEpisode)
        XCTAssertEqual(directoryRow.ngayNghiViec, "2026-12-20")
        XCTAssertEqual(directoryRow.lyDoNghi, "Về quê có việc gia đình")

        let defaultRow = MiniBiRepository.parseWorkerItem(["entry_id": "ep-default", "display_name": "NLĐ Bình Thường"])
        XCTAssertFalse(defaultRow.canAdminDeleteEpisode)

        // 3. BoD/Admin Episode Deletion (`POST /api/direct-entry/entries/{entryId}/admin-delete`) & 7 error mappings
        MockURLProtocol.resetRecordedUrls()
        let shortReasonRes = await deService.adminDeleteWorkerEpisode(
            entryId: "ep-388",
            expectedVersion: 4,
            reason: "ab"
        )
        if case .failure(let msg, _, let code, _) = shortReasonRes {
            XCTAssertEqual(code, "EPISODE_DELETE_REASON_INVALID")
            XCTAssertEqual(msg, "Vui lòng nhập lý do xóa đợt làm việc từ 3 đến 500 ký tự.")
        } else {
            XCTFail("Reason < 3 chars MUST be rejected before network call")
        }
        XCTAssertTrue(Self.recordedUrls(forBaseUrl: baseUrl).isEmpty)

        let deleteOk = await deService.adminDeleteWorkerEpisode(
            entryId: "ep-388",
            expectedVersion: 4,
            reason: "  Nhập trùng đợt làm việc tại dự án  ",
            idempotencyKey: "idem-ep-del-0001"
        )
        if case .success(let deleted, _) = deleteOk {
            XCTAssertTrue(deleted)
        } else {
            XCTFail("Valid adminDeleteWorkerEpisode request should succeed")
        }
        let delReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.method == "POST" && $0.url.hasSuffix("/api/direct-entry/entries/ep-388/admin-delete")
            })
        )
        let delBody = try XCTUnwrap(Self.parseJsonDictionary(delReq.bodyString))
        XCTAssertEqual(delBody["expected_version"] as? Int, 4)
        XCTAssertEqual(delBody["reason"] as? String, "Nhập trùng đợt làm việc tại dự án")
        XCTAssertEqual(delBody["idempotency_key"] as? String, "idem-ep-del-0001")

        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_HAS_SALARY_ADVANCES"],
            "Không thể xóa đợt làm việc đã phát sinh yêu cầu ứng lương."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_HAS_ACTIVE_LOAN"],
            "Không thể xóa đợt làm việc đang có điều động tăng cường hoạt động."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_HAS_PAYROLL_RECORDS"],
            "Không thể xóa đợt làm việc đã phát sinh dữ liệu chấm công hoặc bảng lương."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_DELETE_REASON_INVALID"],
            "Vui lòng nhập lý do xóa đợt làm việc từ 3 đến 500 ký tự."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_DELETE_FORBIDDEN"],
            "Bạn không có quyền xóa đợt làm việc này."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_ALREADY_DELETED"],
            "Đợt làm việc này đã được xóa trước đó."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_VERSION_CONFLICT"],
            "Dữ liệu đợt làm việc vừa thay đổi. Hệ thống đã tải lại phiên bản mới nhất."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_NOT_FOUND"],
            "Không tìm thấy đợt làm việc cần xóa hoặc đợt làm việc không còn tồn tại."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_NOT_SUBMITTED"],
            "Chỉ có thể xóa đợt làm việc đã hoàn tất gửi lên hệ thống."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_DELETE_INVALID_INPUT"],
            "Thông tin yêu cầu xóa đợt làm việc không hợp lệ. Vui lòng kiểm tra lại lý do xóa."
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["EPISODE_DELETE_UNAVAILABLE"],
            "Chức năng xóa đợt làm việc hiện chưa khả dụng. Vui lòng thử lại sau."
        )

        // 4. [P2] Approvals Self-Approver Skip Reason
        XCTAssertEqual(
            LeaveContract.leaveFallbackReasonLabel("SELF_REQUESTER_IS_APPROVER"),
            "Người đề xuất là cấp duyệt bước này"
        )
        XCTAssertEqual(
            BackendHttpClient.codeMessagesVi["SELF_REQUESTER_IS_APPROVER"],
            "Người đề xuất là cấp duyệt bước này"
        )
    }

    @MainActor
    func testPr142Sync_AssetHandoverPushRoutingHomeMyAssetsSummaryAndAssetHoldingsService() async throws {
        // 1. Home `my_assets_summary` decoding & Quick-Launch `"my-assets"`
        let homeSummaryRes = HomeService.parseHomeSummaryResponse([
            "ok": true,
            "data": [
                "today_vn": "2026-12-25",
                "actor": [
                    "app_user_id": "u-asset-1",
                    "display_name": "NV Tài Sản"
                ],
                "capabilities": [:],
                "my_assets_summary": [
                    "active_count": 3,
                    "unacknowledged_count": 1,
                    "total_estimated_value_vnd": 28_500_000
                ]
            ]
        ])
        guard case .success(let homeSummary, _) = homeSummaryRes else {
            XCTFail("Expected parseHomeSummaryResponse to succeed")
            return
        }
        let myAssets = try XCTUnwrap(homeSummary.myAssetsSummary)
        XCTAssertEqual(myAssets.activeCount, 3)
        XCTAssertEqual(myAssets.unacknowledgedCount, 1)
        XCTAssertEqual(myAssets.totalEstimatedValueVnd, 28_500_000, accuracy: 0.01)
        XCTAssertTrue(myAssets.hasVisibleAssetsOrPending)

        let homeWithoutAssetsRes = HomeService.parseHomeSummaryResponse([
            "ok": true,
            "data": [
                "today_vn": "2026-12-25",
                "actor": [
                    "app_user_id": "u-asset-1",
                    "display_name": "NV Tài Sản"
                ],
                "capabilities": [:]
            ]
        ])
        if case .success(let homeWithoutAssets, _) = homeWithoutAssetsRes {
            XCTAssertNil(homeWithoutAssets.myAssetsSummary)
        } else {
            XCTFail("Expected parseHomeSummaryResponse without my_assets_summary to succeed")
        }

        let myAssetsCatalogItem = try XCTUnwrap(HomeQuickLaunchStore.catalogById["my-assets"])
        XCTAssertEqual(myAssetsCatalogItem.shortLabel, "Tài sản của tôi")
        XCTAssertEqual(myAssetsCatalogItem.routeKind, .myAssetsSheet)
        XCTAssertTrue(
            HomeQuickLaunchStore.isCatalogEntryAllowed(
                entryId: "my-assets",
                capabilities: HomeCapabilitiesSummary()
            )
        )

        // 2. AssetHoldingsService JSON decoding (`person-holdings`, `acknowledge`, `notifications`) & Codable round-trip
        let baseUrl = "https://assets-pr142-\(UUID().uuidString.prefix(8).lowercased()).test"
        let activeHost = CrmInboxLocalReadStore.normalizeServerHost(baseUrl)
        let client = makeMockHttpClientForHost(baseUrl)
        let assetService = AssetHoldingsService(httpClient: client)

        let holdingsResponseJson = """
        {
          "ok": true,
          "data": {
            "person_id": "person-001",
            "active_holdings": [
              {
                "holding_id": "hold-unack-1",
                "asset_id": "asset-mac-01",
                "asset_code": "TS-IT-0001",
                "display_name": "MacBook Air M3 16GB",
                "asset_class": "PHYSICAL",
                "cost_category_code": "IT_LAPTOP",
                "warehouse_name": "Kho CNTT Hà Nội",
                "assigned_quantity": 1,
                "serial_or_imei": "C02XYZ9988",
                "unit_estimated_value_vnd": 26500000,
                "assigned_at": "2026-12-25T07:00:00Z",
                "assigned_by_display_name": "Phạm Quản Trị TS",
                "acknowledged_at": null,
                "handover_note": "Bàn giao kèm sạc 35W",
                "version": 2
              },
              {
                "holding_id": "hold-ack-2",
                "asset_id": "asset-sim-02",
                "asset_code": "TS-SIM-0045",
                "display_name": "SIM Hotline Tuyển dụng",
                "asset_class": "INTANGIBLE",
                "assigned_quantity": 1,
                "sim_phone_number": "0988112233",
                "sim_carrier": "Viettel",
                "account_identifier": "zalo-oa-seat-05",
                "seat_or_sub_identifier": "SEAT-05",
                "unit_estimated_value_vnd": 2000000,
                "assigned_at": "2026-12-01T02:00:00Z",
                "assigned_by_display_name": "Phạm Quản Trị TS",
                "acknowledged_at": "2026-12-01T02:30:00Z",
                "version": 3
              }
            ],
            "historical_holdings": [],
            "summary": {
              "active_count": 2,
              "unacknowledged_count": 1,
              "total_estimated_value_vnd": 28500000
            }
          }
        }
        """

        let notificationsResponseJson = """
        {
          "ok": true,
          "data": {
            "unread_count": 1,
            "items": [
              {
                "notification_id": "anotif-1",
                "event_type": "asset_handover_pending",
                "title": "Bàn giao tài sản mới",
                "body": "MacBook Air M3 16GB (TS-IT-0001) đang chờ bạn xác nhận.",
                "asset_id": "asset-mac-01",
                "asset_code": "TS-IT-0001",
                "holding_id": "hold-unack-1",
                "deep_link_path": "/assets?tab=my-holdings",
                "read_at": null,
                "created_at": "2026-12-25T07:00:05Z"
              }
            ]
          }
        }
        """

        // Verify Codable decoding directly on `data` slices
        let rootDict = try XCTUnwrap(Self.parseJsonDictionary(holdingsResponseJson))
        let dataObj = try XCTUnwrap(rootDict["data"])
        let dataSliceBytes = try JSONSerialization.data(withJSONObject: dataObj)
        let codableHoldings = try JSONDecoder().decode(AssetPersonHoldingsData.self, from: dataSliceBytes)
        XCTAssertEqual(codableHoldings.personId, "person-001")
        XCTAssertEqual(codableHoldings.activeHoldings.count, 2)
        XCTAssertFalse(codableHoldings.activeHoldings[0].isAcknowledged)
        XCTAssertTrue(codableHoldings.activeHoldings[1].isAcknowledged)
        XCTAssertEqual(codableHoldings.summary.unacknowledgedCount, 1)

        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/assets/person-holdings" && method == "GET" {
                return Self.makeJsonResponse(req, statusCode: 200, json: holdingsResponseJson)
            }
            if path == "/api/assets/asset-mac-01/acknowledge" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"acknowledged":true}}"#)
            }
            if path == "/api/assets/notifications" && method == "GET" {
                return Self.makeJsonResponse(req, statusCode: 200, json: notificationsResponseJson)
            }
            if path == "/api/assets/notifications" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{"updated":true}}"#)
            }
            if path == "/api/home/summary" && method == "GET" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"my_assets_summary":{"active_count":2,"unacknowledged_count":0,"total_estimated_value_vnd":28500000}}}"#
                )
            }
            return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"data":{}}"#)
        }

        let holdingsRes = await assetService.fetchPersonHoldings()
        guard case .success(let holdingsData, _) = holdingsRes else {
            XCTFail("fetchPersonHoldings should succeed")
            return
        }
        XCTAssertEqual(holdingsData.activeHoldings.count, 2)
        XCTAssertEqual(holdingsData.activeHoldings[0].serialOrImei, "C02XYZ9988")
        XCTAssertEqual(holdingsData.activeHoldings[1].simPhoneNumber, "0988112233")
        XCTAssertEqual(holdingsData.summary.unacknowledgedCount, 1)

        let ackRes = await assetService.acknowledgeHolding(
            assetId: "asset-mac-01",
            holdingId: "hold-unack-1",
            expectedVersion: 2,
            idempotencyKey: "idem-asset-ack-0001"
        )
        if case .success(let ackOk, _) = ackRes {
            XCTAssertTrue(ackOk)
        } else {
            XCTFail("acknowledgeHolding should succeed")
        }
        let ackReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.method == "POST" && $0.url.hasSuffix("/api/assets/asset-mac-01/acknowledge")
            })
        )
        XCTAssertEqual(Self.headerValue(ackReq.headers, name: "Idempotency-Key"), "idem-asset-ack-0001")
        let ackBody = try XCTUnwrap(Self.parseJsonDictionary(ackReq.bodyString))
        XCTAssertEqual(ackBody["holding_id"] as? String, "hold-unack-1")
        XCTAssertEqual(ackBody["expected_version"] as? Int, 2)

        let notifsRes = await assetService.fetchNotifications(limit: 30)
        guard case .success(let notifsData, _) = notifsRes else {
            XCTFail("fetchNotifications should succeed")
            return
        }
        XCTAssertEqual(notifsData.unreadCount, 1)
        XCTAssertEqual(notifsData.items.first?.notificationId, "anotif-1")
        XCTAssertFalse(notifsData.items.first?.isRead ?? true)

        _ = await assetService.markNotificationRead(notificationId: "anotif-1")
        _ = await assetService.markAllNotificationsRead()
        let notifPosts = Self.recordedRequests(forBaseUrl: baseUrl).filter {
            $0.method == "POST" && $0.url.hasSuffix("/api/assets/notifications")
        }
        XCTAssertEqual(notifPosts.count, 2)
        let markOneBody = try XCTUnwrap(Self.parseJsonDictionary(notifPosts[0].bodyString))
        XCTAssertEqual(markOneBody["notification_id"] as? String, "anotif-1")
        XCTAssertEqual(markOneBody["mark_all"] as? Bool, false)
        let markAllBody = try XCTUnwrap(Self.parseJsonDictionary(notifPosts[1].bodyString))
        XCTAssertEqual(markAllBody["mark_all"] as? Bool, true)

        // 3. APNs Push Routing (`asset_handover_pending` / `asset_handover_acknowledged` / `/assets` + `server_host` validation)
        let pendingPushInfo: [AnyHashable: Any] = [
            "aps": [
                "alert": [
                    "title": "Tài sản mới chờ xác nhận",
                    "body": "MacBook Air M3 16GB (TS-IT-0001)"
                ],
                "sound": "default"
            ],
            "event_type": "asset_handover_pending",
            "asset_id": "asset-mac-01",
            "asset_code": "TS-IT-0001",
            "holding_id": "hold-unack-1",
            "deep_link_path": "/assets?tab=my-holdings",
            "server_host": activeHost
        ]
        let parsedPending = try XCTUnwrap(AssetPushPayload.parse(userInfo: pendingPushInfo))
        XCTAssertEqual(parsedPending.eventType, .assetHandoverPending)
        XCTAssertEqual(parsedPending.assetId, "asset-mac-01")
        XCTAssertEqual(parsedPending.assetCode, "TS-IT-0001")
        XCTAssertEqual(parsedPending.holdingId, "hold-unack-1")
        XCTAssertEqual(parsedPending.deepLinkPath, "/assets?tab=my-holdings")
        XCTAssertEqual(parsedPending.serverHost, activeHost)
        XCTAssertNil(CrmPushPayload.parse(userInfo: pendingPushInfo), "Asset push MUST NOT be misclassified as CRM push")

        let ackPushInfo: [AnyHashable: Any] = [
            "aps": ["alert": "Đã xác nhận bàn giao TS-IT-0001"],
            "event_type": "asset_handover_acknowledged",
            "asset_id": "asset-mac-01",
            "server_host": activeHost
        ]
        XCTAssertEqual(AssetPushPayload.parse(userInfo: ackPushInfo)?.eventType, .assetHandoverAcknowledged)

        let deepLinkOnlyPush: [AnyHashable: Any] = [
            "aps": ["alert": "Kiểm tra tài sản đang giữ"],
            "deep_link_path": "/assets?tab=my-holdings",
            "server_host": activeHost
        ]
        XCTAssertEqual(AssetPushPayload.parse(userInfo: deepLinkOnlyPush)?.eventType, .assetDeepLink)

        let suiteName = "com.aistudio.minibi.push.assets.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }
        let bridge = MockPushNotificationBridge()
        let pushManager = PushNotificationManager(
            httpClient: client,
            keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.assets.\(UUID().uuidString)"),
            userDefaults: testDefaults,
            systemBridge: bridge
        )
        let remMgr = TaskReminderManager(
            userDefaults: testDefaults,
            storageKey: "push.assets.rem.\(UUID().uuidString)",
            scheduleSystemNotifications: false,
            playSystemAudioPreview: false
        )
        let vm = MiniBiViewModel(
            repository: MiniBiRepository(
                httpClient: client,
                keychain: KeychainStore(serviceName: "com.aistudio.minibi.push.assets.repo.\(UUID().uuidString)")
            ),
            directEntryService: DirectEntryService(httpClient: client),
            workReportsService: WorkReportsAndReportingService(httpClient: client),
            taskReminderManager: remMgr,
            draftStoreDefaults: testDefaults,
            assetHoldingsService: assetService,
            pushNotificationManager: pushManager
        )
        _ = client.setBaseUrl(baseUrl)
        vm.currentUser = MiniBiUser(id: "staff-asset-01", username: "nv.asset", fullName: "NV Tài Sản")
        vm.isAuthenticated = true

        // Mismatched server_host MUST be suppressed and ignored on tap
        var mismatchedInfo = pendingPushInfo
        mismatchedInfo["server_host"] = "other-env.hrpartner.test"
        XCTAssertEqual(pushManager.resolveWillPresentOptions(userInfo: mismatchedInfo), [])
        let mismatchedHandled = await pushManager.handleNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: mismatchedInfo
        )
        XCTAssertFalse(mismatchedHandled)
        XCTAssertFalse(vm.isMyAssetsSheetPresented)

        // Matching server_host presents foreground banner and routes notification tap directly to "Tài sản của tôi" sheet
        XCTAssertEqual(
            pushManager.resolveWillPresentOptions(userInfo: pendingPushInfo),
            [.banner, .list, .sound, .badge]
        )
        let matchedHandled = await pushManager.handleNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: pendingPushInfo
        )
        XCTAssertTrue(matchedHandled)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertTrue(vm.isMyAssetsSheetPresented)
        XCTAssertEqual(vm.myAssetsHighlightedHoldingId, "hold-unack-1")
        XCTAssertEqual(vm.myAssetsHighlightedAssetId, "asset-mac-01")
        XCTAssertEqual(vm.myAssetsHoldingsData?.activeHoldings.count, 2)
        XCTAssertEqual(vm.myAssetsNotificationsUnreadCount, 1)
        XCTAssertEqual(vm.totalNotificationBellBadgeCount, 1)

        // Foreground resume refreshes GET /api/assets/notifications and BoD pure viewer registers APNs device
        MockURLProtocol.resetRecordedUrls()
        await vm.handleAppForegrounded()
        XCTAssertTrue(
            Self.recordedUrls(forBaseUrl: baseUrl).contains(where: { $0.contains("/api/assets/notifications") }),
            "handleAppForegrounded() MUST refresh /api/assets/notifications"
        )
    }

    @MainActor
    func testPr142ReviewerFixes_EvidenceReviewPortraitLockUpdatingProfileBannerAssetsAndMultilineAdminDeleteReason() async throws {
        let strictReviewAllowedKeys: Set<String> = [
            "expected_version",
            "evidence_version",
            "decision",
            "evidence_kind",
            "expected_worker_portrait_document_id",
            "expected_worker_portrait_version",
            "note",
            "idempotency_key"
        ]

        // 1a. CASH_HANDOVER_PHOTO + REVIEWED locks worker portrait (and normalizes empty/"CASH_RECEIPT" -> "CASH_HANDOVER_PHOTO")
        let cashReviewed = try SalaryAdvanceContract.buildReviewEvidencePayload(
            expectedVersion: 5,
            evidenceVersion: 2,
            decision: "REVIEWED",
            evidenceKind: nil,
            expectedWorkerPortraitDocumentId: "doc-portrait-88",
            expectedWorkerPortraitVersion: 3,
            note: nil,
            idempotencyKey: "idem-ev-rev-cash-001"
        )
        XCTAssertEqual(Set(cashReviewed.keys), strictReviewAllowedKeys)
        XCTAssertEqual(cashReviewed["expected_version"] as? Int, 5)
        XCTAssertEqual(cashReviewed["evidence_version"] as? Int, 2)
        XCTAssertEqual(cashReviewed["decision"] as? String, "REVIEWED")
        XCTAssertEqual(cashReviewed["evidence_kind"] as? String, "CASH_HANDOVER_PHOTO")
        XCTAssertEqual(cashReviewed["expected_worker_portrait_document_id"] as? String, "doc-portrait-88")
        XCTAssertEqual(cashReviewed["expected_worker_portrait_version"] as? Int, 3)
        XCTAssertNotNil(cashReviewed["note"] as? NSNull)

        // Missing worker portrait on CASH_HANDOVER_PHOTO + REVIEWED fails early with SALARY_ADVANCE_WORKER_PORTRAIT_MISSING
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildReviewEvidencePayload(
                expectedVersion: 5,
                evidenceVersion: 2,
                decision: "REVIEWED",
                evidenceKind: "CASH_HANDOVER_PHOTO",
                expectedWorkerPortraitDocumentId: nil,
                expectedWorkerPortraitVersion: nil,
                note: nil,
                idempotencyKey: "idem-ev-rev-missing-p"
            )
        )

        // RETAKE_REQUIRED note is optional under BI PR #154 (#404), but still enforces max 1000 chars
        let cashRetakeBlank = try SalaryAdvanceContract.buildReviewEvidencePayload(
            expectedVersion: 5,
            evidenceVersion: 2,
            decision: "RETAKE_REQUIRED",
            evidenceKind: "CASH_HANDOVER_PHOTO",
            expectedWorkerPortraitDocumentId: "doc-portrait-88",
            expectedWorkerPortraitVersion: 3,
            note: "   ",
            idempotencyKey: "idem-ev-rev-retake-empty"
        )
        XCTAssertNotNil(cashRetakeBlank["note"] as? NSNull)
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildReviewEvidencePayload(
                expectedVersion: 5,
                evidenceVersion: 2,
                decision: "RETAKE_REQUIRED",
                evidenceKind: "CASH_HANDOVER_PHOTO",
                expectedWorkerPortraitDocumentId: "doc-portrait-88",
                expectedWorkerPortraitVersion: 3,
                note: String(repeating: "A", count: 1001),
                idempotencyKey: "idem-ev-rev-retake-long"
            )
        )
        let cashRetake = try SalaryAdvanceContract.buildReviewEvidencePayload(
            expectedVersion: 5,
            evidenceVersion: 2,
            decision: "RETAKE_REQUIRED",
            evidenceKind: "CASH_RECEIPT",
            expectedWorkerPortraitDocumentId: "doc-portrait-88",
            expectedWorkerPortraitVersion: 3,
            note: "Ảnh bị mờ mặt NLĐ, vui lòng chụp lại rõ nét",
            idempotencyKey: "idem-ev-rev-retake-ok"
        )
        XCTAssertEqual(cashRetake["evidence_kind"] as? String, "CASH_HANDOVER_PHOTO")
        XCTAssertEqual(cashRetake["decision"] as? String, "RETAKE_REQUIRED")
        XCTAssertEqual(cashRetake["note"] as? String, "Ảnh bị mờ mặt NLĐ, vui lòng chụp lại rõ nét")

        // 1b. BANK_TRANSFER_RECEIPT MUST send explicit NSNull() (`null`) for BOTH portrait lock fields even if portrait is present!
        let bankReceiptReviewed = try SalaryAdvanceContract.buildReviewEvidencePayload(
            expectedVersion: 6,
            evidenceVersion: 1,
            decision: "REVIEWED",
            evidenceKind: "BANK_TRANSFER_RECEIPT",
            expectedWorkerPortraitDocumentId: "doc-portrait-should-be-null",
            expectedWorkerPortraitVersion: 9,
            note: "Bill chuyển khoản VCB khớp số tiền",
            idempotencyKey: "idem-ev-rev-bank-001"
        )
        XCTAssertEqual(Set(bankReceiptReviewed.keys), strictReviewAllowedKeys)
        XCTAssertEqual(bankReceiptReviewed["evidence_kind"] as? String, "BANK_TRANSFER_RECEIPT")
        XCTAssertNotNil(bankReceiptReviewed["expected_worker_portrait_document_id"] as? NSNull)
        XCTAssertNotNil(bankReceiptReviewed["expected_worker_portrait_version"] as? NSNull)

        // 1c. REJECT (optional, max 1000), REQUEST_INFO (optional, max 2000), and image/webp rejection
        let rejectBlank = try SalaryAdvanceContract.buildTransitionActionPayload(
            action: "REJECT",
            expectedVersion: 2,
            messageText: "",
            idempotencyKey: "idem-rej-empty-01"
        )
        XCTAssertNotNil(rejectBlank["message_text"] as? NSNull)
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildTransitionActionPayload(
                action: "REJECT",
                expectedVersion: 2,
                messageText: String(repeating: "R", count: 1001),
                idempotencyKey: "idem-rej-long-01"
            )
        )
        let infoBlank = try SalaryAdvanceContract.buildTransitionActionPayload(
            action: "REQUEST_INFO",
            expectedVersion: 2,
            messageText: "   ",
            idempotencyKey: "idem-info-empty-01"
        )
        XCTAssertNotNil(infoBlank["message_text"] as? NSNull)
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildTransitionActionPayload(
                action: "REQUEST_INFO",
                expectedVersion: 2,
                messageText: String(repeating: "I", count: 2001),
                idempotencyKey: "idem-info-long-01"
            )
        )
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildReserveEvidenceUploadPayload(
                expectedVersion: 2,
                mimeType: "image/webp",
                sizeBytes: 1024,
                sha256: String(repeating: "a", count: 64),
                captionNote: nil,
                idempotencyKey: "idem-webp-reject-01"
            )
        )

        // 1d. End-to-end HTTP POST /api/salary-advance/requests/{id}/evidence/review + multiline admin-delete reason
        let baseUrl = "https://rev-pr142-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(baseUrl)
        let saService = SalaryAdvanceService(httpClient: client)
        let deService = DirectEntryService(httpClient: client)
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/salary-advance/requests/req-bank-77/evidence/review" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"request":{"request_id":"req-bank-77","request_state":"APPROVED","evidence_review_state":"REVIEWED","version":7}}}"#
                )
            }
            if path == "/api/direct-entry/entries/ep-multiline-1/admin-delete" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"result":{"deleted":true}}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false}"#)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let reviewRes = await saService.reviewEvidence(
            requestId: "req-bank-77",
            expectedVersion: 6,
            evidenceVersion: 1,
            decision: "REVIEWED",
            evidenceKind: "BANK_TRANSFER_RECEIPT",
            expectedWorkerPortraitDocumentId: "doc-portrait-ignored",
            expectedWorkerPortraitVersion: 4,
            note: "Đã đối chiếu bill CK",
            idempotencyKey: "idem-http-ev-rev-77"
        )
        guard case .success(let reviewedDetail, _) = reviewRes else {
            XCTFail("Expected reviewEvidence HTTP call to succeed")
            return
        }
        XCTAssertEqual(reviewedDetail.request.evidenceReviewState, "REVIEWED")
        XCTAssertEqual(reviewedDetail.request.version, 7)
        let revReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.method == "POST" && $0.url.hasSuffix("/api/salary-advance/requests/req-bank-77/evidence/review")
            })
        )
        XCTAssertEqual(Self.headerValue(revReq.headers, name: "Idempotency-Key"), "idem-http-ev-rev-77")
        let revJson = try XCTUnwrap(Self.parseJsonDictionary(revReq.bodyString))
        XCTAssertEqual(Set(revJson.keys), strictReviewAllowedKeys)
        XCTAssertEqual(revJson["evidence_kind"] as? String, "BANK_TRANSFER_RECEIPT")
        XCTAssertNotNil(revJson["expected_worker_portrait_document_id"] as? NSNull)
        XCTAssertNotNil(revJson["expected_worker_portrait_version"] as? NSNull)

        // 2. HomeSummaryPayload.updatingProfileBanner MUST preserve non-nil myAssetsSummary + BoD quick-launch & supervisory capability
        let summaryWithBannerRes = HomeService.parseHomeSummaryResponse([
            "ok": true,
            "data": [
                "today_vn": "2026-12-25",
                "actor": ["app_user_id": "u-1", "display_name": "NV Test"],
                "capabilities": [:],
                "profile_banner": [
                    "profile_state": "INCOMPLETE",
                    "read_only": false,
                    "href": "/profile",
                    "missing_fields": ["job_title"],
                    "missing_count": 1,
                    "is_complete": false,
                    "person_id": "p-1",
                    "employee_code": "HRP-001"
                ],
                "my_assets_summary": [
                    "active_count": 4,
                    "unacknowledged_count": 2,
                    "total_estimated_value_vnd": 42_000_000
                ]
            ]
        ])
        guard case .success(let initialSummary, _) = summaryWithBannerRes else {
            XCTFail("Expected parseHomeSummaryResponse with profile_banner + my_assets_summary to succeed")
            return
        }
        let updatedSummary = initialSummary.updatingProfileBanner(jobTitle: "Kế toán dự án", missingFields: [])
        let preservedAssets = try XCTUnwrap(updatedSummary.myAssetsSummary, "updatingProfileBanner MUST preserve myAssetsSummary")
        XCTAssertEqual(preservedAssets.activeCount, 4)
        XCTAssertEqual(preservedAssets.unacknowledgedCount, 2)
        XCTAssertEqual(preservedAssets.totalEstimatedValueVnd, 42_000_000, accuracy: 0.01)
        XCTAssertEqual(updatedSummary.profileBanner?.jobTitle, "Kế toán dự án")
        XCTAssertTrue(HomeQuickLaunchStore.coldStartByCard[.cardBod0Pii]?.contains("salary-advances") == true)

        let supClient = makeMockHttpClientForHost(baseUrl)
        let supVm = MiniBiViewModel(
            repository: MiniBiRepository(
                httpClient: supClient,
                keychain: KeychainStore(serviceName: "com.aistudio.minibi.sup.\(UUID().uuidString)")
            ),
            directEntryService: DirectEntryService(httpClient: supClient),
            workReportsService: WorkReportsAndReportingService(httpClient: supClient)
        )
        supVm.currentUser = MiniBiUser(
            id: "u-sup-01",
            username: "sup.01",
            fullName: "Supervisory Viewer",
            permissions: ["salary_advance_supervisory_viewer"]
        )
        supVm.isAuthenticated = true
        XCTAssertTrue(supVm.canShowSalaryAdvanceEntryButton)

        // 3. Multiline / control-char normalization in adminDeleteWorkerEpisode reason
        let rawMultilineReason = "  Nhập trùng\nđợt làm việc\r\ntại\tKCN VSIP\u{0007}  "
        XCTAssertEqual(
            DirectEntryContract.normalizeEpisodeDeleteReason(rawMultilineReason),
            "Nhập trùng đợt làm việc tại KCN VSIP"
        )
        let delMultiRes = await deService.adminDeleteWorkerEpisode(
            entryId: "ep-multiline-1",
            expectedVersion: 2,
            reason: rawMultilineReason,
            idempotencyKey: "idem-ep-multi-01"
        )
        if case .success(let deleted, _) = delMultiRes {
            XCTAssertTrue(deleted)
        } else {
            XCTFail("Multiline adminDeleteWorkerEpisode reason should normalize cleanly and succeed")
        }
        let multiDelReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.method == "POST" && $0.url.hasSuffix("/api/direct-entry/entries/ep-multiline-1/admin-delete")
            })
        )
        let multiDelJson = try XCTUnwrap(Self.parseJsonDictionary(multiDelReq.bodyString))
        let sentReason = try XCTUnwrap(multiDelJson["reason"] as? String)
        XCTAssertEqual(sentReason, "Nhập trùng đợt làm việc tại KCN VSIP")
        XCTAssertFalse(sentReason.unicodeScalars.contains(where: { $0.value <= 0x001F || ($0.value >= 0x007F && $0.value <= 0x009F) }))
    }

    @MainActor
    func testPr145Sync_RecruitmentHotlineFallbackProjectCustomerNameAndOperationalLightboxTransform() throws {
        // 1. Hotline constant & project switcher auto-updating customerName
        XCTAssertEqual(RecruitmentPostContract.defaultSupportHotline, "0366 060 116")

        let ctx = makeIsolatedAppContext(scopePrefix: "pr145.rec.lightbox")
        defer { ctx.cleanup() }
        let vm = ctx.viewModel
        vm.currentUser = MiniBiUser(id: "u-pm", username: "pm.145", fullName: "QLDA 145")
        vm.isAuthenticated = true
        vm.recruitmentPostContext = RecruitmentPostContext(
            canCreate: true,
            managedProjects: [
                RecruitmentPostProjectSummary(projectId: "proj-lux", displayName: "Luxshare Bắc Giang"),
                RecruitmentPostProjectSummary(projectId: "proj-fox", displayName: "Foxconn Quang Châu")
            ],
            filterProjects: [],
            provinces: [RecruitmentPostProvinceOption(provinceId: "p-bg", provinceCode: "BG", displayName: "Bắc Giang", active: true)],
            industrialParks: [RecruitmentPostIndustrialParkOption(industrialParkId: "ip-qc", industrialParkCode: "QC", provinceId: "p-bg", displayName: "KCN Quang Châu", active: true)],
            laborTypes: [RecruitmentPostLaborTypeOption(laborTypeKey: "THOI_VU", displayName: "Thời vụ", active: true)],
            actorPhone: nil,
            hasActorPhoneField: true
        )
        vm.openCreateRecruitmentPostEditor()
        XCTAssertEqual(vm.recruitmentPostEditorDraft.managerPhone, "0366 060 116")
        XCTAssertEqual(vm.recruitmentPostEditorDraft.customerName, "Luxshare Bắc Giang")

        vm.selectRecruitmentPostEditorProject("proj-fox")
        XCTAssertEqual(vm.recruitmentPostEditorProjectId, "proj-fox")
        XCTAssertEqual(vm.recruitmentPostEditorDraft.customerName, "Foxconn Quang Châu")

        // 2. Operational Lightbox Transform (`1x–4x` clamp, `0 -> 90 -> 180 -> 270 -> 0` rotation, double-tap, reset)
        var t = HrpImageLightboxTransform()
        XCTAssertTrue(t.isDefault)
        XCTAssertEqual(t.zoomScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(t.rotationDegrees, 0)
        XCTAssertEqual(t.panOffset, .zero)

        XCTAssertEqual(HrpImageLightboxTransform.clampZoom(0.2), 1.0, accuracy: 0.0001)
        XCTAssertEqual(HrpImageLightboxTransform.clampZoom(6.5), 4.0, accuracy: 0.0001)
        XCTAssertEqual(HrpImageLightboxTransform.clampZoom(.nan), 1.0, accuracy: 0.0001)

        t.rotate90()
        XCTAssertEqual(t.rotationDegrees, 90)
        XCTAssertFalse(t.isDefault)
        t.rotate90()
        XCTAssertEqual(t.rotationDegrees, 180)
        t.rotate90()
        XCTAssertEqual(t.rotationDegrees, 270)
        t.rotate90()
        XCTAssertEqual(t.rotationDegrees, 0)

        t.toggleDoubleTapZoom()
        XCTAssertEqual(t.zoomScale, 2.0, accuracy: 0.0001)
        t.setPanOffset(CGSize(width: 45, height: -30))
        XCTAssertEqual(t.panOffset.width, 45, accuracy: 0.0001)
        XCTAssertEqual(t.panOffset.height, -30, accuracy: 0.0001)

        t.setZoom(10.0)
        XCTAssertEqual(t.zoomScale, 4.0, accuracy: 0.0001)
        t.setZoom(0.5)
        XCTAssertEqual(t.zoomScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(t.panOffset, .zero, "Returning zoom to 1x MUST reset panOffset to .zero")

        t.zoomIn()
        XCTAssertEqual(t.zoomScale, 1.5, accuracy: 0.0001)
        t.rotate90()
        t.setPanOffset(CGSize(width: 20, height: 15))
        XCTAssertFalse(t.isDefault)

        t.reset()
        XCTAssertTrue(t.isDefault)
        XCTAssertEqual(t.zoomScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(t.rotationDegrees, 0)
        XCTAssertEqual(t.panOffset, .zero)
    }

    // MARK: - BI PR #154 (1cb9fc97) Nhóm 1 Sync Tests

    func testPr154Sync_SalaryAdvanceOptionalContentAndReasons() throws {
        // 1. Create payload allows blank `initial_content` -> "", still rejects > 2000 chars
        let blankCreate = try SalaryAdvanceContract.buildCreateRequestPayload(
            projectId: "proj-154",
            workerEntryId: "w-154",
            requestedAmountRaw: "1000000",
            paymentMethod: "CASH",
            initialContent: "   ",
            idempotencyKey: "idem-create-blank-154"
        )
        XCTAssertEqual(blankCreate["initial_content"] as? String, "")
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildCreateRequestPayload(
                projectId: "proj-154",
                workerEntryId: "w-154",
                requestedAmountRaw: "1000000",
                paymentMethod: "CASH",
                initialContent: String(repeating: "C", count: 2001),
                idempotencyKey: "idem-create-long-154"
            )
        )

        // 2. All transition actions accept blank `message_text` -> NSNull(), enforcing max lengths
        for action in ["REQUEST_INFO", "PROVIDE_INFO", "REJECT", "WITHDRAW", "APPROVE", "CONFIRM_DISBURSED"] {
            let payload = try SalaryAdvanceContract.buildTransitionActionPayload(
                action: action,
                expectedVersion: 3,
                messageText: "  ",
                idempotencyKey: "idem-tr-\(action.lowercased())"
            )
            XCTAssertEqual(payload["action"] as? String, action)
            XCTAssertNotNil(payload["message_text"] as? NSNull, "\(action) should send null for blank note")
        }
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildTransitionActionPayload(
                action: "PROVIDE_INFO",
                expectedVersion: 3,
                messageText: String(repeating: "P", count: 2001),
                idempotencyKey: "idem-pi-too-long"
            )
        )
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildTransitionActionPayload(
                action: "CONFIRM_DISBURSED",
                expectedVersion: 3,
                messageText: String(repeating: "D", count: 1001),
                idempotencyKey: "idem-cd-too-long"
            )
        )

        // 3. Review evidence note optional for both REVIEWED and RETAKE_REQUIRED
        let blankReviewed = try SalaryAdvanceContract.buildReviewEvidencePayload(
            expectedVersion: 4,
            evidenceVersion: 1,
            decision: "REVIEWED",
            evidenceKind: "BANK_TRANSFER_RECEIPT",
            expectedWorkerPortraitDocumentId: nil,
            expectedWorkerPortraitVersion: nil,
            note: "",
            idempotencyKey: "idem-rev-blank-ok"
        )
        XCTAssertNotNil(blankReviewed["note"] as? NSNull)
    }

    func testPr154Sync_SalaryAdvanceDisbursementUiStateHideOutsideBiAndApprovedHistory() throws {
        // 1. Active filter list hides HANDLED_EXTERNALLY, while historical label is preserved
        XCTAssertFalse(
            SalaryAdvanceContract.requestStateFilterOptions.contains(where: { $0.key == "HANDLED_EXTERNALLY" })
        )
        XCTAssertEqual(SalaryAdvanceContract.requestStateShortLabel("HANDLED_EXTERNALLY"), "Xử lý ngoài BI")
        XCTAssertEqual(SalaryAdvanceContract.eventTypeLabel("HANDLED_EXTERNALLY_MARKED"), "Đánh dấu xử lý ngoài hệ thống")

        // 2. resolveTransitionDisbursementUiState mirrors BI `salary-advance-ui-model.ts`
        let confirmUnchecked = SalaryAdvanceContract.resolveTransitionDisbursementUiState(
            action: "CONFIRM_DISBURSED",
            paymentMethod: "BANK_TRANSFER",
            canDisburse: true,
            confirmDisbursedChecked: false,
            selectedFileCount: 0,
            remainingEvidenceSlots: 5,
            defaultSubmitLabel: "Xác nhận đã chi tiền"
        )
        XCTAssertTrue(confirmUnchecked.showDisbursementSection)
        XCTAssertTrue(confirmUnchecked.requireDisbursedCheckboxToSubmit)
        XCTAssertTrue(confirmUnchecked.submitBlockedByCheckbox)
        XCTAssertFalse(confirmUnchecked.uploadButtonEnabled)
        XCTAssertEqual(confirmUnchecked.uploadSectionLabel, "Bill chuyển khoản hoặc Phiếu chi (tùy chọn)")

        let confirmCheckedWithFiles = SalaryAdvanceContract.resolveTransitionDisbursementUiState(
            action: "CONFIRM_DISBURSED",
            paymentMethod: "CASH",
            canDisburse: true,
            confirmDisbursedChecked: true,
            selectedFileCount: 2,
            remainingEvidenceSlots: 5,
            defaultSubmitLabel: "Xác nhận đã chi tiền"
        )
        XCTAssertFalse(confirmCheckedWithFiles.submitBlockedByCheckbox)
        XCTAssertTrue(confirmCheckedWithFiles.uploadButtonEnabled)
        XCTAssertEqual(confirmCheckedWithFiles.uploadSectionLabel, "Phiếu chi hoặc Bill chuyển khoản (tùy chọn)")
        XCTAssertEqual(confirmCheckedWithFiles.submitLabel, "Xác nhận đã chi & Tải chứng từ")

        // Strict role separation (#405): Project Accountant who is NOT Disbursing Accountant sees no inline disburse section on APPROVE
        let approveNonDisburser = SalaryAdvanceContract.resolveTransitionDisbursementUiState(
            action: "APPROVE",
            paymentMethod: "BANK_TRANSFER",
            canDisburse: false,
            confirmDisbursedChecked: false,
            selectedFileCount: 0,
            remainingEvidenceSlots: 5,
            defaultSubmitLabel: "Chấp thuận yêu cầu"
        )
        XCTAssertFalse(approveNonDisburser.showDisbursementSection)
        XCTAssertFalse(approveNonDisburser.submitBlockedByCheckbox)

        let approveDisburserWithFile = SalaryAdvanceContract.resolveTransitionDisbursementUiState(
            action: "APPROVE",
            paymentMethod: "BANK_TRANSFER",
            canDisburse: true,
            confirmDisbursedChecked: true,
            selectedFileCount: 1,
            remainingEvidenceSlots: 5,
            defaultSubmitLabel: "Chấp thuận yêu cầu"
        )
        XCTAssertTrue(approveDisburserWithFile.showDisbursementSection)
        XCTAssertFalse(approveDisburserWithFile.requireDisbursedCheckboxToSubmit)
        XCTAssertEqual(approveDisburserWithFile.submitLabel, "Chấp thuận, Xác nhận chi & Tải chứng từ")

        // 3. `is_disbursing_accountant`, `is_qr_only`, and `qualifying_rule = "APPROVED"`
        let ctx = SalaryAdvanceContract.parseContextResponse([
            "data": [
                "app_user_id": "u-disb",
                "display_name": "Kế toán chi tiền",
                "is_project_manager": false,
                "is_project_accountant": false,
                "is_disbursing_accountant": true,
                "is_supervisory_viewer": false
            ]
        ])
        XCTAssertTrue(ctx.isDisbursingAccountant)
        XCTAssertTrue(SalaryAdvanceContract.canOpenSalaryAdvanceWorkspace(ctx))
        XCTAssertEqual(SalaryAdvanceContract.availableQueues(for: ctx).first?.key, "ACCOUNTANT")
        XCTAssertEqual(SalaryAdvanceContract.availableQueues(for: ctx).first?.label, "Chi tiền & Up bill")

        let workersPage = SalaryAdvanceContract.parseProjectWorkersPage([
            "data": [
                "project_id": "proj-qr",
                "workers": [
                    [
                        "worker_entry_id": "w-qr-1",
                        "employee_code": "hrp-qr-1",
                        "display_name": "Trần Mã QR",
                        "is_eligible": true,
                        "bank_transfer_eligible": true,
                        "bank_account": [
                            "has_bank_account": false,
                            "is_self_owned": true,
                            "is_qr_only": true
                        ],
                        "advance_30d_summary": [
                            "window_days": 30,
                            "qualifying_rule": "APPROVED",
                            "total_count": 3,
                            "total_amount_vnd": "4500000"
                        ]
                    ]
                ]
            ]
        ])
        let qrWorker = try XCTUnwrap(workersPage.workers.first)
        XCTAssertEqual(qrWorker.bankAccount?.isQrOnly, true)
        XCTAssertEqual(qrWorker.advance30dSummary?.qualifyingRule, "APPROVED")
        XCTAssertTrue(SalaryAdvanceContract.describeWorkerBankTransferEligibility(qrWorker).statusLabel.contains("BANK_QR"))

        let hist = SalaryAdvanceContract.parseWorkerHistoryResponse([
            "data": [
                "worker_entry_id": "w-qr-1",
                "qualifying_rule": "APPROVED",
                "total_count": 2,
                "total_amount_vnd": "3000000",
                "items": []
            ]
        ])
        XCTAssertEqual(hist.qualifyingRule, "APPROVED")
        XCTAssertTrue(SalaryAdvanceContract.historyQualifyingRuleDescription(hist.qualifyingRule).contains("APPROVED"))
    }

    func testPr154Sync_SalaryAdvanceQuickBankAccountValidationPatchAndBankQrFallback() throws {
        // 1. Catalog bank patch -> `patch.payment` with `bank_id` and `bank_name: NSNull()`
        let catalogPatch = try SalaryAdvanceContract.buildQuickBankPrivilegedEditPatch(
            bankId: "VCB",
            customBankName: "",
            accountNumber: " 99MM 25362M123 ",
            accountHolderName: "  Nguyễn Văn A  "
        )
        let paymentCat = try XCTUnwrap(catalogPatch["payment"] as? [String: Any])
        XCTAssertEqual(paymentCat["state"] as? String, "provided")
        XCTAssertEqual(paymentCat["bank_id"] as? String, "VCB")
        XCTAssertNotNil(paymentCat["bank_name"] as? NSNull)
        XCTAssertEqual(paymentCat["account_number"] as? String, "99MM25362M123")
        XCTAssertEqual(paymentCat["account_holder_name"] as? String, "Nguyễn Văn A")

        // 2. Custom bank patch -> `bank_id: NSNull()` and `bank_name: "ZaloPay"`
        let customPatch = try SalaryAdvanceContract.buildQuickBankPrivilegedEditPatch(
            bankId: "__OTHER__",
            customBankName: "ZaloPay",
            accountNumber: "19031234567890",
            accountHolderName: "Trần Thị B"
        )
        let paymentCustom = try XCTUnwrap(customPatch["payment"] as? [String: Any])
        XCTAssertNotNil(paymentCustom["bank_id"] as? NSNull)
        XCTAssertEqual(paymentCustom["bank_name"] as? String, "ZaloPay")

        // 3. Rejects diacritics / symbols / empty holder / missing bank
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildQuickBankPrivilegedEditPatch(
                bankId: "VCB",
                customBankName: "",
                accountNumber: "123-456-Đ",
                accountHolderName: "Nguyễn Văn A"
            )
        )
        XCTAssertThrowsError(
            try SalaryAdvanceContract.buildQuickBankPrivilegedEditPatch(
                bankId: "",
                customBankName: "",
                accountNumber: "12345678",
                accountHolderName: "Nguyễn Văn A"
            )
        )

        // 4. Fallback bank-transfer message mentions STK & BANK_QR
        let missingBankWorker = SalaryAdvanceWorkerOption(
            workerEntryId: "w-no-bank",
            employeeCode: "hrp-nb-1",
            displayName: "Lê Chưa Có STK",
            bankTransferEligible: false,
            bankIneligibleReason: "BANK_ACCOUNT_MISSING"
        )
        let bankDesc = SalaryAdvanceContract.describeWorkerBankTransferEligibility(missingBankWorker)
        XCTAssertFalse(bankDesc.canUseBankTransfer)
        let msg = try XCTUnwrap(bankDesc.blockingMessage)
        XCTAssertTrue(msg.contains("STK"))
        XCTAssertTrue(msg.contains("BANK_QR"))
    }

    func testPr154Sync_LeaveApprovalAdvancedFiltersAndEmployeeHistoryEndpoint() async throws {
        // 1. Strict query key check for `/api/leave/approvals`
        let allowedApprovalKeys: Set<String> = ["status", "limit", "offset", "search", "leave_type", "unit_kind", "from_date", "to_date"]
        let qItems = LeaveContract.buildApprovalInboxQueryItems(
            statusFilter: "APPROVED",
            limit: 20,
            offset: 10,
            search: "  Nguyễn An  ",
            leaveType: "ANNUAL",
            unitKind: "RECRUITMENT",
            fromDate: "2026-12-01",
            toDate: "2026-12-31"
        )
        let qMap = Dictionary(uniqueKeysWithValues: qItems.map { ($0.name, $0.value ?? "") })
        XCTAssertTrue(Set(qMap.keys).isSubset(of: allowedApprovalKeys))
        XCTAssertEqual(qMap["status"], "APPROVED")
        XCTAssertEqual(qMap["limit"], "20")
        XCTAssertEqual(qMap["offset"], "10")
        XCTAssertEqual(qMap["search"], "Nguyễn An")
        XCTAssertEqual(qMap["leave_type"], "ANNUAL")
        XCTAssertEqual(qMap["unit_kind"], "RECRUITMENT")
        XCTAssertEqual(qMap["from_date"], "2026-12-01")
        XCTAssertEqual(qMap["to_date"], "2026-12-31")

        // Empty / "ALL" values omitted
        let qDefault = LeaveContract.buildApprovalInboxQueryItems(
            statusFilter: "PENDING",
            limit: 15,
            offset: 0,
            search: "  ",
            leaveType: "ALL",
            unitKind: "ALL",
            fromDate: "invalid",
            toDate: ""
        )
        XCTAssertEqual(Set(qDefault.map(\.name)), Set(["status", "limit", "offset"]))

        // 2. Strict query key check & HTTP call for `/api/leave/employees/{appUserId}/history`
        let targetUserId = "11111111-2222-3333-4444-555555555555"
        let baseUrl = "https://leave-pr154-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(baseUrl)
        let leaveService = LeaveService(httpClient: client)
        MockURLProtocol.resetRecordedUrls()
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/leave/employees/\(targetUserId)/history" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {
                      "ok": true,
                      "data": {
                        "as_of_date": "2026-12-29",
                        "leave_year": 2026,
                        "year_month": "2026-12",
                        "status_filter": "APPROVED",
                        "account": {
                          "app_user_id": "\(targetUserId)",
                          "display_name": "Nguyễn Thị Hoa",
                          "personnel_code": "NV-099",
                          "account_enabled": true
                        },
                        "routing": {
                          "route_kind": "TEAM_LEADER",
                          "unit_kind": "RECRUITMENT",
                          "team_name": "Team Alpha"
                        },
                        "balance": {
                          "leave_year": 2026,
                          "available_units": 10,
                          "consumed_units": 6,
                          "reserved_units": 2,
                          "pending_annual_units": 1
                        },
                        "total": 1,
                        "total_approved_units": 4,
                        "limit": 10,
                        "offset": 0,
                        "items": [
                          {
                            "request_id": "req-leave-h1",
                            "app_user_id": "\(targetUserId)",
                            "status": "APPROVED",
                            "requested_units": 4,
                            "reason": "Việc gia đình",
                            "submitted_at": "2026-12-02T02:00:00Z",
                            "row_version": 2,
                            "days": [
                              { "request_day_id": "d1", "leave_date": "2026-12-10", "session_code": "FULL", "leave_type": "ANNUAL", "half_day_units": 2, "is_active": true },
                              { "request_day_id": "d2", "leave_date": "2026-12-11", "session_code": "FULL", "leave_type": "ANNUAL", "half_day_units": 2, "is_active": true }
                            ]
                          }
                        ]
                      }
                    }
                    """
                )
            }
            return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false}"#)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let histRes = await leaveService.fetchEmployeeLeaveHistory(
            appUserId: targetUserId,
            year: 2026,
            yearMonth: "2026-12",
            statusFilter: "APPROVED",
            limit: 10,
            offset: 0
        )
        guard case .success(let hist, _) = histRes else {
            XCTFail("Expected fetchEmployeeLeaveHistory to succeed")
            return
        }
        XCTAssertEqual(hist.leaveYear, 2026)
        XCTAssertEqual(hist.yearMonth, "2026-12")
        XCTAssertEqual(hist.statusFilter, "APPROVED")
        XCTAssertEqual(hist.account?.displayName, "Nguyễn Thị Hoa")
        XCTAssertEqual(hist.routing.unitKind, "RECRUITMENT")
        XCTAssertEqual(hist.balance.availableUnits, 10)
        XCTAssertEqual(hist.total, 1)
        XCTAssertEqual(hist.totalApprovedUnits, 4)
        XCTAssertEqual(hist.items.count, 1)

        let recorded = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.url.contains("/api/leave/employees/\(targetUserId)/history")
            })
        )
        let components = try XCTUnwrap(URLComponents(string: recorded.url))
        let sentKeys = Set((components.queryItems ?? []).map(\.name))
        let allowedHistoryKeys: Set<String> = ["year", "year_month", "status", "limit", "offset"]
        XCTAssertTrue(sentKeys.isSubset(of: allowedHistoryKeys))
        XCTAssertTrue(sentKeys.contains("year_month"))
    }

    // MARK: - BI PR #155 (25f84d04) Two-Stage Evidence Separation, Multi-Bill Batch & Simplified QLDA UI

    func testPr155Sync_TwoStageEvidenceSeparationBatchBillsAndViewerPresentation() throws {
        let events: [SalaryAdvanceEventItem] = [
            SalaryAdvanceEventItem(
                eventId: "ev-kt-1",
                eventSeq: 1,
                eventType: "EVIDENCE_UPLOADED",
                actorUserId: "u-kt",
                actorDisplayName: "Nguyễn Thị Thúy Quỳnh",
                actorRole: "PROJECT_ACCOUNTANT",
                evidenceVersion: 1,
                evidenceKind: "BANK_TRANSFER_RECEIPT",
                createdAt: "2026-12-29T01:00:00Z"
            ),
            SalaryAdvanceEventItem(
                eventId: "ev-pm-2",
                eventSeq: 2,
                eventType: "EVIDENCE_UPLOADED",
                actorUserId: "u-pm",
                actorDisplayName: "Đỗ Đức Thuận",
                actorRole: "PROJECT_MANAGER",
                evidenceVersion: 2,
                evidenceKind: "BANK_TRANSFER_RECEIPT", // Even on BANK_TRANSFER_RECEIPT, PM MUST stay in QLDA stage!
                createdAt: "2026-12-29T01:10:00Z"
            ),
            SalaryAdvanceEventItem(
                eventId: "ev-bod-3",
                eventSeq: 3,
                eventType: "EVIDENCE_UPLOADED",
                actorUserId: "u-bod",
                actorDisplayName: "Ban Giám đốc",
                actorRole: "ADMIN_BOD",
                evidenceVersion: 3,
                evidenceKind: "CASH_HANDOVER_PHOTO",
                createdAt: "2026-12-29T01:20:00Z"
            ),
            SalaryAdvanceEventItem(
                eventId: "ev-pm-4",
                eventSeq: 4,
                eventType: "EVIDENCE_UPLOADED",
                actorUserId: "u-pm",
                actorDisplayName: "Đỗ Đức Thuận",
                actorRole: "PROJECT_MANAGER",
                evidenceVersion: 4,
                evidenceKind: "CASH_HANDOVER_PHOTO",
                createdAt: "2026-12-29T01:30:00Z"
            )
        ]

        // 1. Strict actor_role separation for CASH
        let cashDetail = SalaryAdvanceRequestDetail(
            request: SalaryAdvanceRequestSummary(
                requestId: "req-pr155-cash",
                projectId: "proj-155",
                projectDisplayName: "Luxshare BG",
                workerEntryId: "w-155",
                workerEmployeeCode: "hrp-155",
                workerDisplayName: "Lê Văn A",
                requestedAmountVnd: "2000000",
                paymentMethod: "CASH",
                initialContent: "",
                requestState: "APPROVED",
                evidenceReviewState: "PENDING_REVIEW",
                version: 5,
                createdByUserId: "u-pm",
                createdByDisplayName: "Đỗ Đức Thuận",
                workerAdvance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary(),
                allowedActions: SalaryAdvanceAllowedActions(canUploadEvidence: true),
                lastActivityAt: "2026-12-29T01:30:00Z",
                createdAt: "2026-12-29T00:50:00Z",
                updatedAt: "2026-12-29T01:30:00Z",
                disbursedAt: "2026-12-29T01:00:00Z"
            ),
            events: events,
            evidenceVersions: [],
            workerAdvance30dSummary: nil,
            replayed: false
        )

        let cashAcctBills = SalaryAdvanceContract.extractSingleDisbursementAccountantBills(cashDetail)
        let cashQldaPhotos = SalaryAdvanceContract.extractQldaHandoverEvidenceItems(cashDetail)
        XCTAssertEqual(cashAcctBills.map(\.evidenceVersion), [3, 1]) // descending newest-first
        XCTAssertEqual(cashQldaPhotos.map(\.evidenceVersion), [2, 4]) // ascending for "Ảnh #1", "Ảnh #2"
        XCTAssertEqual(cashQldaPhotos.first?.uploadedByDisplayName, "Đỗ Đức Thuận")
        XCTAssertEqual(cashAcctBills.first?.previewUrl, "/api/salary-advance/requests/req-pr155-cash/evidence/3/preview")

        // 2. Strict actor_role separation for BANK_TRANSFER (PM BANK_TRANSFER_RECEIPT MUST NOT leak to KT bills!)
        let bankDetail = SalaryAdvanceContract.parseRequestDetail([
            "ok": true,
            "data": [
                "request": [
                    "request_id": "req-pr155-bank",
                    "project_id": "proj-155",
                    "project_display_name": "Luxshare BG",
                    "worker_entry_id": "w-155",
                    "worker_employee_code": "hrp-155",
                    "worker_display_name": "Lê Văn A",
                    "requested_amount_vnd": "3000000",
                    "payment_method": "BANK_TRANSFER",
                    "request_state": "APPROVED",
                    "evidence_review_state": "REVIEWED",
                    "version": 6,
                    "disbursed_at": "2026-12-29T01:00:00Z",
                    "disbursement_batch": [
                        "batch_id": "batch-155",
                        "batch_code": "CHI-20261229-01",
                        "recipient_user_id": "u-pm",
                        "recipient_display_name": "Đỗ Đức Thuận",
                        "total_amount_vnd": "5000000",
                        "request_count": 2,
                        "has_bill": true,
                        "bill_count": 2,
                        "disbursed_at": "2026-12-29T01:00:00Z",
                        "bills": [
                            [
                                "bill_id": "bill-a1",
                                "bill_mime_type": "image/jpeg",
                                "bill_size_bytes": 123456,
                                "uploaded_at": "2026-12-29T01:01:00Z",
                                "uploaded_by_user_id": "u-kt",
                                "uploaded_by_display_name": "Nguyễn Thị Thúy Quỳnh"
                            ],
                            [
                                "bill_id": "bill-b2",
                                "bill_mime_type": "image/png",
                                "bill_size_bytes": 65432,
                                "uploaded_at": "2026-12-29T01:02:00Z",
                                "uploaded_by_user_id": "u-kt",
                                "uploaded_by_display_name": "Nguyễn Thị Thúy Quỳnh"
                            ]
                        ]
                    ]
                ],
                "events": [
                    [
                        "event_id": "ev-b-1",
                        "event_seq": 1,
                        "event_type": "EVIDENCE_UPLOADED",
                        "actor_user_id": "u-kt",
                        "actor_display_name": "Nguyễn Thị Thúy Quỳnh",
                        "actor_role": "PROJECT_ACCOUNTANT",
                        "evidence_version": 1,
                        "evidence_kind": "BANK_TRANSFER_RECEIPT",
                        "created_at": "2026-12-29T01:00:00Z"
                    ],
                    [
                        "event_id": "ev-b-2",
                        "event_seq": 2,
                        "event_type": "EVIDENCE_UPLOADED",
                        "actor_user_id": "u-pm",
                        "actor_display_name": "Đỗ Đức Thuận",
                        "actor_role": "PROJECT_MANAGER",
                        "evidence_version": 2,
                        "evidence_kind": "BANK_TRANSFER_RECEIPT",
                        "created_at": "2026-12-29T01:05:00Z"
                    ]
                ]
            ]
        ])

        let bankAcctBills = SalaryAdvanceContract.extractSingleDisbursementAccountantBills(bankDetail)
        let bankQldaPhotos = SalaryAdvanceContract.extractQldaHandoverEvidenceItems(bankDetail)
        XCTAssertEqual(bankAcctBills.map(\.evidenceVersion), [1])
        XCTAssertEqual(bankQldaPhotos.map(\.evidenceVersion), [2])

        // 3. Multi-bill batch parsing & `?bill_id=` stream URL + `/bill` fallback
        let batch = try XCTUnwrap(bankDetail.request.disbursementBatch)
        XCTAssertEqual(batch.batchId, "batch-155")
        XCTAssertEqual(batch.batchCode, "CHI-20261229-01")
        XCTAssertEqual(batch.requestCount, 2)
        XCTAssertEqual(batch.totalAmountVnd, "5000000")
        XCTAssertEqual(batch.billCount, 2)
        XCTAssertEqual(batch.bills.count, 2)
        XCTAssertTrue(batch.hasBill)
        XCTAssertEqual(
            SalaryAdvanceContract.buildDisbursementBatchBillPath(batchId: "batch-155", billId: "bill-a1"),
            "/api/salary-advance/disbursement-batches/batch-155/bill?bill_id=bill-a1"
        )
        XCTAssertEqual(
            SalaryAdvanceContract.buildDisbursementBatchBillPath(batchId: "batch-155", billId: nil),
            "/api/salary-advance/disbursement-batches/batch-155/bill"
        )

        // 4. Viewer presentation gating (`isPureQldaViewer` vs `hideRedundantDisburserUploadForm`)
        let purePmCtx = SalaryAdvanceActorContext(
            appUserId: "u-pm",
            displayName: "Đỗ Đức Thuận",
            isProjectManager: true,
            isProjectAccountant: false,
            isDisbursingAccountant: false,
            isSupervisoryViewer: false,
            managedProjects: [SalaryAdvanceManagedProjectOption(projectId: "proj-155", displayName: "Luxshare BG")]
        )
        let purePmPresentation = SalaryAdvanceContract.resolveViewerPresentation(detail: cashDetail, context: purePmCtx)
        XCTAssertTrue(purePmPresentation.isCurrentRequestProjectManager)
        XCTAssertTrue(purePmPresentation.isPureQldaViewer)
        XCTAssertFalse(purePmPresentation.hideRedundantDisburserUploadForm)

        let disburserCtx = SalaryAdvanceActorContext(
            appUserId: "u-disb",
            displayName: "Kế toán chi tiền",
            isProjectManager: false,
            isProjectAccountant: false,
            isDisbursingAccountant: true,
            isSupervisoryViewer: false
        )
        let disburserPresentation = SalaryAdvanceContract.resolveViewerPresentation(detail: cashDetail, context: disburserCtx)
        XCTAssertFalse(disburserPresentation.isPureQldaViewer)
        XCTAssertTrue(disburserPresentation.hideRedundantDisburserUploadForm)

        // 5. Simple status labels for QLDA
        XCTAssertEqual(SalaryAdvanceContract.evidenceSimpleStatusLabel("PENDING_REVIEW"), "Chờ Kế toán xác nhận")
        XCTAssertEqual(SalaryAdvanceContract.evidenceSimpleStatusLabel("REVIEWED"), "Đã đối chiếu")
        XCTAssertEqual(SalaryAdvanceContract.evidenceSimpleStatusLabel("RETAKE_REQUIRED"), "Cần chụp lại")
    }

    // MARK: - BI PR #155 Delta (02955862, cce5cab3, 27ae3d15, 67bd81da)

    func testPr155Delta_QuickPortraitValidationPostReviewedBillsAndRoleScopedCompletionFilter() async throws {
        // 1. Quick `WORKER_PORTRAIT` validation (JPEG/PNG, 1..10 MB) + Direct Entry upload contract (`sa-qpt` / `sa-dpt`)
        XCTAssertNil(SalaryAdvanceContract.validateQuickWorkerPortraitFile(mimeType: "image/jpeg", sizeBytes: 1024))
        XCTAssertNil(SalaryAdvanceContract.validateQuickWorkerPortraitFile(mimeType: "image/png", sizeBytes: 10 * 1024 * 1024))
        XCTAssertNotNil(SalaryAdvanceContract.validateQuickWorkerPortraitFile(mimeType: "image/webp", sizeBytes: 1024))
        XCTAssertNotNil(SalaryAdvanceContract.validateQuickWorkerPortraitFile(mimeType: "image/jpeg", sizeBytes: 0))
        XCTAssertNotNil(SalaryAdvanceContract.validateQuickWorkerPortraitFile(mimeType: "image/png", sizeBytes: 10 * 1024 * 1024 + 1))

        let baseUrl = "https://sa-portrait-\(UUID().uuidString.prefix(8).lowercased()).test"
        let client = makeMockHttpClientForHost(baseUrl)
        let deService = DirectEntryService(httpClient: client)
        MockURLProtocol.resetRecordedUrls()
        let fakeJpeg = Self.makeTinyJpegData()
        let entryId = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
        MockURLProtocol.requestHandler = { req in
            let path = req.url?.path ?? ""
            let method = req.httpMethod ?? "GET"
            if path == "/api/direct-entry/entries/\(entryId)/documents" && method == "POST" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: """
                    {"ok":true,"document_id":"doc-pt-1","entry_version":4,"upload":{"url":"\(baseUrl)/r2-put/doc-pt-1","headers":{}}}
                    """
                )
            }
            if path == "/r2-put/doc-pt-1" && method == "PUT" {
                return Self.makeJsonResponse(req, statusCode: 200, json: "{}")
            }
            if path == "/api/direct-entry/entries/\(entryId)/documents/doc-pt-1/finalize" && method == "POST" {
                return Self.makeJsonResponse(req, statusCode: 200, json: #"{"ok":true,"entry_version":5}"#)
            }
            return Self.makeJsonResponse(req, statusCode: 404, json: #"{"ok":false}"#)
        }
        defer { MockURLProtocol.requestHandler = nil; MockURLProtocol.resetRecordedUrls() }

        let ptUpload = await deService.uploadEntryDocumentAttachments(
            entryIdUuid: entryId,
            docType: DirectEntryContract.docTypeWorkerPortrait,
            attachments: [LocalAttachmentItem(fileName: "portrait.jpg", mimeType: "image/jpeg", data: fakeJpeg)],
            initialEntryVersion: 3,
            reason: "Cập nhật nhanh ảnh chân dung hồ sơ NLĐ từ màn hình ứng lương",
            idempotencyKeyPrefix: "sa-qpt"
        )
        guard case .success(let docId, _) = ptUpload else {
            if case .failure(let message, let httpStatus, let errorCode, _) = ptUpload {
                XCTFail("Expected WORKER_PORTRAIT upload to succeed (status=\(httpStatus ?? -1), code=\(errorCode ?? "nil"), message=\(message))")
            } else {
                XCTFail("Expected WORKER_PORTRAIT upload to succeed")
            }
            return
        }
        XCTAssertEqual(docId, "doc-pt-1")
        let reserveReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.method == "POST" && $0.url.hasSuffix("/api/direct-entry/entries/\(entryId)/documents")
            })
        )
        XCTAssertTrue((Self.headerValue(reserveReq.headers, name: "Idempotency-Key") ?? "").hasPrefix("sa-qpt-"))
        let reserveJson = try XCTUnwrap(Self.parseJsonDictionary(reserveReq.bodyString))
        XCTAssertEqual(reserveJson["document_type"] as? String, "WORKER_PORTRAIT")
        XCTAssertEqual(reserveJson["expected_entry_version"] as? Int, 3)

        // 2. Post-REVIEWED bill upload & `hasSalaryAdvanceDisbursementBill` / `isSalaryAdvanceRequestMissingBill`
        let sampleEvidence = SalaryAdvanceCurrentEvidenceMeta(
            evidenceVersion: 1,
            evidenceKind: "BANK_TRANSFER_RECEIPT",
            mimeType: "image/jpeg",
            sizeBytes: 1024,
            checksumSha256: "abc",
            uploadedByUserId: "u-kt",
            uploadedByDisplayName: "KT",
            uploadedAt: "2026-12-29T01:00:00Z",
            reviewedByUserId: nil,
            reviewedByDisplayName: nil,
            reviewedAt: nil,
            reviewNote: nil,
            reviewedWorkerPortraitDocumentId: nil,
            reviewedWorkerPortraitVersion: nil
        )
        func makeReq(
            id: String,
            method: String = "BANK_TRANSFER",
            state: String = "APPROVED",
            evState: String = "NOT_UPLOADED",
            disbursedAt: String? = nil,
            evidence: SalaryAdvanceCurrentEvidenceMeta? = nil,
            batchHasBill: Bool? = nil,
            canUploadEvidence: Bool = false
        ) -> SalaryAdvanceRequestSummary {
            SalaryAdvanceRequestSummary(
                requestId: id,
                projectId: "p1",
                projectDisplayName: "DA 1",
                workerEntryId: "w1",
                workerEmployeeCode: "hrp-1",
                workerDisplayName: "NLĐ 1",
                requestedAmountVnd: "1000000",
                paymentMethod: method,
                initialContent: "",
                requestState: state,
                evidenceReviewState: evState,
                version: 1,
                createdByUserId: "u-pm",
                createdByDisplayName: "PM",
                currentEvidence: evidence,
                workerAdvance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary(),
                allowedActions: SalaryAdvanceAllowedActions(canUploadEvidence: canUploadEvidence),
                lastActivityAt: "2026-12-29T01:00:00Z",
                createdAt: "2026-12-29T00:00:00Z",
                updatedAt: "2026-12-29T01:00:00Z",
                disbursedAt: disbursedAt,
                disbursementBatch: batchHasBill.map {
                    SalaryAdvanceDisbursementBatchBadge(batchId: "b1", batchCode: "CHI-1", hasBill: $0)
                }
            )
        }

        let disbursedNoBill = makeReq(id: "r-nobill", disbursedAt: "2026-12-29T02:00:00Z", evidence: nil, batchHasBill: false)
        let disbursedWithSingleBill = makeReq(id: "r-single", disbursedAt: "2026-12-29T02:00:00Z", evidence: sampleEvidence)
        let disbursedWithBatchBill = makeReq(id: "r-batch", disbursedAt: "2026-12-29T02:00:00Z", batchHasBill: true)
        let reviewedNoBillPostUpload = makeReq(id: "r-rev-nobill", evState: "REVIEWED", disbursedAt: "2026-12-29T02:00:00Z", evidence: nil, canUploadEvidence: true)

        XCTAssertFalse(SalaryAdvanceContract.hasSalaryAdvanceDisbursementBill(disbursedNoBill))
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestMissingBill(disbursedNoBill))
        XCTAssertTrue(SalaryAdvanceContract.hasSalaryAdvanceDisbursementBill(disbursedWithSingleBill))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestMissingBill(disbursedWithSingleBill))
        XCTAssertTrue(SalaryAdvanceContract.hasSalaryAdvanceDisbursementBill(disbursedWithBatchBill))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestMissingBill(disbursedWithBatchBill))
        XCTAssertTrue(reviewedNoBillPostUpload.allowedActions.canUploadEvidence)
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestMissingBill(reviewedNoBillPostUpload))

        // 3. All 5 role modes + exact `DISBURSING_ONLY` hint + `BANK_TRANSFER` pre-`REVIEWED` visibility
        XCTAssertEqual(SalaryAdvanceContract.resolveSalaryAdvanceQueueRoleMode(queue: "PM", isDisbursingAccountant: true, isProjectAccountant: true), .pm)
        XCTAssertEqual(SalaryAdvanceContract.resolveSalaryAdvanceQueueRoleMode(queue: "SUPERVISORY", isDisbursingAccountant: true, isProjectAccountant: true), .supervisory)
        XCTAssertEqual(SalaryAdvanceContract.resolveSalaryAdvanceQueueRoleMode(queue: "ACCOUNTANT", isDisbursingAccountant: true, isProjectAccountant: false), .disbursingOnly)
        XCTAssertEqual(SalaryAdvanceContract.resolveSalaryAdvanceQueueRoleMode(queue: "ACCOUNTANT", isDisbursingAccountant: true, isProjectAccountant: true), .projectAccountantAndDisbursing)
        XCTAssertEqual(SalaryAdvanceContract.resolveSalaryAdvanceQueueRoleMode(queue: "ACCOUNTANT", isDisbursingAccountant: false, isProjectAccountant: true), .projectAccountant)
        XCTAssertEqual(
            SalaryAdvanceContract.getSalaryAdvanceCompletionFilterCopy(.disbursingOnly).pendingLabel,
            "Chờ chi tiền"
        )
        XCTAssertEqual(
            SalaryAdvanceContract.getSalaryAdvanceCompletionFilterCopy(.disbursingOnly).pendingHint,
            "Tự ẩn đơn đã xác nhận chi tiền (tải bill là tùy chọn)"
        )

        // BANK_TRANSFER disbursed with bill but NOT yet REVIEWED:
        // - DISBURSING_ONLY -> COMPLETED
        // - PM / PROJECT_ACCOUNTANT / COMBINED / SUPERVISORY -> NOT completed (wait for REVIEWED!)
        let bankDisbursedPendingReview = makeReq(
            id: "r-bt-pend",
            method: "BANK_TRANSFER",
            state: "APPROVED",
            evState: "PENDING_REVIEW",
            disbursedAt: "2026-12-29T02:00:00Z",
            evidence: sampleEvidence
        )
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(bankDisbursedPendingReview, roleMode: .disbursingOnly))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(bankDisbursedPendingReview, roleMode: .pm))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(bankDisbursedPendingReview, roleMode: .projectAccountant))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(bankDisbursedPendingReview, roleMode: .projectAccountantAndDisbursing))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(bankDisbursedPendingReview, roleMode: .supervisory))

        // BI PR #156: Bill upload is OPTIONAL for DISBURSING_ONLY — once disbursed (even without bill),
        // DISBURSING_ONLY sees it as COMPLETED ("Đã chi xong"), while all other roles close on REVIEWED.
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(reviewedNoBillPostUpload, roleMode: .disbursingOnly))
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(reviewedNoBillPostUpload, roleMode: .projectAccountantAndDisbursing))
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(reviewedNoBillPostUpload, roleMode: .supervisory))
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(reviewedNoBillPostUpload, roleMode: .pm))
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(reviewedNoBillPostUpload, roleMode: .projectAccountant))

        let filteredPending = SalaryAdvanceContract.filterSalaryAdvanceRequests(
            requests: [disbursedNoBill, disbursedWithSingleBill, bankDisbursedPendingReview],
            completionFilter: .pending,
            roleMode: .disbursingOnly
        )
        XCTAssertEqual(filteredPending.pendingCount, 0)
        XCTAssertEqual(filteredPending.completedCount, 3)
        XCTAssertTrue(filteredPending.visibleRequests.isEmpty)

        let filteredAll = SalaryAdvanceContract.filterSalaryAdvanceRequests(
            requests: [disbursedNoBill, disbursedWithSingleBill, bankDisbursedPendingReview],
            completionFilter: .all,
            roleMode: .disbursingOnly
        )
        XCTAssertEqual(filteredAll.visibleRequests.count, 3)
    }

    // MARK: - BI Nhóm A (PR #156, #161, #162, #164)

    func testNhomA_Pr156_161_162_164() throws {
        // 1. BI PR #156 — DISBURSING_ONLY optional bill regression (disbursedAt set, no bill, NOT yet REVIEWED)
        let disbursedPendingNoBill = SalaryAdvanceRequestSummary(
            requestId: "sa-156-nobill",
            projectId: "p1",
            projectDisplayName: "DA 1",
            workerEntryId: "w1",
            workerEmployeeCode: "hrp-1",
            workerDisplayName: "NLĐ Test",
            requestedAmountVnd: "1500000",
            paymentMethod: "BANK_TRANSFER",
            initialContent: "",
            requestState: "APPROVED",
            evidenceReviewState: "NOT_UPLOADED",
            version: 2,
            createdByUserId: "u-pm",
            createdByDisplayName: "PM",
            workerAdvance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary(),
            allowedActions: SalaryAdvanceAllowedActions(canUploadEvidence: true),
            lastActivityAt: "2026-12-30T01:00:00Z",
            createdAt: "2026-12-30T00:00:00Z",
            updatedAt: "2026-12-30T01:00:00Z",
            disbursedAt: "2026-12-30T01:00:00Z"
        )
        XCTAssertTrue(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(disbursedPendingNoBill, roleMode: .disbursingOnly))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(disbursedPendingNoBill, roleMode: .projectAccountant))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(disbursedPendingNoBill, roleMode: .pm))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(disbursedPendingNoBill, roleMode: .projectAccountantAndDisbursing))
        XCTAssertFalse(SalaryAdvanceContract.isSalaryAdvanceRequestCompleted(disbursedPendingNoBill, roleMode: .supervisory))

        // 2. BI PR #164 — Vietnamese diacritic- & case-insensitive local search folding
        for q in ["Tú", "TÚ", "tu", "  tú  "] {
            XCTAssertTrue(SalaryAdvanceContract.matchesVietnameseSearch("Nguyễn Minh Tú", query: q), "Failed matching '\(q)'")
        }
        for q in ["ĐỨC", "đức", "duc", "DUC"] {
            XCTAssertTrue(SalaryAdvanceContract.matchesVietnameseSearch("Đỗ Đức Thuận", query: q), "Failed matching '\(q)'")
        }
        XCTAssertFalse(SalaryAdvanceContract.matchesVietnameseSearch("Nguyễn Minh Tú", query: "Đức"))

        // 3. BI PR #161 — CRM Lead timestamps parsing & Asia/Ho_Chi_Minh formatting
        let lead = try XCTUnwrap(CrmContract.parseCareCycleItem([
            "care_cycle_id": "cc-161",
            "contact_id": "ct-161",
            "full_name": "Trần Văn Bình",
            "queue_state": "ASSIGNED",
            "stage": "NEW",
            "created_at": "2026-12-30T01:00:00Z",
            "latest_source_at": "2026-12-30T02:15:00Z",
            "assigned_at": "2026-12-30T03:30:00Z",
            "last_attempt_at": "2026-12-30T04:00:00Z",
            "last_meaningful_touch_at": "2026-12-30T04:05:00Z"
        ]))
        XCTAssertEqual(lead.latestSourceAt, "2026-12-30T02:15:00Z")
        XCTAssertEqual(lead.createdAt, "2026-12-30T01:00:00Z")
        XCTAssertEqual(lead.assignedAt, "2026-12-30T03:30:00Z")
        XCTAssertEqual(lead.lastAttemptAt, "2026-12-30T04:00:00Z")
        XCTAssertEqual(lead.lastMeaningfulTouchAt, "2026-12-30T04:05:00Z")
        // 02:15 UTC == 09:15 Asia/Ho_Chi_Minh (UTC+7)
        XCTAssertEqual(CrmContract.formatHcmShortDateTime("2026-12-30T02:15:00Z"), "30/12 09:15")
        let refNow = Date(timeIntervalSince1970: Double(AttendanceTimeAnchorManager.parseIso8601ToEpochMs("2026-12-30T04:15:00Z")!) / 1000.0)
        XCTAssertEqual(CrmContract.formatHcmRelativeAge("2026-12-30T02:15:00Z", now: refNow), "2 giờ trước")
        XCTAssertEqual(CrmContract.formatHcmRelativeAge("2026-12-27T04:15:00Z", now: refNow), "3 ngày trước")

        // 4. BI PR #162 — CRM Branch Leader parsing & badge copy
        let branchAccess = CrmContract.parseAccessContext([
            "data": [
                "can_access": true,
                "is_full_admin": false,
                "roles": ["CRM_MANAGER"],
                "can_operate_leads": true,
                "can_self_claim_queue": false,
                "can_manage_crm": true,
                "can_admin_crm": false,
                "can_view_bod_analytics": false,
                "is_branch_scoped_manager": true,
                "managed_branch_ids": ["br-hn", "br-bn"],
                "managed_branches": [
                    ["branch_id": "br-hn", "branch_code": "HN", "display_name": "Hà Nội"],
                    ["branch_id": "br-bn", "code": "BN", "name": "Bắc Ninh"]
                ]
            ]
        ])
        XCTAssertTrue(branchAccess.isBranchScopedManager)
        XCTAssertEqual(branchAccess.managedBranchIds, ["br-hn", "br-bn"])
        XCTAssertEqual(branchAccess.managedBranches.count, 2)
        XCTAssertEqual(branchAccess.managedBranches[0].branchCode, "HN")
        XCTAssertEqual(branchAccess.managedBranches[1].displayName, "Bắc Ninh")
        XCTAssertEqual(branchAccess.branchLeaderBadgeText, "CRM Leader · Chi nhánh Hà Nội, Bắc Ninh")

        let defaultAccess = CrmContract.parseAccessContext(["data": ["can_access": true]])
        XCTAssertFalse(defaultAccess.isBranchScopedManager)
        XCTAssertTrue(defaultAccess.managedBranchIds.isEmpty)
        XCTAssertTrue(defaultAccess.managedBranches.isEmpty)
        XCTAssertNil(defaultAccess.branchLeaderBadgeText)

        // 5. SA Create worker picker visible cap constant
        XCTAssertEqual(SalaryAdvanceContract.workerPickerMaxVisibleCount, 3)
    }
}
