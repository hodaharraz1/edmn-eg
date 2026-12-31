import Foundation

/// SAFE-DEALS in the admin app: the release queue and the deal reports.
///
/// The queue row carries the commission exactly as it was frozen on the deal (`feeBps`, `feePayer`,
/// `buyerFeeAmount`, `sellerFeeAmount`) and never a pricing snapshot: the snapshot is the terms the buyer agreed to, while
/// these four columns are what the payout was actually computed from. The app shows them as the server sends them and
/// computes nothing.
public struct DealReleaseItem: Identifiable, Equatable, Sendable {
    public let dealId: String
    public let number: Int
    public let dealType: String
    public let title: String
    public let buyerPays: Int
    public let feeAmount: Int
    public let feeBps: Int
    public let feePayer: String
    public let buyerFeeAmount: Int
    public let sellerFeeAmount: Int
    public let payout: Int
    /// How the receipt was established (the declaration for SERVICE/ADVANCE, the verified code for PRODUCT).
    public let receiptBasis: String?
    public let entitledAt: Date?
    public let payeeName: String?
    /// The payee's identity state: VERIFIED, PENDING, MISSING…, as the server words it.
    public let payeeIdentity: String
    public let releaseLocked: Bool
    public let lockReason: String?

    public var id: String { dealId }

    public init(
        dealId: String, number: Int, dealType: String, title: String, buyerPays: Int, feeAmount: Int, feeBps: Int,
        feePayer: String, buyerFeeAmount: Int, sellerFeeAmount: Int, payout: Int, receiptBasis: String?,
        entitledAt: Date?, payeeName: String?, payeeIdentity: String, releaseLocked: Bool, lockReason: String?
    ) {
        self.dealId = dealId
        self.number = number
        self.dealType = dealType
        self.title = title
        self.buyerPays = buyerPays
        self.feeAmount = feeAmount
        self.feeBps = feeBps
        self.feePayer = feePayer
        self.buyerFeeAmount = buyerFeeAmount
        self.sellerFeeAmount = sellerFeeAmount
        self.payout = payout
        self.receiptBasis = receiptBasis
        self.entitledAt = entitledAt
        self.payeeName = payeeName
        self.payeeIdentity = payeeIdentity
        self.releaseLocked = releaseLocked
        self.lockReason = lockReason
    }
}

public struct DealReleaseQueue: Equatable, Sendable {
    /// The amount above which a release needs a verified payee.
    public let kycThreshold: Int
    public let items: [DealReleaseItem]

    public init(kycThreshold: Int, items: [DealReleaseItem]) {
        self.kycThreshold = kycThreshold
        self.items = items
    }
}

public struct DealReportRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let dealId: String
    public let number: Int
    public let dealType: String
    public let reporterName: String?
    /// One of the five the server accepts: NOT_AS_DESCRIBED, NO_DELIVERY, ABUSE, FRAUD, OTHER.
    public let reason: String
    public let note: String?
    public let status: String
    public let createdAt: Date

    public init(
        id: String, dealId: String, number: Int, dealType: String, reporterName: String?, reason: String, note: String?,
        status: String, createdAt: Date
    ) {
        self.id = id
        self.dealId = dealId
        self.number = number
        self.dealType = dealType
        self.reporterName = reporterName
        self.reason = reason
        self.note = note
        self.status = status
        self.createdAt = createdAt
    }
}

/// The two moves a report has, and the tabs the queue filters on. Values, not sentences: the screens word them.
public enum DealReportAction {
    public static let reviewed = "REVIEWED"
    public static let closed = "CLOSED"
}

public enum DealReportStatus {
    public static let open = "OPEN"
    public static let reviewed = "REVIEWED"
    public static let closed = "CLOSED"
    public static let tabs = [open, reviewed, closed]
}

/// One SAFE-DEALS setting as the server publishes it: the value, the kind, and the bounds it enforces. The screen shows
/// the bounds and refuses nothing on its own — the server's schema is the only judge.
public struct SafeDealsSetting: Identifiable, Equatable, Sendable {
    public let key: String
    /// "int" or "enum".
    public let kind: String
    public let intValue: Int?
    public let enumValue: String?
    public let min: Int?
    public let max: Int?
    public let options: [String]

    public var id: String { key }
    /// What the row shows: the number, or the chosen word of the enum.
    public var displayValue: String {
        if let intValue { return String(intValue) }
        return enumValue ?? "—"
    }

    public init(key: String, kind: String, intValue: Int?, enumValue: String?, min: Int?, max: Int?, options: [String]) {
        self.key = key
        self.kind = kind
        self.intValue = intValue
        self.enumValue = enumValue
        self.min = min
        self.max = max
        self.options = options
    }
}
