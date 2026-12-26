import XCTest
import UIKit
import CoreImage
import PDFKit
import UserNotifications
@testable import HRPBI

extension HRPBTests {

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

}
