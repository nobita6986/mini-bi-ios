import XCTest
import UIKit
import CoreImage
import PDFKit
import UserNotifications
@testable import HRPBI

extension HRPBTests {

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
                version: 2,
                allowedActions: WorkerIdentityAllowedActions(canIntakeEdit: true, canAttachProject: true)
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

}
