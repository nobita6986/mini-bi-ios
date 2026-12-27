import XCTest
import UIKit
import CoreImage
import PDFKit
import UserNotifications
@testable import HRPBI

extension HRPBTests {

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
        let manualRes = await crm.convertTier1(
            careCycleId: cycleId,
            targetProjectId: projectId,
            useLinkedWorkerCccd: false,
            cccd: "001234567890",
            displayName: "Nguyễn Leading Zero",
            dateOfBirth: "1998-05-15",
            gender: "MALE"
        )
        if case .failure(let msg, _, _, _) = manualRes { XCTFail("Manual convert-tier1 failed: \(msg)") }
        let manualReq = try XCTUnwrap(Self.recordedRequests(forBaseUrl: cat5BaseUrl).last)
        let manualBody = try XCTUnwrap(Self.parseJsonDictionary(manualReq.bodyString))
        XCTAssertEqual(manualBody["cccd"] as? String, "001234567890", "Leading-0 12-digit CCCD must be preserved")
        XCTAssertEqual(manualBody["display_name"] as? String, "Nguyễn Leading Zero")
        XCTAssertEqual(manualBody["date_of_birth"] as? String, "1998-05-15")
        XCTAssertEqual(manualBody["gender"] as? String, "MALE")
        XCTAssertTrue(manualBody["phone"] is NSNull)
        XCTAssertEqual(manualBody["idempotency_key"] as? String, Self.headerValue(manualReq.headers, name: "Idempotency-Key"))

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
            let method = req.httpMethod ?? "GET"
            if method == "POST" && req.url?.path == "/api/recruitment-posts" {
                let postJson = Self.makeRecruitmentPostJson(
                    briefId: "aaaaaaaa-1111-4222-8333-444444444499",
                    projectName: "Dự án A",
                    creatorName: "HR A",
                    managerName: "HR A"
                )
                return Self.makeJsonResponse(
                    req,
                    statusCode: 201,
                    json: """
                    {"ok":true,"data":{"post":\(postJson),"changed":true,"replayed":false}}
                    """
                )
            }
            if req.url?.path == "/api/recruitment-posts" || req.url?.path == "/api/recruitment-posts/mine" {
                return Self.makeJsonResponse(
                    req,
                    statusCode: 200,
                    json: #"{"ok":true,"data":{"items":[],"page_size":10,"next_cursor":null,"has_more":false,"snapshot_token":"snap-1"}}"#
                )
            }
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

        // PR #145 path: actor_phone = null falls back to Hotline 0366 060 116 & auto-populates customer_name from managed project display_name
        return400ForQuery = false
        let directRes = await service.getContext()
        guard case .success(let ctx2, _) = directRes else {
            XCTFail("Expected getContext PR#145 query to succeed")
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
        XCTAssertEqual(vm.recruitmentPostEditorDraft.managerPhone, "0366 060 116")
        XCTAssertEqual(vm.recruitmentPostEditorDraft.customerName, "Dự án A")
        vm.recruitmentPostEditorDraft.jobDescription = "Sản xuất linh kiện"
        vm.recruitmentPostEditorDraft.laborTypeKeys = ["THOI_VU"]
        let submittedOk = await vm.submitRecruitmentPostEditor()
        XCTAssertTrue(submittedOk)
        XCTAssertNil(vm.recruitmentPostEditorError)

        let createReq = try XCTUnwrap(
            Self.recordedRequests(forBaseUrl: baseUrl).first(where: {
                $0.method == "POST" && $0.url.hasSuffix("/api/recruitment-posts")
            })
        )
        let createBody = try XCTUnwrap(Self.parseJsonDictionary(createReq.bodyString))
        let contentDict = try XCTUnwrap(createBody["content"] as? [String: Any])
        let generalDict = try XCTUnwrap(contentDict["general"] as? [String: Any])
        XCTAssertEqual(generalDict["manager_phone"] as? String, "0366 060 116")
        XCTAssertEqual(generalDict["customer_name"] as? String, "Dự án A")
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

}
