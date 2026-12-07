import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - The shapes the promotions screen draws

struct SellerCouponData: Identifiable, Sendable {
    let id: String
    let code: String
    let type: String
    let percentBps: Int?
    let fixedPiastres: Int?
    let minOrderPiastres: Int
    let startsAt: Date
    let endsAt: Date
    let status: String
}

struct SellerFlashDealData: Identifiable, Sendable {
    let id: String
    let status: String
    let dealPricePiastres: Int
    let quantityTotal: Int
    let quantitySold: Int
    let decisionNote: String?
    let productTitleAr: String
}

// MARK: - The calls

extension GeneratedGateway {
    func sellerCoupons() async throws -> [SellerCouponData] {
        try await Problem.guarded {
            let response = try await client.listSellerCoupons(.init())
            if case .ok(let ok) = response {
                guard case .json(let payload) = ok.body else { throw Problem.failure(response) }
                return payload.items.map {
                    SellerCouponData(
                        id: $0.id,
                        code: $0.code,
                        type: String(describing: $0._type).uppercased(),
                        percentBps: $0.percentBps,
                        fixedPiastres: $0.fixedPiastres,
                        minOrderPiastres: $0.minOrderPiastres,
                        startsAt: $0.startsAt,
                        endsAt: $0.endsAt,
                        status: $0.status
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// Pausing and resuming is the server's own switch; the answer is the coupon, and the list is read again so the row
    /// shows the state the server settled on.
    func setSellerCouponPaused(_ couponId: UUID, paused: Bool) async throws {
        try await Problem.guarded {
            let response = try await client.setSellerCouponPaused(.init(
                path: .init(couponId: couponId.uuidString),
                body: .json(.init(paused: paused))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func sellerFlashDeals() async throws -> [SellerFlashDealData] {
        try await Problem.guarded {
            let response = try await client.listSellerFlashDeals(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    SellerFlashDealData(
                        id: $0.id,
                        status: $0.status,
                        dealPricePiastres: $0.dealPricePiastres,
                        quantityTotal: $0.quantityTotal,
                        quantitySold: $0.quantitySold,
                        decisionNote: $0.decisionNote,
                        productTitleAr: $0.productTitleAr
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// The endpoint answers with the document's text. Writing a file is the document layer's job, which this package does
    /// not have, so the text is what comes back.
    func exportSellerOrdersCsv() async throws -> String {
        try await Problem.guarded {
            let response = try await client.exportSellerOrdersCsv(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.csv
            }
            throw Problem.failure(response)
        }
    }
}
