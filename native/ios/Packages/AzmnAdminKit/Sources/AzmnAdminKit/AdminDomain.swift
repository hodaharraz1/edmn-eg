import Foundation

/// What the admin screens render, independent of the generated client: the same split the Android admin app keeps
/// (AdminDomain.kt), so the tests build the models by hand and the wire mapping stays in one file.
///
/// Money is ALWAYS integer piastres, exactly as the API sends it, and is formatted once in the view (AdminFormat.egp).
public struct AdminProfile: Equatable, Sendable {
    public let id: String
    public let fullName: String
    public let email: String?
    public let permissions: [String]

    public init(id: String, fullName: String, email: String?, permissions: [String]) {
        self.id = id
        self.fullName = fullName
        self.email = email
        self.permissions = permissions
    }

    public func allows(_ permission: String?) -> Bool {
        guard let permission else { return true }
        return permissions.contains(permission)
    }
}

public struct Kpis: Equatable, Sendable {
    public let gmv: Int?
    public let revenue: Int?
    public let ordersPaid: Int?
    public let ordersTotal: Int?
    public let deals: Int?
    public let activeBuyers: Int?
    public let activeSellers: Int?
    public let returnRate: Double
    public let disputeRate: Double
}

public struct Queues: Equatable, Sendable {
    public let pendingSellers: Int
    public let pendingProducts: Int
    public let pendingPayments: Int
    public let pendingWithdrawals: Int
    public let pendingWithdrawalsAmount: Int?
    public let pendingRefunds: Int
    public let openDisputes: Int
    public let openTickets: Int
    public let unconfirmedDeliveries: Int
}

public struct RankRow: Equatable, Sendable {
    public let name: String
    public let gmv: Int?
}

public struct Dashboard: Equatable, Sendable {
    public let range: String
    public let realMoney: Bool
    public let kpis: Kpis
    public let queues: Queues
    public let topCategories: [RankRow]
    public let topSellers: [RankRow]
}

/// One row of any monitoring list. `status` stays the server's code: the label and the tone are decided at render time.
public struct MonitorRow: Identifiable, Equatable, Sendable {
    public let id: String
    /// Opens `<spec>/<detailId>` when set (a follow-up row opens its parent order).
    public let detailId: String?
    public let title: String
    public let subtitle: String?
    public let status: String
    public let amount: Int?
    public let badge: String?
    public let at: Date?

    public init(id: String, detailId: String? = nil, title: String, subtitle: String? = nil, status: String,
                amount: Int? = nil, badge: String? = nil, at: Date? = nil) {
        self.id = id
        self.detailId = detailId
        self.title = title
        self.subtitle = subtitle
        self.status = status
        self.amount = amount
        self.badge = badge
        self.at = at
    }
}

/// A page of rows plus the page number the next "load more" asks for (the audit log pages by keyset, so there the number
/// is the `before` cursor the server returned). Nil means the end.
public struct MonitorPage: Equatable, Sendable {
    public let rows: [MonitorRow]
    public let nextPage: Int?

    public init(_ rows: [MonitorRow], nextPage: Int? = nil) {
        self.rows = rows
        self.nextPage = nextPage
    }
}

/// A label/value pair. Exactly one of `text` and `money` is set; `ltr` keeps ids, emails and tracking numbers readable.
public struct DetailField: Identifiable, Equatable, Sendable {
    public var id: String { [labelKey ?? "", label ?? "", text ?? "", String(money ?? -1)].joined(separator: "|") }
    public let labelKey: String?
    public let label: String?
    public let text: String?
    public let valueKey: String?
    public let money: Int?
    public let ltr: Bool
    public let ok: Bool?
    public let prefixKey: String?
    public let suffixKey: String?

    public init(labelKey: String? = nil, label: String? = nil, text: String? = nil, valueKey: String? = nil,
                money: Int? = nil, ltr: Bool = false, ok: Bool? = nil, prefixKey: String? = nil,
                suffixKey: String? = nil) {
        self.labelKey = labelKey
        self.label = label
        self.text = text
        self.valueKey = valueKey
        self.money = money
        self.ltr = ltr
        self.ok = ok
        self.prefixKey = prefixKey
        self.suffixKey = suffixKey
    }
}

public struct TimelineEntry: Identifiable, Equatable, Sendable {
    public var id: String { [status, detail ?? "", at.map { String($0.timeIntervalSince1970) } ?? ""].joined(separator: "|") }
    public let status: String
    public let at: Date?
    public let detail: String?
}

/// A message bubble (dispute messages, support replies): `internal` paints the staff-only background.
public struct DetailNote: Identifiable, Equatable, Sendable {
    public let id: String
    public let header: String
    public let body: String
    public let `internal`: Bool
    public let staff: Bool
}

public struct DetailSection: Identifiable, Equatable, Sendable {
    public var id: String { titleKey ?? title ?? UUID().uuidString }
    public let titleKey: String?
    public let title: String?
    public let fields: [DetailField]
    public let notes: [DetailNote]
    public let timeline: [TimelineEntry]
}

/// A whole detail screen, already assembled from the server's answer: one renderer, so a new entity is a mapping.
public struct AdminDetail: Equatable, Sendable {
    public let status: String
    public let sections: [DetailSection]
    public let noticeKey: String?
    public let open: Bool
    public let actionId: String?
}

public struct Assignee: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String?
    public let isMe: Bool
}

public struct SafetyReportRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let targetLabel: String
    public let reason: String
    public let status: String
    public let note: String?
    public let resolutionNote: String?
}

public struct SafetyPage: Equatable, Sendable {
    public let rows: [SafetyReportRow]
    public let counts: [String: Int]

    public func count(_ status: String) -> Int { counts[status] ?? 0 }
}

public struct AdminDeviceSession: Identifiable, Equatable, Sendable {
    public let id: String
    public let scope: String
    public let current: Bool
    public let createdAt: Date?
    public let lastSeenAt: Date?
    public let expiresAt: Date?
    public let device: String?
}

public struct ClassifiedRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let section: String
    public let categoryLabel: String
    public let title: String
    public let description: String
    public let pricePiastres: Int
    public let area: String
    public let governorateName: String
    public let advertiserName: String
    public let status: String
    public let rejectionReason: String?
    public let createdAt: Date?
}

public struct ClassifiedPage: Equatable, Sendable {
    public let rows: [ClassifiedRow]
    public let pending: Int?
}

/// A refusal the UI can name, with the server's own code (`step_up_required`, `mfa_required`, `forbidden`, ...).
public struct AdminFailure: Error, Equatable, Sendable {
    public let code: String?
    public let message: String?
    public let transient: Bool

    public init(_ code: String?, message: String? = nil, transient: Bool = false) {
        self.code = code
        self.message = message
        self.transient = transient
    }
}

/// One key per intent: a retry after a dropped response replays instead of acting twice.
public func newIdempotencyKey() -> String { UUID().uuidString }
