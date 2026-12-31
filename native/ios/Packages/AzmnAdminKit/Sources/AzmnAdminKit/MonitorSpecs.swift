import Foundation

/// A tab: a server value and the l10n key of its label. The audit log's actor tabs keep the server's own words
/// ("ADMIN", "SELLER", ...) because the Flutter screen does too - they are values, not sentences.
public struct MonitorTab: Equatable, Sendable {
    public let key: String
    public let labelKey: String?
    public let literal: String?

    public init(_ key: String, labelKey: String? = nil, literal: String? = nil) {
        self.key = key
        self.labelKey = labelKey
        self.literal = literal
    }
}

/// The monitoring screens as data: title, the server permission that opens the screen, its tabs and whether a row opens a
/// detail. One list screen renders all of them, exactly like the Flutter `monitorSpecs` table and the Android twin.
public struct MonitorSpec: Identifiable, Equatable, Sendable {
    public let id: String
    public let permission: String
    public let alsoPermission: String?
    public let titleKey: String
    public let tabs: [MonitorTab]
    public let searchHintKey: String?
    public let hasDetail: Bool

    public init(id: String, permission: String, alsoPermission: String? = nil, titleKey: String,
                tabs: [MonitorTab], searchHintKey: String? = nil, hasDetail: Bool = true) {
        self.id = id
        self.permission = permission
        self.alsoPermission = alsoPermission
        self.titleKey = titleKey
        self.tabs = tabs
        self.searchHintKey = searchHintKey
        self.hasDetail = hasDetail
    }

    public func allowedFor(_ permissions: [String]) -> Bool {
        permissions.contains(permission) || (alsoPermission.map(permissions.contains) ?? false)
    }
}

public let monitorSpecs: [MonitorSpec] = [
    MonitorSpec(id: "coupons", permission: "promo.manage", titleKey: "adminCoupons", tabs: [
        MonitorTab("all", labelKey: "adminTabAll"),
        MonitorTab("ACTIVE", labelKey: "adminTabActive"),
        MonitorTab("PENDING_APPROVAL", labelKey: "adminTabPending"),
        MonitorTab("PAUSED", labelKey: "adminTabPaused"),
        MonitorTab("EXPIRED", labelKey: "adminTabExpired"),
    ]),
    MonitorSpec(id: "flash-deals", permission: "promo.manage", titleKey: "adminFlashDeals", tabs: [
        MonitorTab("PENDING_APPROVAL", labelKey: "adminTabPending"),
        MonitorTab("ACTIVE", labelKey: "adminTabActive"),
        MonitorTab("ENDED", labelKey: "adminTabEnded"),
        MonitorTab("REJECTED", labelKey: "adminTabRejected"),
    ], hasDetail: false),
    MonitorSpec(id: "sellers", permission: "sellers.review", titleKey: "adminSellerApplications", tabs: [
        MonitorTab("pending", labelKey: "adminTabPending"),
        MonitorTab("info", labelKey: "adminTabNeedsInfo"),
    ]),
    MonitorSpec(id: "identity", permission: "identity.view", titleKey: "adminIdentityReviews", tabs: [
        MonitorTab("pending", labelKey: "adminTabPending"),
        MonitorTab("action", labelKey: "adminTabWaitingCustomer"),
        MonitorTab("approved", labelKey: "adminTabApproved"),
        MonitorTab("rejected", labelKey: "adminTabRejected"),
    ]),
    MonitorSpec(id: "orders", permission: "orders.view", titleKey: "adminOrders", tabs: [
        MonitorTab("all", labelKey: "adminTabAllOrders"),
        MonitorTab("followup", labelKey: "adminTabFollowUp"),
    ], searchHintKey: "adminSearchOrders"),
    MonitorSpec(id: "deals", permission: "deals.view", titleKey: "adminDeals", tabs: [
        MonitorTab("active", labelKey: "adminTabActive"),
        MonitorTab("disputed", labelKey: "adminTabDisputed"),
        MonitorTab("done", labelKey: "adminTabDone"),
    ]),
    MonitorSpec(id: "disputes", permission: "disputes.manage", titleKey: "adminDisputes", tabs: [
        MonitorTab("open", labelKey: "adminTabOpen"),
        MonitorTab("mine", labelKey: "adminTabMine"),
        MonitorTab("closed", labelKey: "adminTabClosed"),
    ]),
    MonitorSpec(id: "closures", permission: "customers.view", alsoPermission: "customers.manage",
                titleKey: "adminAccountClosures", tabs: [
        MonitorTab("open", labelKey: "adminTabOpen"),
        MonitorTab("closed", labelKey: "adminTabClosed"),
    ], hasDetail: false),
    MonitorSpec(id: "audit", permission: "audit.view", titleKey: "adminAuditLog", tabs: [
        MonitorTab("all", labelKey: "adminActorAll"),
        MonitorTab("ADMIN", literal: "ADMIN"),
        MonitorTab("SELLER", literal: "SELLER"),
        MonitorTab("CUSTOMER", literal: "CUSTOMER"),
        MonitorTab("SYSTEM", literal: "SYSTEM"),
    ], searchHintKey: "adminFilterAction", hasDetail: false),
    MonitorSpec(id: "returns", permission: "returns.manage", titleKey: "adminReturns", tabs: [
        MonitorTab("pending", labelKey: "adminTabReturnsPending"),
        MonitorTab("action", labelKey: "adminTabReturnsActive"),
        MonitorTab("done", labelKey: "adminTabReturnsDone"),
    ], searchHintKey: "adminSearchReturns"),
    MonitorSpec(id: "cod", permission: "payments.view", titleKey: "adminCod", tabs: [
        MonitorTab("awaiting", labelKey: "adminTabCodAwaiting"),
        MonitorTab("shortfalls", labelKey: "adminTabCodShortfalls"),
    ], hasDetail: false),
    MonitorSpec(id: "customers", permission: "customers.view", titleKey: "adminCustomers", tabs: [
        MonitorTab("all", labelKey: "adminTabAllCustomers"),
    ], searchHintKey: "adminSearchCustomers"),
    MonitorSpec(id: "support", permission: "support.manage", titleKey: "adminSupportInbox", tabs: [
        MonitorTab("open", labelKey: "adminTabOpen"),
        MonitorTab("mine", labelKey: "adminTabMine"),
        MonitorTab("closed", labelKey: "adminTabClosed"),
    ]),
    MonitorSpec(id: "alerts", permission: "notifications.manage", alsoPermission: "settings.manage",
                titleKey: "adminAlertsInbox", tabs: [
        MonitorTab("all", labelKey: "adminTabAllAlerts"),
        MonitorTab("OVERDUE", labelKey: "adminStageOverdue"),
        MonitorTab("DUE", labelKey: "adminStageDue"),
        MonitorTab("PRE_DEADLINE", labelKey: "adminStagePre"),
    ], hasDetail: false),
]

public func monitorSpec(_ id: String) -> MonitorSpec? { monitorSpecs.first { $0.id == id } }
