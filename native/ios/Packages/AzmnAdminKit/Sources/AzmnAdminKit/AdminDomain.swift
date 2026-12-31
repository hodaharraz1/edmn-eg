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

    public init(gmv: Int?, revenue: Int?, ordersPaid: Int?, ordersTotal: Int?, deals: Int?, activeBuyers: Int?, activeSellers: Int?, returnRate: Double, disputeRate: Double) {
        self.gmv = gmv
        self.revenue = revenue
        self.ordersPaid = ordersPaid
        self.ordersTotal = ordersTotal
        self.deals = deals
        self.activeBuyers = activeBuyers
        self.activeSellers = activeSellers
        self.returnRate = returnRate
        self.disputeRate = disputeRate
    }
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

    public init(pendingSellers: Int, pendingProducts: Int, pendingPayments: Int, pendingWithdrawals: Int, pendingWithdrawalsAmount: Int?, pendingRefunds: Int, openDisputes: Int, openTickets: Int, unconfirmedDeliveries: Int) {
        self.pendingSellers = pendingSellers
        self.pendingProducts = pendingProducts
        self.pendingPayments = pendingPayments
        self.pendingWithdrawals = pendingWithdrawals
        self.pendingWithdrawalsAmount = pendingWithdrawalsAmount
        self.pendingRefunds = pendingRefunds
        self.openDisputes = openDisputes
        self.openTickets = openTickets
        self.unconfirmedDeliveries = unconfirmedDeliveries
    }
}

public struct RankRow: Equatable, Sendable {
    public let name: String
    public let gmv: Int?

    public init(name: String, gmv: Int?) {
        self.name = name
        self.gmv = gmv
    }
}

public struct Dashboard: Equatable, Sendable {
    public let range: String
    public let realMoney: Bool
    public let kpis: Kpis
    public let queues: Queues
    public let topCategories: [RankRow]
    public let topSellers: [RankRow]

    public init(range: String, realMoney: Bool, kpis: Kpis, queues: Queues, topCategories: [RankRow], topSellers: [RankRow]) {
        self.range = range
        self.realMoney = realMoney
        self.kpis = kpis
        self.queues = queues
        self.topCategories = topCategories
        self.topSellers = topSellers
    }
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

    public init(status: String, at: Date?, detail: String?) {
        self.status = status
        self.at = at
        self.detail = detail
    }
}

/// A message bubble (dispute messages, support replies): `internal` paints the staff-only background.
public struct DetailNote: Identifiable, Equatable, Sendable {
    public let id: String
    public let header: String
    public let body: String
    public let `internal`: Bool
    public let staff: Bool

    public init(id: String, header: String, body: String, `internal`: Bool, staff: Bool) {
        self.id = id
        self.header = header
        self.body = body
        self.`internal` = `internal`
        self.staff = staff
    }
}

public struct DetailSection: Identifiable, Equatable, Sendable {
    public var id: String { titleKey ?? title ?? UUID().uuidString }
    public let titleKey: String?
    public let title: String?
    public let fields: [DetailField]
    public let notes: [DetailNote]
    public let timeline: [TimelineEntry]

    public init(titleKey: String?, title: String?, fields: [DetailField], notes: [DetailNote], timeline: [TimelineEntry]) {
        self.titleKey = titleKey
        self.title = title
        self.fields = fields
        self.notes = notes
        self.timeline = timeline
    }
}

/// A whole detail screen, already assembled from the server's answer: one renderer, so a new entity is a mapping.
public struct AdminDetail: Equatable, Sendable {
    public let status: String
    public let sections: [DetailSection]
    public let noticeKey: String?
    public let open: Bool
    public let actionId: String?

    public init(status: String, sections: [DetailSection], noticeKey: String?, open: Bool, actionId: String?) {
        self.status = status
        self.sections = sections
        self.noticeKey = noticeKey
        self.open = open
        self.actionId = actionId
    }
}

public struct Assignee: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String?
    public let isMe: Bool

    public init(id: String, name: String?, isMe: Bool) {
        self.id = id
        self.name = name
        self.isMe = isMe
    }
}

public struct SafetyReportRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let targetLabel: String
    public let reason: String
    public let status: String
    public let note: String?
    public let resolutionNote: String?

    public init(id: String, targetLabel: String, reason: String, status: String, note: String?, resolutionNote: String?) {
        self.id = id
        self.targetLabel = targetLabel
        self.reason = reason
        self.status = status
        self.note = note
        self.resolutionNote = resolutionNote
    }
}

public struct SafetyPage: Equatable, Sendable {
    public let rows: [SafetyReportRow]
    public let counts: [String: Int]

    public func count(_ status: String) -> Int { counts[status] ?? 0 }

    public init(rows: [SafetyReportRow], counts: [String: Int]) {
        self.rows = rows
        self.counts = counts
    }
}

public struct AdminDeviceSession: Identifiable, Equatable, Sendable {
    public let id: String
    public let scope: String
    public let current: Bool
    public let createdAt: Date?
    public let lastSeenAt: Date?
    public let expiresAt: Date?
    public let device: String?

    public init(id: String, scope: String, current: Bool, createdAt: Date?, lastSeenAt: Date?, expiresAt: Date?, device: String?) {
        self.id = id
        self.scope = scope
        self.current = current
        self.createdAt = createdAt
        self.lastSeenAt = lastSeenAt
        self.expiresAt = expiresAt
        self.device = device
    }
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

    public init(id: String, section: String, categoryLabel: String, title: String, description: String, pricePiastres: Int, area: String, governorateName: String, advertiserName: String, status: String, rejectionReason: String?, createdAt: Date?) {
        self.id = id
        self.section = section
        self.categoryLabel = categoryLabel
        self.title = title
        self.description = description
        self.pricePiastres = pricePiastres
        self.area = area
        self.governorateName = governorateName
        self.advertiserName = advertiserName
        self.status = status
        self.rejectionReason = rejectionReason
        self.createdAt = createdAt
    }
}

public struct ClassifiedPage: Equatable, Sendable {
    public let rows: [ClassifiedRow]
    public let pending: Int?

    public init(rows: [ClassifiedRow], pending: Int?) {
        self.rows = rows
        self.pending = pending
    }
}

/// One legal document as the public content endpoint returns it: the terms, or the privacy policy.
///
/// `approved` false means the server is still serving draft wording. The screen shows the document either way and does
/// not mark it itself, because an admin who has to accept the terms is better served by the words than by a warning.
public struct AdminLegalDocument: Equatable, Sendable {
    public let slug: String
    public let title: String
    public let body: String
    public let approved: Bool

    public init(slug: String, title: String, body: String, approved: Bool) {
        self.slug = slug
        self.title = title
        self.body = body
        self.approved = approved
    }
}

/// A refusal the UI can name, with the server's own code (`step_up_required`, `mfa_required`, `forbidden`, ...).
public struct AdminFailure: Error, Equatable, Sendable {
    public let code: String?
    public let message: String?
    public let transient: Bool
    /// The server's per-field reasons from a `validation_failed` problem (`fieldErrors` of the problem document), empty
    /// on every other refusal. This is the one field SEC-194 needs and the only thing the shared type gained for it.
    public let fieldErrors: [String: [String]]

    public init(_ code: String?, message: String? = nil, transient: Bool = false, fieldErrors: [String: [String]] = [:]) {
        self.code = code
        self.message = message
        self.transient = transient
        self.fieldErrors = fieldErrors
    }

    /// SEC-194: the server wants a CAPTCHA answer with this sign-in. It answers `validation_failed` with a `captcha`
    /// field error both when the token is missing and when it did not verify, so the app shows the challenge and retries
    /// the same request once with the token. Twin of Flutter's `ApiFailure.captchaRequired` and Android's
    /// `AdminFailure.captchaRequired`.
    public var captchaRequired: Bool { code == "validation_failed" && fieldErrors["captcha"] != nil }
}

/// One key per intent: a retry after a dropped response replays instead of acting twice.
public func newIdempotencyKey() -> String { UUID().uuidString }
