import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

// MARK: - The shapes the store screens draw

/// The membership is the only honest answer to "does this account have a store": a null membership means none, and
/// `canOperate` is the server's word on whether the store may take orders yet. Nothing here reads a role from the
/// profile, because a role is not a store.
struct SellerMembershipData: Sendable {
    let status: String
    let type: String
    let role: String
    let permissions: [String]
    let storeName: String?
    let storeSlug: String?
    let canOperate: Bool
}

struct SellerSalesData: Sendable {
    let todayPiastres: Int
    let last30DaysGrossPiastres: Int
    let last30DaysNetPiastres: Int
}

struct SellerHomeData: Sendable {
    let pendingConfirmation: Int
    let processing: Int
    let readyToShip: Int
    let shipped: Int
    let openReturns: Int
    let last30Days: Int
    let liveProducts: Int
    let outOfStockProducts: Int
    let lowStockProducts: Int
    let ratingAverage: Double
    let ratingCount: Int
    let sales: SellerSalesData?
    let onTimeRate: Double?
}

struct SellerOrderRowData: Identifiable, Sendable {
    let id: String
    let number: String
    let status: String
    let paidAt: Date
    let itemCount: Int
    let merchandiseSubtotalPiastres: Int
}

struct SellerOrderPageData: Sendable {
    let page: Int
    let pageSize: Int
    let items: [SellerOrderRowData]
}

struct SellerShipmentData: Sendable {
    let status: String
    let carrierName: String
    let trackingNumber: String?
    let shippedAt: Date?
    let expectedDeliveryAt: Date?
    let hasWaybill: Bool
}

struct SellerOrderLineData: Identifiable, Sendable {
    let id: String
    let title: String
    let variantLabel: String
    let condition: String
    let quantity: Int
    let unitPricePiastres: Int
    let lineTotalPiastres: Int
}

/// One order as the store sees it. The money is the server's: the commission and the net are read, never worked out
/// here, and the steps are only the ones the server put in `allowedActions`.
struct SellerOrderData: Sendable {
    let id: String
    let number: String
    let status: String
    let paidAt: Date?
    let processingDays: Int?
    let recipientName: String?
    let phone: String?
    let place: String
    let items: [SellerOrderLineData]
    let merchandiseSubtotalPiastres: Int
    let shippingFeePiastres: Int
    let commissionPiastres: Int?
    let sellerNetPiastres: Int?
    let shipment: SellerShipmentData?
    let cancellationNote: String?
    let openDispute: Bool
    let allowedActions: [String]
}

// MARK: - The calls

extension GeneratedGateway {
    /// The store this account belongs to, or nil when it belongs to none.
    func sellerMembership() async throws -> SellerMembershipData? {
        try await Problem.guarded {
            let response = try await client.getMySellerMembership(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                guard let membership = body.membership else { return nil }
                return SellerMembershipData(
                    status: membership.status,
                    type: membership._type,
                    role: membership.role,
                    permissions: membership.permissions,
                    storeName: membership.store?.name,
                    storeSlug: membership.store?.slug,
                    canOperate: membership.canOperate
                )
            }
            throw Problem.failure(response)
        }
    }

    /// The counters the centre draws. They are the server's counts, not a sum of the pages this build happened to load.
    func sellerHome() async throws -> SellerHomeData {
        try await Problem.guarded {
            let response = try await client.getSellerHome(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return SellerHomeData(
                    pendingConfirmation: body.orders.pendingConfirmation,
                    processing: body.orders.processing,
                    readyToShip: body.orders.readyToShip,
                    shipped: body.orders.shipped,
                    openReturns: body.orders.openReturns,
                    last30Days: body.orders.last30Days,
                    liveProducts: body.products.live,
                    outOfStockProducts: body.products.outOfStock,
                    lowStockProducts: body.products.lowStock,
                    ratingAverage: body.rating.average,
                    ratingCount: body.rating.count,
                    sales: body.sales.map {
                        SellerSalesData(
                            todayPiastres: $0.todayPiastres,
                            last30DaysGrossPiastres: $0.last30DaysGrossPiastres,
                            last30DaysNetPiastres: $0.last30DaysNetPiastres
                        )
                    },
                    onTimeRate: body.onTimeRate
                )
            }
            throw Problem.failure(response)
        }
    }

    /// One page of the store's orders, newest first. The caller pages until a short page comes back.
    func sellerOrders(page: Int) async throws -> SellerOrderPageData {
        try await Problem.guarded {
            let response = try await client.listSellerOrders(.init(query: .init(status: nil, page: page)))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return SellerOrderPageData(
                    page: body.page,
                    pageSize: body.pageSize,
                    items: body.items.map {
                        SellerOrderRowData(
                            id: $0.id,
                            number: $0.number,
                            status: $0.status,
                            paidAt: $0.paidAt,
                            itemCount: $0.itemCount,
                            merchandiseSubtotalPiastres: $0.merchandiseSubtotalPiastres
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    func sellerOrder(_ sellerOrderId: UUID) async throws -> SellerOrderData {
        try await Problem.guarded {
            let response = try await client.getSellerOrder(.init(path: .init(sellerOrderId: sellerOrderId.uuidString)))
            if case .ok(let ok) = response {
                return Self.sellerOrderData(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// The step the seller runs next. The server refuses one it did not offer, so the screen only sends the ones it
    /// read from `allowedActions`.
    func runSellerOrderStep(_ sellerOrderId: UUID, step: String, idempotencyKey: String) async throws -> SellerOrderData {
        guard SellerSteps.order.contains(step) else { throw AuthFailure.refused(code: "validation") }
        return try await Problem.guarded {
            let response = try await client.runSellerOrderStep(.init(
                path: .init(sellerOrderId: sellerOrderId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    step: .init(rawValue: step) ?? .init(rawValue: "CONFIRM_ORDER")!,
                    note: nil
                ))
            ))
            if case .ok(let ok) = response {
                return Self.sellerOrderData(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// The shipment: who carried it and the number the carrier gave. The waybill file stays nil - the picker is not in
    /// this package, and a shipment without a waybill is a complete shipment.
    func saveSellerShipment(_ sellerOrderId: UUID, carrier: String, tracking: String?, idempotencyKey: String) async throws -> SellerOrderData {
        let now = ISO8601DateFormatter().string(from: Date())
        return try await Problem.guarded {
            var parts: [Operations.saveSellerShipment.Input.Body.multipartFormPayload] = [
                .carrierName(.init(payload: .init(body: HTTPBody(carrier)))),
                .shippedAt(.init(payload: .init(body: HTTPBody(now)))),
            ]
            if let tracking, !tracking.isEmpty {
                parts.append(.trackingNumber(.init(payload: .init(body: HTTPBody(tracking)))))
            }
            let response = try await client.saveSellerShipment(.init(
                path: .init(sellerOrderId: sellerOrderId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok(let ok) = response {
                return Self.sellerOrderData(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// The address the order goes to, in the order the buyer typed it. A missing part is skipped, not printed as a gap.
    private static func sellerOrderData(_ body: Components.Schemas.SellerOrder) -> SellerOrderData {
        let place = [
            body.shipTo.governorate,
            body.shipTo.city,
            body.shipTo.district,
            body.shipTo.street,
            body.shipTo.building,
        ]
        .compactMap { $0 }
        .joined(separator: ", ")
        return SellerOrderData(
            id: body.id,
            number: body.number,
            status: body.status,
            paidAt: body.paidAt,
            processingDays: body.processingDays,
            recipientName: body.shipTo.recipientName,
            phone: body.shipTo.phone,
            place: place,
            items: body.items.map {
                SellerOrderLineData(
                    id: $0.id,
                    title: $0.title,
                    variantLabel: $0.variantLabel,
                    condition: $0.condition,
                    quantity: $0.quantity,
                    unitPricePiastres: $0.unitPricePiastres,
                    lineTotalPiastres: $0.lineTotalPiastres
                )
            },
            merchandiseSubtotalPiastres: body.merchandiseSubtotalPiastres,
            shippingFeePiastres: body.shippingFeePiastres,
            commissionPiastres: body.economics?.commissionPiastres,
            sellerNetPiastres: body.economics?.sellerNetPiastres,
            shipment: body.shipment.map {
                SellerShipmentData(
                    status: $0.status,
                    carrierName: $0.carrierName,
                    trackingNumber: $0.trackingNumber,
                    shippedAt: $0.shippedAt,
                    expectedDeliveryAt: $0.expectedDeliveryAt,
                    hasWaybill: $0.hasWaybill
                )
            },
            cancellationNote: body.cancellationRequest?.note,
            openDispute: body.openDispute,
            allowedActions: body.allowedActions
        )
    }
}
