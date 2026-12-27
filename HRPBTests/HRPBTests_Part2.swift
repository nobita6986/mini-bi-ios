import XCTest
import UIKit
import CoreImage
import PDFKit
import UserNotifications
@testable import HRPBI

extension HRPBTests {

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

}
