import XCTest
import UIKit
import CoreImage
import PDFKit
import UserNotifications
@testable import HRPBI

extension HRPBTests {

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

        // PR #142: Internal HRP BoD (`isBodViewer: true`, `isPartner: false`) IS eligible for APNs registration
        // (so BoD receives Asset Handover pushes), while Partner and unloaded-access sessions remain blocked.
        let bodPushCtx = PushDeviceSessionContext(
            host: baseUrl,
            appUserId: "bod-01",
            isPartner: false,
            isBodViewer: true,
            crmAccessLoaded: true
        )
        XCTAssertTrue(bodPushCtx.isEligibleForPushRegistration)

        // Unloaded CRM access waits before registering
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
            "Partner and unloaded-access sessions MUST make 0 calls to /api/push/devices"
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
        for _ in 0..<25 {
            if vm.crmInboxActiveThread?.conversation?.conversationId == convCold { break }
            try await Task.sleep(nanoseconds: 40_000_000)
        }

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
        for _ in 0..<25 {
            if vm.crmInboxActiveThread?.conversation?.conversationId == convWarm { break }
            try await Task.sleep(nanoseconds: 40_000_000)
        }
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
        XCTAssertEqual(
            bridge.requestAuthCallCount,
            2,
            "PR #142: Internal HRP CRM_BOD_VIEWER registers APNs push for Asset Handover notifications while still blocking CRM Inbox deep-links"
        )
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
