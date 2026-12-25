import Foundation

// MARK: - Asset Holdings & Handover Notifications ("Tài sản của tôi" — PR #142 / Migration #386)

public struct AssetPersonHoldingItem: Identifiable, Equatable, Sendable, Codable {
    public var id: String { holdingId }
    public let holdingId: String
    public let assetId: String
    public let assetCode: String
    public let displayName: String
    public let assetClass: String
    public let costCategoryCode: String?
    public let warehouseName: String?
    public let assignedQuantity: Double
    public let serialOrImei: String?
    public let simPhoneNumber: String?
    public let simCarrier: String?
    public let accountIdentifier: String?
    public let seatOrSubIdentifier: String?
    public let unitEstimatedValueVnd: Double?
    public let assignedAt: String
    public let assignedByDisplayName: String?
    public let acknowledgedAt: String?
    public let returnedAt: String?
    public let handoverNote: String?
    public let version: Int

    public var isAcknowledged: Bool {
        guard let ack = acknowledgedAt?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !ack.isEmpty
    }

    public var assetClassLabelVi: String {
        switch assetClass.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "INTANGIBLE":
            return "Tài sản vô hình / Tài khoản"
        case "PHYSICAL":
            return "Tài sản vật lý"
        default:
            return assetClass.isEmpty ? "Tài sản" : assetClass
        }
    }

    public var formattedQuantity: String {
        if assignedQuantity == floor(assignedQuantity) {
            return String(Int(assignedQuantity))
        }
        return String(format: "%.2f", assignedQuantity)
    }

    enum CodingKeys: String, CodingKey {
        case holdingId = "holding_id"
        case assetId = "asset_id"
        case assetCode = "asset_code"
        case displayName = "display_name"
        case assetClass = "asset_class"
        case costCategoryCode = "cost_category_code"
        case warehouseName = "warehouse_name"
        case assignedQuantity = "assigned_quantity"
        case serialOrImei = "serial_or_imei"
        case simPhoneNumber = "sim_phone_number"
        case simCarrier = "sim_carrier"
        case accountIdentifier = "account_identifier"
        case seatOrSubIdentifier = "seat_or_sub_identifier"
        case unitEstimatedValueVnd = "unit_estimated_value_vnd"
        case assignedAt = "assigned_at"
        case assignedByDisplayName = "assigned_by_display_name"
        case acknowledgedAt = "acknowledged_at"
        case returnedAt = "returned_at"
        case handoverNote = "handover_note"
        case version
    }

    public init(
        holdingId: String,
        assetId: String,
        assetCode: String,
        displayName: String,
        assetClass: String = "PHYSICAL",
        costCategoryCode: String? = nil,
        warehouseName: String? = nil,
        assignedQuantity: Double = 1,
        serialOrImei: String? = nil,
        simPhoneNumber: String? = nil,
        simCarrier: String? = nil,
        accountIdentifier: String? = nil,
        seatOrSubIdentifier: String? = nil,
        unitEstimatedValueVnd: Double? = nil,
        assignedAt: String = "",
        assignedByDisplayName: String? = nil,
        acknowledgedAt: String? = nil,
        returnedAt: String? = nil,
        handoverNote: String? = nil,
        version: Int = 1
    ) {
        self.holdingId = holdingId
        self.assetId = assetId
        self.assetCode = assetCode
        self.displayName = displayName
        self.assetClass = assetClass
        self.costCategoryCode = Self.cleanOptional(costCategoryCode)
        self.warehouseName = Self.cleanOptional(warehouseName)
        self.assignedQuantity = assignedQuantity > 0 ? assignedQuantity : 1
        self.serialOrImei = Self.cleanOptional(serialOrImei)
        self.simPhoneNumber = Self.cleanOptional(simPhoneNumber)
        self.simCarrier = Self.cleanOptional(simCarrier)
        self.accountIdentifier = Self.cleanOptional(accountIdentifier)
        self.seatOrSubIdentifier = Self.cleanOptional(seatOrSubIdentifier)
        self.unitEstimatedValueVnd = unitEstimatedValueVnd
        self.assignedAt = assignedAt
        self.assignedByDisplayName = Self.cleanOptional(assignedByDisplayName)
        self.acknowledgedAt = Self.cleanOptional(acknowledgedAt)
        self.returnedAt = Self.cleanOptional(returnedAt)
        self.handoverNote = Self.cleanOptional(handoverNote)
        self.version = max(1, version)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let holdingId = try c.decodeIfPresent(String.self, forKey: .holdingId) ?? ""
        let assetId = try c.decodeIfPresent(String.self, forKey: .assetId) ?? ""
        let assetCode = try c.decodeIfPresent(String.self, forKey: .assetCode) ?? ""
        let displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? assetCode
        let assetClass = try c.decodeIfPresent(String.self, forKey: .assetClass) ?? "PHYSICAL"
        let qty = Self.decodeFlexibleDouble(from: c, forKey: .assignedQuantity) ?? 1
        let unitVal = Self.decodeFlexibleDouble(from: c, forKey: .unitEstimatedValueVnd)
        let ver = Self.decodeFlexibleInt(from: c, forKey: .version) ?? 1

        self.init(
            holdingId: holdingId,
            assetId: assetId,
            assetCode: assetCode,
            displayName: displayName,
            assetClass: assetClass,
            costCategoryCode: try c.decodeIfPresent(String.self, forKey: .costCategoryCode),
            warehouseName: try c.decodeIfPresent(String.self, forKey: .warehouseName),
            assignedQuantity: qty,
            serialOrImei: try c.decodeIfPresent(String.self, forKey: .serialOrImei),
            simPhoneNumber: try c.decodeIfPresent(String.self, forKey: .simPhoneNumber),
            simCarrier: try c.decodeIfPresent(String.self, forKey: .simCarrier),
            accountIdentifier: try c.decodeIfPresent(String.self, forKey: .accountIdentifier),
            seatOrSubIdentifier: try c.decodeIfPresent(String.self, forKey: .seatOrSubIdentifier),
            unitEstimatedValueVnd: unitVal,
            assignedAt: try c.decodeIfPresent(String.self, forKey: .assignedAt) ?? "",
            assignedByDisplayName: try c.decodeIfPresent(String.self, forKey: .assignedByDisplayName),
            acknowledgedAt: try c.decodeIfPresent(String.self, forKey: .acknowledgedAt),
            returnedAt: try c.decodeIfPresent(String.self, forKey: .returnedAt),
            handoverNote: try c.decodeIfPresent(String.self, forKey: .handoverNote),
            version: ver
        )
    }

    fileprivate static func cleanOptional(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    fileprivate static func decodeFlexibleDouble<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) -> Double? {
        if let d = try? container.decodeIfPresent(Double.self, forKey: key) { return d }
        if let i = try? container.decodeIfPresent(Int64.self, forKey: key) { return Double(i) }
        if let s = try? container.decodeIfPresent(String.self, forKey: key),
           let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        return nil
    }

    fileprivate static func decodeFlexibleInt<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) -> Int? {
        if let i = try? container.decodeIfPresent(Int.self, forKey: key) { return i }
        if let s = try? container.decodeIfPresent(String.self, forKey: key),
           let parsed = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        return nil
    }
}

public struct AssetPersonHoldingsSummary: Equatable, Sendable, Codable {
    public let activeCount: Int
    public let unacknowledgedCount: Int
    public let totalEstimatedValueVnd: Double

    enum CodingKeys: String, CodingKey {
        case activeCount = "active_count"
        case unacknowledgedCount = "unacknowledged_count"
        case totalEstimatedValueVnd = "total_estimated_value_vnd"
    }

    public init(
        activeCount: Int = 0,
        unacknowledgedCount: Int = 0,
        totalEstimatedValueVnd: Double = 0
    ) {
        self.activeCount = max(0, activeCount)
        self.unacknowledgedCount = max(0, unacknowledgedCount)
        self.totalEstimatedValueVnd = max(0, totalEstimatedValueVnd)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let active = AssetPersonHoldingItem.decodeFlexibleInt(from: c, forKey: .activeCount) ?? 0
        let unack = AssetPersonHoldingItem.decodeFlexibleInt(from: c, forKey: .unacknowledgedCount) ?? 0
        let totalVal = AssetPersonHoldingItem.decodeFlexibleDouble(from: c, forKey: .totalEstimatedValueVnd) ?? 0
        self.init(activeCount: active, unacknowledgedCount: unack, totalEstimatedValueVnd: totalVal)
    }
}

public struct AssetPersonHoldingsData: Equatable, Sendable, Codable {
    public let personId: String?
    public let activeHoldings: [AssetPersonHoldingItem]
    public let historicalHoldings: [AssetPersonHoldingItem]
    public let summary: AssetPersonHoldingsSummary

    enum CodingKeys: String, CodingKey {
        case personId = "person_id"
        case activeHoldings = "active_holdings"
        case historicalHoldings = "historical_holdings"
        case summary
    }

    public init(
        personId: String? = nil,
        activeHoldings: [AssetPersonHoldingItem] = [],
        historicalHoldings: [AssetPersonHoldingItem] = [],
        summary: AssetPersonHoldingsSummary? = nil
    ) {
        self.personId = AssetPersonHoldingItem.cleanOptional(personId)
        self.activeHoldings = activeHoldings
        self.historicalHoldings = historicalHoldings
        if let summary {
            self.summary = summary
        } else {
            let unack = activeHoldings.filter { !$0.isAcknowledged }.count
            let totalVal = activeHoldings.reduce(0.0) { $0 + (($1.unitEstimatedValueVnd ?? 0) * $1.assignedQuantity) }
            self.summary = AssetPersonHoldingsSummary(
                activeCount: activeHoldings.count,
                unacknowledgedCount: unack,
                totalEstimatedValueVnd: totalVal
            )
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let personId = try c.decodeIfPresent(String.self, forKey: .personId)
        let active = try c.decodeIfPresent([AssetPersonHoldingItem].self, forKey: .activeHoldings) ?? []
        let historical = try c.decodeIfPresent([AssetPersonHoldingItem].self, forKey: .historicalHoldings) ?? []
        let summary = try c.decodeIfPresent(AssetPersonHoldingsSummary.self, forKey: .summary)
        self.init(personId: personId, activeHoldings: active, historicalHoldings: historical, summary: summary)
    }
}

public struct AssetNotificationItem: Identifiable, Equatable, Sendable, Codable {
    public var id: String { notificationId }
    public let notificationId: String
    public let eventType: String
    public let title: String
    public let body: String
    public let assetId: String?
    public let assetCode: String?
    public let assetDisplayName: String?
    public let holdingId: String?
    public let deepLinkPath: String?
    public let readAt: String?
    public let isRead: Bool
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case notificationId = "notification_id"
        case fallbackId = "id"
        case eventType = "event_type"
        case notificationType = "notification_type"
        case title
        case body
        case message
        case actionSummary = "action_summary"
        case assetId = "asset_id"
        case assetCode = "asset_code"
        case assetDisplayName = "asset_display_name"
        case displayName = "display_name"
        case holdingId = "holding_id"
        case deepLinkPath = "deep_link_path"
        case readAt = "read_at"
        case isRead = "is_read"
        case createdAt = "created_at"
    }

    public init(
        notificationId: String,
        eventType: String = "",
        title: String = "",
        body: String = "",
        assetId: String? = nil,
        assetCode: String? = nil,
        assetDisplayName: String? = nil,
        holdingId: String? = nil,
        deepLinkPath: String? = nil,
        readAt: String? = nil,
        isRead: Bool? = nil,
        createdAt: String = ""
    ) {
        self.notificationId = notificationId
        self.eventType = eventType
        let cleanReadAt = AssetPersonHoldingItem.cleanOptional(readAt)
        self.readAt = cleanReadAt
        self.isRead = isRead ?? (cleanReadAt != nil)
        self.assetId = AssetPersonHoldingItem.cleanOptional(assetId)
        self.assetCode = AssetPersonHoldingItem.cleanOptional(assetCode)
        self.assetDisplayName = AssetPersonHoldingItem.cleanOptional(assetDisplayName)
        self.holdingId = AssetPersonHoldingItem.cleanOptional(holdingId)
        self.deepLinkPath = AssetPersonHoldingItem.cleanOptional(deepLinkPath)
        self.createdAt = createdAt

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            self.title = trimmedTitle
        } else {
            self.title = AssetHoldingsContract.eventTypeTitleVi(eventType)
        }
        self.body = body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let primaryId = try c.decodeIfPresent(String.self, forKey: .notificationId)
        let fallbackId = try c.decodeIfPresent(String.self, forKey: .fallbackId)
        let nId = primaryId ?? fallbackId ?? ""

        let primaryEvType = try c.decodeIfPresent(String.self, forKey: .eventType)
        let fallbackEvType = try c.decodeIfPresent(String.self, forKey: .notificationType)
        let evType = primaryEvType ?? fallbackEvType ?? ""

        let title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""

        let primaryBody = try c.decodeIfPresent(String.self, forKey: .body)
        let fallbackMessage = try c.decodeIfPresent(String.self, forKey: .message)
        let fallbackActionSummary = try c.decodeIfPresent(String.self, forKey: .actionSummary)
        let body = primaryBody ?? fallbackMessage ?? fallbackActionSummary ?? ""

        let primaryAssetName = try c.decodeIfPresent(String.self, forKey: .assetDisplayName)
        let fallbackAssetName = try c.decodeIfPresent(String.self, forKey: .displayName)
        let assetName = primaryAssetName ?? fallbackAssetName
        let readAt = try c.decodeIfPresent(String.self, forKey: .readAt)
        let explicitIsRead = try c.decodeIfPresent(Bool.self, forKey: .isRead)

        self.init(
            notificationId: nId,
            eventType: evType,
            title: title,
            body: body,
            assetId: try c.decodeIfPresent(String.self, forKey: .assetId),
            assetCode: try c.decodeIfPresent(String.self, forKey: .assetCode),
            assetDisplayName: assetName,
            holdingId: try c.decodeIfPresent(String.self, forKey: .holdingId),
            deepLinkPath: try c.decodeIfPresent(String.self, forKey: .deepLinkPath),
            readAt: readAt,
            isRead: explicitIsRead,
            createdAt: try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(notificationId, forKey: .notificationId)
        try c.encode(eventType, forKey: .eventType)
        try c.encode(title, forKey: .title)
        try c.encode(body, forKey: .body)
        try c.encodeIfPresent(assetId, forKey: .assetId)
        try c.encodeIfPresent(assetCode, forKey: .assetCode)
        try c.encodeIfPresent(assetDisplayName, forKey: .assetDisplayName)
        try c.encodeIfPresent(holdingId, forKey: .holdingId)
        try c.encodeIfPresent(deepLinkPath, forKey: .deepLinkPath)
        try c.encodeIfPresent(readAt, forKey: .readAt)
        try c.encode(isRead, forKey: .isRead)
        try c.encode(createdAt, forKey: .createdAt)
    }
}

public struct AssetNotificationsData: Equatable, Sendable, Codable {
    public let unreadCount: Int
    public let items: [AssetNotificationItem]

    enum CodingKeys: String, CodingKey {
        case unreadCount = "unread_count"
        case items
    }

    public init(unreadCount: Int = 0, items: [AssetNotificationItem] = []) {
        self.unreadCount = max(0, unreadCount)
        self.items = items
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let items = try c.decodeIfPresent([AssetNotificationItem].self, forKey: .items) ?? []
        let unread = AssetPersonHoldingItem.decodeFlexibleInt(from: c, forKey: .unreadCount)
            ?? items.filter { !$0.isRead }.count
        self.init(unreadCount: unread, items: items)
    }
}

// MARK: - Asset Holdings Contract & Parsers

public enum AssetHoldingsContract {
    public static func eventTypeTitleVi(_ eventType: String?) -> String {
        switch (eventType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "asset_handover_pending", "handover_pending":
            return "Tài sản mới chờ xác nhận bàn giao"
        case "asset_handover_acknowledged", "handover_acknowledged":
            return "Đã xác nhận nhận bàn giao tài sản"
        case "asset_returned", "handover_returned":
            return "Đã thu hồi / hoàn trả tài sản"
        default:
            return "Thông báo bàn giao tài sản"
        }
    }

    public static func formatEstimatedVnd(_ value: Double?) -> String {
        guard let value, value.isFinite, value > 0 else { return "0 ₫" }
        return HomeLabels.formatVnd(Int64(value.rounded()))
    }

    public static func parseHoldingItem(_ obj: [String: Any]) -> AssetPersonHoldingItem? {
        let holdingId = obj.optString("holding_id", "id")
        let assetId = obj.optString("asset_id")
        guard !holdingId.isEmpty || !assetId.isEmpty else { return nil }
        let assetCode = obj.optString("asset_code")
        let displayName = obj.optString("display_name", defaultValue: assetCode)
        let qty = obj.optNullableDouble("assigned_quantity") ?? 1.0
        let unitVal = obj.optNullableDouble("unit_estimated_value_vnd")
        return AssetPersonHoldingItem(
            holdingId: holdingId.isEmpty ? assetId : holdingId,
            assetId: assetId,
            assetCode: assetCode,
            displayName: displayName,
            assetClass: obj.optString("asset_class", defaultValue: "PHYSICAL"),
            costCategoryCode: obj.optNullableString("cost_category_code"),
            warehouseName: obj.optNullableString("warehouse_name"),
            assignedQuantity: qty > 0 ? qty : 1.0,
            serialOrImei: obj.optNullableString("serial_or_imei"),
            simPhoneNumber: obj.optNullableString("sim_phone_number"),
            simCarrier: obj.optNullableString("sim_carrier"),
            accountIdentifier: obj.optNullableString("account_identifier"),
            seatOrSubIdentifier: obj.optNullableString("seat_or_sub_identifier"),
            unitEstimatedValueVnd: unitVal,
            assignedAt: obj.optString("assigned_at"),
            assignedByDisplayName: obj.optNullableString("assigned_by_display_name"),
            acknowledgedAt: obj.optNullableString("acknowledged_at"),
            returnedAt: obj.optNullableString("returned_at"),
            handoverNote: obj.optNullableString("handover_note"),
            version: max(1, obj.optInt("version", defaultValue: 1))
        )
    }

    public static func parsePersonHoldingsResponse(_ root: [String: Any]) -> AssetPersonHoldingsData {
        let data = (root["data"] as? [String: Any]) ?? root
        let active = data.optObjectArray("active_holdings").compactMap { parseHoldingItem($0) }
        let historical = data.optObjectArray("historical_holdings").compactMap { parseHoldingItem($0) }
        let summary: AssetPersonHoldingsSummary? = (data["summary"] as? [String: Any]).map { sumObj in
            AssetPersonHoldingsSummary(
                activeCount: sumObj.optInt("active_count", defaultValue: active.count),
                unacknowledgedCount: sumObj.optInt(
                    "unacknowledged_count",
                    defaultValue: active.filter { !$0.isAcknowledged }.count
                ),
                totalEstimatedValueVnd: sumObj.optDouble("total_estimated_value_vnd", defaultValue: 0)
            )
        }
        return AssetPersonHoldingsData(
            personId: data.optNullableString("person_id"),
            activeHoldings: active,
            historicalHoldings: historical,
            summary: summary
        )
    }

    public static func parseNotificationsResponse(_ root: [String: Any]) -> AssetNotificationsData {
        let data = (root["data"] as? [String: Any]) ?? root
        let items = data.optObjectArray("items", "notifications").compactMap { row -> AssetNotificationItem? in
            let nId = row.optString("notification_id", "id")
            guard !nId.isEmpty else { return nil }
            let readAt = row.optNullableString("read_at")
            let explicitIsRead: Bool? = (row["is_read"] as? Bool) ?? ((row["is_read"] as? NSNumber)?.boolValue)
            return AssetNotificationItem(
                notificationId: nId,
                eventType: row.optString("event_type", "notification_type", "event_key"),
                title: row.optString("title"),
                body: row.optString("body", "message", "action_summary"),
                assetId: row.optNullableString("asset_id"),
                assetCode: row.optNullableString("asset_code"),
                assetDisplayName: row.optNullableString("asset_display_name", "display_name"),
                holdingId: row.optNullableString("holding_id"),
                deepLinkPath: row.optNullableString("deep_link_path"),
                readAt: readAt,
                isRead: explicitIsRead ?? (readAt != nil),
                createdAt: row.optString("created_at")
            )
        }
        let unreadCount = data.optInt("unread_count", defaultValue: items.filter { !$0.isRead }.count)
        return AssetNotificationsData(unreadCount: unreadCount, items: items)
    }

    public static func buildAcknowledgePayload(holdingId: String, expectedVersion: Int) -> [String: Any] {
        [
            "holding_id": holdingId.trimmingCharacters(in: .whitespacesAndNewlines),
            "expected_version": max(1, expectedVersion)
        ]
    }
}

// MARK: - Asset Holdings HTTP Service

public final class AssetHoldingsService: @unchecked Sendable {
    public static let shared = AssetHoldingsService()

    private let httpClient: BackendHttpClient

    public init(httpClient: BackendHttpClient = .shared) {
        self.httpClient = httpClient
    }

    /// `GET /api/assets/person-holdings`
    public func fetchPersonHoldings() async -> MiniBiApiResult<AssetPersonHoldingsData> {
        let response = await httpClient.request(
            method: "GET",
            path: "/api/assets/person-holdings"
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không thể tải danh sách tài sản của tôi.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        if let ok = root["ok"] as? Bool, !ok {
            let (_, msg) = BackendHttpClient.extractErrorDetails(
                statusCode: response.statusCode,
                jsonObject: root,
                rawBody: response.rawBody
            )
            return .failure(
                message: msg ?? "Không thể tải danh sách tài sản của tôi.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(AssetHoldingsContract.parsePersonHoldingsResponse(root), statusCode: response.statusCode)
    }

    /// `POST /api/assets/{assetId}/acknowledge`
    public func acknowledgeHolding(
        assetId: String,
        holdingId: String,
        expectedVersion: Int,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<Bool> {
        let cleanAssetId = assetId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHoldingId = holdingId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanAssetId.isEmpty, !cleanHoldingId.isEmpty else {
            return .failure(message: "Không xác định được mã tài sản hoặc đợt bàn giao.")
        }
        let encodedAssetId = cleanAssetId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanAssetId
        let cleanIdem = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let body = AssetHoldingsContract.buildAcknowledgePayload(
            holdingId: cleanHoldingId,
            expectedVersion: expectedVersion
        )
        let response = await httpClient.request(
            method: "POST",
            path: "/api/assets/\(encodedAssetId)/acknowledge",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdem]
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Xác nhận nhận bàn giao tài sản thất bại.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(true, statusCode: response.statusCode)
    }

    /// `GET /api/assets/notifications?limit=30`
    public func fetchNotifications(limit: Int = 30) async -> MiniBiApiResult<AssetNotificationsData> {
        let clampedLimit = min(max(limit, 1), 100)
        let response = await httpClient.request(
            method: "GET",
            path: "/api/assets/notifications",
            queryItems: [URLQueryItem(name: "limit", value: String(clampedLimit))]
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không thể tải thông báo bàn giao tài sản.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(AssetHoldingsContract.parseNotificationsResponse(root), statusCode: response.statusCode)
    }

    /// `POST /api/assets/notifications` (`{ "notification_id": id, "mark_all": false }`)
    public func markNotificationRead(notificationId: String) async -> MiniBiApiResult<Bool> {
        let cleanId = notificationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Thiếu mã thông báo cần đánh dấu đã đọc.")
        }
        let response = await httpClient.request(
            method: "POST",
            path: "/api/assets/notifications",
            jsonBody: [
                "notification_id": cleanId,
                "mark_all": false
            ]
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể đánh dấu đã đọc thông báo bàn giao.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(true, statusCode: response.statusCode)
    }

    /// `POST /api/assets/notifications` (`{ "mark_all": true }`)
    public func markAllNotificationsRead() async -> MiniBiApiResult<Bool> {
        let response = await httpClient.request(
            method: "POST",
            path: "/api/assets/notifications",
            jsonBody: ["mark_all": true]
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể đánh dấu đã đọc tất cả thông báo bàn giao.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(true, statusCode: response.statusCode)
    }
}
