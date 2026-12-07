import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - The shapes the post-purchase screens draw

struct ReturnSummaryData: Identifiable, Sendable {
    let id: UUID
    let number: String
    let status: String
    let reason: String
    let refundAmountPiastres: Int?
    let createdAt: Date?
}

struct ReturnItemData: Identifiable, Sendable {
    let orderItemId: UUID
    let title: String
    let quantity: Int
    let unitPricePiastres: Int
    var id: UUID { orderItemId }
}

struct ReturnData: Identifiable, Sendable {
    let id: UUID
    let number: String
    let status: String
    let side: String
    let reason: String
    let description: String
    let orderLabel: String
    let sellerOrderId: UUID
    let storeName: String?
    let createdAt: Date?
    let items: [ReturnItemData]
    let evidenceCount: Int
    let decisionReason: String?
    let returnCarrier: String?
    let returnTracking: String?
    let shipBackAddress: String?
    let shippingPayer: String?
    let refundAmountPiastres: Int?
    let disputeId: UUID?
    let allowedActions: [String]
}

struct ReturnReasonOptionData: Identifiable, Sendable {
    let code: String
    let available: Bool
    let requiresEvidence: Bool
    let protected: Bool
    var id: String { code }
}

struct ReturnOptionsData: Sendable {
    let eligible: Bool
    let blockReason: String?
    let reasons: [ReturnReasonOptionData]
    let items: [ReturnItemData]
    let returnableQuantity: [UUID: Int]
    let returnShippingPayer: String
}

struct DisputeSummaryData: Identifiable, Sendable {
    let id: UUID
    let number: String
    let status: String
    let role: String
    let kind: String
    let reasonCode: String
    let decision: String?
    let createdAt: Date?
}

struct DisputeMessageData: Identifiable, Sendable {
    let id: UUID
    let mine: Bool
    let body: String
    let createdAt: Date?
}

struct DisputeData: Identifiable, Sendable {
    let id: UUID
    let number: String
    let status: String
    let role: String
    let kind: String
    let ref: String
    let reasonCode: String
    let description: String
    let claimedAmountPiastres: Int?
    let createdAt: Date?
    let messages: [DisputeMessageData]
    let evidenceCount: Int
    let decisionCode: String?
    let decisionAmountPiastres: Int?
    let decisionNote: String?
    let fundsFrozen: Bool
    let allowedActions: [String]
}

struct ReviewItemData: Identifiable, Sendable {
    let orderItemId: UUID
    let title: String
    let reviewed: Bool
    var id: UUID { orderItemId }
}

struct ReviewOptionsData: Sendable {
    let eligible: Bool
    let storeName: String?
    let sellerReviewed: Bool
    let items: [ReviewItemData]
}

private func postWord(_ value: Any) -> String {
    String(describing: value).uppercased()
}

// MARK: - The calls

extension GeneratedGateway {
    // MARK: returns

    func returns() async throws -> [ReturnSummaryData] {
        try await Problem.guarded {
            let response = try await client.listMyReturns(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    ReturnSummaryData(
                        id: $0.id,
                        number: $0.number,
                        status: $0.status,
                        reason: $0.reason,
                        refundAmountPiastres: $0.refundAmountPiastres,
                        createdAt: $0.createdAt
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func returnCase(id: UUID) async throws -> ReturnData {
        try await Problem.guarded {
            let response = try await client.getMyReturn(path: .init(returnId: id))
            if case .ok(let ok) = response { return Self.returnCase(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func returnOptions(sellerOrderId: UUID) async throws -> ReturnOptionsData {
        try await Problem.guarded {
            let response = try await client.getReturnOptions(path: .init(sellerOrderId: sellerOrderId))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return ReturnOptionsData(
                    eligible: body.eligible,
                    blockReason: body.blockReason.map { postWord($0) },
                    reasons: body.reasons.map {
                        ReturnReasonOptionData(
                            code: postWord($0.code),
                            available: $0.available,
                            requiresEvidence: $0.requiresEvidence,
                            protected: $0.protected
                        )
                    },
                    items: body.items.map {
                        ReturnItemData(
                            orderItemId: $0.orderItemId,
                            title: $0.title,
                            quantity: $0.quantity,
                            unitPricePiastres: $0.unitPricePiastres
                        )
                    },
                    returnableQuantity: Dictionary(
                        uniqueKeysWithValues: body.items.map { ($0.orderItemId, $0.returnableQuantity) }
                    ),
                    returnShippingPayer: body.returnShippingPayer
                )
            }
            throw Problem.failure(response)
        }
    }

    func shipBackReturn(returnId: UUID, carrier: String, tracking: String) async throws -> ReturnData {
        try await Problem.guarded {
            let response = try await client.shipBackReturn(.init(
                path: .init(returnId: returnId),
                headers: .init(Idempotency_hyphen_Key: UUID().uuidString),
                body: .json(.init(carrier: carrier, tracking: tracking))
            ))
            if case .ok(let ok) = response { return Self.returnCase(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// Escalating turns the return into a dispute, so the answer is that dispute's id.
    func escalateReturn(returnId: UUID, description: String) async throws -> UUID {
        try await Problem.guarded {
            let response = try await client.escalateMyReturn(.init(
                path: .init(returnId: returnId),
                headers: .init(Idempotency_hyphen_Key: UUID().uuidString),
                body: .json(.init(description: description))
            ))
            if case .ok(let ok) = response { return try ok.body.json.disputeId }
            throw Problem.failure(response)
        }
    }

    // MARK: disputes

    func disputes() async throws -> [DisputeSummaryData] {
        try await Problem.guarded {
            let response = try await client.listMyDisputes(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    DisputeSummaryData(
                        id: $0.id,
                        number: $0.number,
                        status: $0.status,
                        role: postWord($0.role),
                        kind: postWord($0.kind),
                        reasonCode: $0.reasonCode,
                        decision: $0.decision,
                        createdAt: $0.createdAt
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func dispute(id: UUID) async throws -> DisputeData {
        try await Problem.guarded {
            let response = try await client.getMyDispute(path: .init(disputeId: id))
            if case .ok(let ok) = response {
                return Self.disputeCase(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    // MARK: the order itself

    func orderReceiptFileId(orderId: UUID) async throws -> UUID {
        try await Problem.guarded {
            let response = try await client.getOrderReceipt(path: .init(orderId: orderId))
            if case .ok(let ok) = response { return try ok.body.json.fileId }
            throw Problem.failure(response)
        }
    }

    func reportOrderProblem(sellerOrderId: UUID, kind: String, description: String) async throws {
        try await Problem.guarded {
            let response = try await client.reportOrderProblem(.init(
                path: .init(sellerOrderId: sellerOrderId),
                headers: .init(Idempotency_hyphen_Key: UUID().uuidString),
                body: .json(.init(
                    kind: .init(rawValue: kind) ?? .init(rawValue: "PRODUCT_PROBLEM")!,
                    description: description
                ))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    /// A cancellation the store has to accept, so the answer is the status it landed in.
    func requestCancellation(sellerOrderId: UUID, note: String) async throws -> String {
        try await Problem.guarded {
            let response = try await client.requestCancellation(.init(
                path: .init(sellerOrderId: sellerOrderId),
                headers: .init(Idempotency_hyphen_Key: UUID().uuidString),
                body: .json(.init(note: note))
            ))
            if case .ok(let ok) = response { return postWord(try ok.body.json.status) }
            throw Problem.failure(response)
        }
    }

    func confirmSellerOrderReceipt(sellerOrderId: UUID) async throws {
        try await Problem.guarded {
            let response = try await client.confirmReceipt(.init(
                path: .init(sellerOrderId: sellerOrderId),
                headers: .init(Idempotency_hyphen_Key: UUID().uuidString)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    // MARK: reviews

    func reviewOptions(sellerOrderId: UUID) async throws -> ReviewOptionsData {
        try await Problem.guarded {
            let response = try await client.getReviewOptions(path: .init(sellerOrderId: sellerOrderId))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return ReviewOptionsData(
                    eligible: body.eligible,
                    storeName: body.storeName,
                    sellerReviewed: body.sellerReviewed,
                    items: body.items.map {
                        ReviewItemData(orderItemId: $0.orderItemId, title: $0.title, reviewed: $0.reviewed)
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    func reviewSeller(sellerOrderId: UUID, rating: Int, body: String?) async throws -> ReviewOptionsData {
        try await Problem.guarded {
            let response = try await client.reviewSeller(.init(
                headers: .init(Idempotency_hyphen_Key: UUID().uuidString),
                body: .json(.init(sellerOrderId: sellerOrderId, rating: rating, body: body))
            ))
            if case .ok(let ok) = response {
                let payload = try ok.body.json
                return ReviewOptionsData(
                    eligible: payload.eligible,
                    storeName: payload.storeName,
                    sellerReviewed: payload.sellerReviewed,
                    items: payload.items.map {
                        ReviewItemData(orderItemId: $0.orderItemId, title: $0.title, reviewed: $0.reviewed)
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    // MARK: mapping

    /// The same case is drawn by the buyer's screens and by the store's, so the mapping lives in one place.
    static func returnCase(_ body: Components.Schemas.ReturnCase) -> ReturnData {
        ReturnData(
            id: body.id,
            number: body.number,
            status: body.status,
            side: postWord(body.side),
            reason: body.reason,
            description: body.description,
            orderLabel: body.orderLabel,
            sellerOrderId: body.sellerOrderId,
            storeName: body.storeName,
            createdAt: body.createdAt,
            items: body.items.map {
                ReturnItemData(
                    orderItemId: $0.orderItemId,
                    title: $0.title,
                    quantity: $0.quantity,
                    unitPricePiastres: $0.unitPricePiastres
                )
            },
            evidenceCount: body.evidence.count,
            decisionReason: body.decisionReason,
            returnCarrier: body.returnCarrier,
            returnTracking: body.returnTracking,
            shipBackAddress: body.shipBackTo?.address,
            shippingPayer: body.shipBackTo?.shippingPayer,
            refundAmountPiastres: body.refundAmountPiastres,
            disputeId: body.disputeId,
            allowedActions: body.allowedActions
        )
    }

    static func disputeCase(_ body: Components.Schemas.DisputeCase) -> DisputeData {
        DisputeData(
            id: body.id,
            number: body.number,
            status: body.status,
            role: postWord(body.role),
            kind: postWord(body.context.kind),
            ref: body.context.ref,
            reasonCode: body.reasonCode,
            description: body.description,
            claimedAmountPiastres: body.claimedAmountPiastres,
            createdAt: body.createdAt,
            messages: body.messages.map {
                DisputeMessageData(id: $0.id, mine: $0.mine, body: $0.body, createdAt: $0.createdAt)
            },
            evidenceCount: body.evidence.count,
            decisionCode: body.decision?.code,
            decisionAmountPiastres: body.decision?.amountPiastres,
            decisionNote: body.decision?.note,
            fundsFrozen: body.fundsFrozen,
            allowedActions: body.allowedActions.map { postWord($0) }
        )
    }
}
