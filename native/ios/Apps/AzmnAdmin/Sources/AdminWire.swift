import AzmnAdminKit
import Foundation

/**
 The JSON the admin API returns, as plain structs. This is the only place a server field name appears: the generated
 payloads are re-encoded into these (see AdminCalls.decode), so a generator rename cannot reach a view and the mapping from
 wire to screen stays readable in one file - the job AdminLiveGateway does on Android.
 */

struct KpisWire: Decodable {
    let gmv: Int?
    let revenue: Int?
    let ordersPaid: Int?
    let ordersTotal: Int?
    let deals: Int?
    let activeBuyers: Int?
    let activeSellers: Int?
    let returnRate: Double
    let disputeRate: Double
}

struct QueuesWire: Decodable {
    let pendingSellers: Int?
    let pendingProducts: Int?
    let pendingPayments: Int?
    let pendingWithdrawals: Int?
    let pendingWithdrawalsAmount: Int?
    let pendingRefunds: Int?
    let openDisputes: Int?
    let openTickets: Int?
    let unconfirmedDeliveries: Int?
}

struct RankWire: Decodable {
    let name: String
    let gmv: Int?
}

struct DashboardWire: Decodable {
    let range: String
    let realMoney: Bool
    let kpis: KpisWire
    let queues: QueuesWire
    let topCategories: [RankWire]
    let topSellers: [RankWire]
}

struct CouponWire: Decodable {
    let id: String
    let code: String?
    let type: String?
    /// The percentage behind a `PERCENT` coupon, so the row can print "25%" instead of the bare token.
    let percentBps: Int?
    let status: String
    let discountCost: Int?
    let createdAt: Date?
}

struct CouponPageWire: Decodable {
    let items: [CouponWire]
    let hasMore: Bool?
}

struct FlashWire: Decodable {
    let id: String
    let title: String
    let storeName: String?
    let status: String
    let dealPrice: Int?
    let startsAt: Date?
}

struct FlashPageWire: Decodable {
    let items: [FlashWire]
    let hasMore: Bool?
}

struct SellerWire: Decodable {
    let id: String
    let storeName: String?
    let applicant: String?
    let status: String
    let submittedAt: Date?
}

struct SellerPageWire: Decodable {
    let items: [SellerWire]
    let hasMore: Bool?
}

struct IdentityWire: Decodable {
    let id: String
    let name: String?
    let status: String
    let documentsComplete: Bool
    let submittedAt: Date?
}

struct IdentityPageWire: Decodable {
    let items: [IdentityWire]
}

struct OrderWire: Decodable {
    let id: String
    let orderId: String?
    let number: String
    let customer: String?
    let store: String?
    let status: String
    let total: Int?
    let at: Date?
}

struct OrderPageWire: Decodable {
    let items: [OrderWire]
    let hasMore: Bool?
}

struct DealWire: Decodable {
    let id: String
    let number: String
    let title: String
    let buyer: String?
    let seller: String?
    let status: String
    let buyerPays: Int?
    let sellerConfirmed: Bool
    let updatedAt: Date?
}

struct DealPageWire: Decodable {
    let items: [DealWire]
}

struct DisputeWire: Decodable {
    let id: String
    let number: String
    let kind: String?
    let claimant: String?
    let reasonCode: String?
    let status: String
    let claimedAmount: Int?
    let assignedToMe: Bool
    let createdAt: Date?
}

struct DisputePageWire: Decodable {
    let items: [DisputeWire]
}

struct ClosureWire: Decodable {
    let id: String
    let customer: String?
    let status: String
    let createdAt: Date?
}

struct ClosurePageWire: Decodable {
    let items: [ClosureWire]
}

struct AuditWire: Decodable {
    let id: String
    let action: String
    let actor: String?
    let actorType: String
    let entityType: String
    let channel: String?
    let at: Date?
}

struct AuditPageWire: Decodable {
    let items: [AuditWire]
    let nextBefore: Int?
}

struct ReturnWire: Decodable {
    let id: String
    let number: String
    let store: String?
    let customer: String?
    let reason: String?
    let status: String
    let refundAmount: Int?
    let createdAt: Date?
}

struct ReturnPageWire: Decodable {
    let items: [ReturnWire]
    let hasMore: Bool?
}

struct CodWire: Decodable {
    let id: String
    let orderNumber: String?
    let customer: String?
    let statementRef: String?
    let status: String
    let expectedAmount: Int?
    let shortfallAmount: Int?
    let at: Date?
}

struct CodPageWire: Decodable {
    let items: [CodWire]
    let hasMore: Bool?
}

struct CustomerWire: Decodable {
    let id: String
    let fullName: String?
    let email: String?
    let phone: String?
    let orderCount: Int?
    let status: String?
    let createdAt: Date?
}

struct CustomerPageWire: Decodable {
    let items: [CustomerWire]
    let hasMore: Bool?
}

struct SupportWire: Decodable {
    let id: String
    let number: String
    let subject: String
    let requester: String?
    let type: String?
    let priority: String?
    let status: String
    let updatedAt: Date?
}

struct SupportPageWire: Decodable {
    let items: [SupportWire]
    let hasMore: Bool?
}

struct AlertWire: Decodable {
    let id: String
    let title: String
    let ref: String?
    let severity: String?
    let stage: String
    let at: Date?
}

struct AlertPageWire: Decodable {
    let items: [AlertWire]
}

struct SafetyCountsWire: Decodable {
    let NEW: Int?
    let UNDER_REVIEW: Int?
    let REMOVED: Int?
    let REJECTED: Int?
}

struct SafetyWire: Decodable {
    let id: String
    let targetLabel: String
    let reason: String
    let status: String
    let note: String?
    let resolutionNote: String?
}

struct SafetyPageWire: Decodable {
    let items: [SafetyWire]
    let counts: SafetyCountsWire
}

struct SessionWire: Decodable {
    let id: String
    let scope: String
    let current: Bool
    let createdAt: Date?
    let lastSeenAt: Date?
    let expiresAt: Date?
    let device: String?
}

struct SessionPageWire: Decodable {
    let items: [SessionWire]
}

struct ClassifiedWire: Decodable {
    let id: String
    let section: String
    let categoryLabel: String
    let title: String
    let description: String
    let pricePiastres: Int
    let area: String
    let governorateName: String
    let advertiserName: String
    let status: String
    let rejectionReason: String?
    let createdAt: Date?
}

struct ClassifiedPageWire: Decodable {
    let items: [ClassifiedWire]
    let pending: Int?
}

struct AssigneeWire: Decodable {
    let id: String
    let name: String?
    let isMe: Bool
}

struct AssigneePageWire: Decodable {
    let items: [AssigneeWire]
}

struct RevokedWire: Decodable {
    let revoked: Int
}

// MARK: - Details

struct FieldWire: Decodable {
    let label: String?
    let text: String?
    let money: Int?
    let ltr: Bool?
}

struct NoteWire: Decodable {
    let id: String?
    let header: String?
    let body: String?
    let `internal`: Bool?
    let staff: Bool?
}

struct TimelineWire: Decodable {
    let status: String
    let at: Date?
    let detail: String?
}

struct SectionWire: Decodable {
    let title: String?
    let fields: [FieldWire]?
    let notes: [NoteWire]?
    let timeline: [TimelineWire]?
}

struct DetailWire: Decodable {
    let status: String
    let notice: String?
    let open: Bool?
    let actionId: String?
    let sections: [SectionWire]?

    /// The same shape the Android gateway assembles: a status, sections of fields, notes and a timeline, plus the two
    /// flags the dispute actions need.
    func toDetail() -> AdminDetail {
        AdminDetail(
            status: status,
            sections: (sections ?? []).map { section in
                DetailSection(
                    titleKey: nil,
                    title: section.title,
                    fields: (section.fields ?? []).map { field in
                        DetailField(labelKey: nil, label: field.label, text: field.text, valueKey: nil,
                                    money: field.money, ltr: field.ltr ?? false, ok: nil)
                    },
                    notes: (section.notes ?? []).map { note in
                        DetailNote(id: note.id ?? UUID().uuidString, header: note.header ?? "",
                                   body: note.body ?? "", internal: note.`internal` ?? false, staff: note.staff ?? false)
                    },
                    timeline: (section.timeline ?? []).map { entry in
                        TimelineEntry(status: entry.status, at: entry.at, detail: entry.detail)
                    }
                )
            },
            noticeKey: notice,
            open: open ?? false,
            actionId: actionId
        )
    }
}

// MARK: - SAFE-DEALS

struct DealQueuePageWire: Decodable {
    let kycThreshold: Int
    let items: [DealQueueItemWire]
}

struct DealQueueItemWire: Decodable {
    let dealId: String
    let number: Int
    let dealType: String
    let title: String
    let buyerPays: Int
    let feeAmount: Int
    let feeBps: Int
    let feePayer: String
    let buyerFeeAmount: Int
    let sellerFeeAmount: Int
    let payout: Int
    let receiptBasis: String?
    let entitledAt: Date?
    let payeeName: String?
    let payeeIdentity: String
    let releaseLocked: Bool
    let lockReason: String?
}

struct DealReportsPageWire: Decodable {
    let items: [DealReportWire]
}

struct DealReportWire: Decodable {
    let id: String
    let dealId: String
    let number: Int
    let dealType: String
    let reporterName: String?
    let reason: String
    let note: String?
    let status: String
    let createdAt: Date
}

struct SafeDealsSettingsPageWire: Decodable {
    let items: [SafeDealsSettingWire]
}

struct SafeDealsSettingWire: Decodable {
    let key: String
    let kind: String
    let intValue: Int?
    let enumValue: String?
    let min: Int?
    let max: Int?
    let options: [String]
}
