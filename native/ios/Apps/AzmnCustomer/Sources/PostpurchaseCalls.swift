import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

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

/// The generated client keeps `format: uuid` as `String`: the generator's own feature list says only `date-time`,
/// `int32`, `int64`, `float` and `double` change the Swift type, and "other format values don't change the generated
/// Swift type". The app's own structs carry ids as `UUID`, so each id is parsed once where it crosses the wire, and
/// printed back on the way out. A body whose id is not a uuid is a server bug, not a screen state.
func parsedId(_ value: String) throws -> UUID {
    guard let id = UUID(uuidString: value) else { throw AuthFailure.transient(reason: "invalid_response") }
    return id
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
                        id: try parsedId($0.id),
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
            let response = try await client.getMyReturn(path: .init(returnId: id.uuidString))
            if case .ok(let ok) = response { return try Self.returnCase(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func returnOptions(sellerOrderId: UUID) async throws -> ReturnOptionsData {
        try await Problem.guarded {
            let response = try await client.getReturnOptions(path: .init(sellerOrderId: sellerOrderId.uuidString))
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
                    items: try body.items.map {
                        ReturnItemData(
                            orderItemId: try parsedId($0.orderItemId),
                            title: $0.title,
                            quantity: $0.quantity,
                            unitPricePiastres: $0.unitPricePiastres
                        )
                    },
                    returnableQuantity: Dictionary(
                        uniqueKeysWithValues: try body.items.map { (try parsedId($0.orderItemId), $0.returnableQuantity) }
                    ),
                    returnShippingPayer: body.returnShippingPayer
                )
            }
            throw Problem.failure(response)
        }
    }

    func shipBackReturn(returnId: UUID, carrier: String, tracking: String, key: String) async throws -> ReturnData {
        try await Problem.guarded {
            let response = try await client.shipBackReturn(.init(
                path: .init(returnId: returnId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key),
                body: .json(.init(carrier: carrier, tracking: tracking))
            ))
            if case .ok(let ok) = response { return try Self.returnCase(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// Escalating turns the return into a dispute, so the answer is that dispute's id.
    func escalateReturn(returnId: UUID, description: String, key: String) async throws -> UUID {
        try await Problem.guarded {
            let response = try await client.escalateMyReturn(.init(
                path: .init(returnId: returnId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key),
                body: .json(.init(description: description))
            ))
            if case .ok(let ok) = response { return try parsedId(try ok.body.json.disputeId) }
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
                        id: try parsedId($0.id),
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
            let response = try await client.getMyDispute(path: .init(disputeId: id.uuidString))
            if case .ok(let ok) = response {
                return try Self.disputeCase(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    // MARK: the order itself

    func orderReceiptFileId(orderId: UUID) async throws -> UUID {
        try await Problem.guarded {
            let response = try await client.getOrderReceipt(path: .init(orderId: orderId.uuidString))
            if case .ok(let ok) = response { return try parsedId(try ok.body.json.fileId) }
            throw Problem.failure(response)
        }
    }

    func reportOrderProblem(sellerOrderId: UUID, kind: String, description: String, key: String) async throws {
        try await Problem.guarded {
            let response = try await client.reportOrderProblem(.init(
                path: .init(sellerOrderId: sellerOrderId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key),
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
    func requestCancellation(sellerOrderId: UUID, note: String, key: String) async throws -> String {
        try await Problem.guarded {
            let response = try await client.requestCancellation(.init(
                path: .init(sellerOrderId: sellerOrderId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key),
                body: .json(.init(note: note))
            ))
            if case .ok(let ok) = response { return postWord(try ok.body.json.status) }
            throw Problem.failure(response)
        }
    }

    func confirmSellerOrderReceipt(sellerOrderId: UUID, key: String) async throws {
        try await Problem.guarded {
            let response = try await client.confirmReceipt(.init(
                path: .init(sellerOrderId: sellerOrderId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    // MARK: reviews

    func reviewOptions(sellerOrderId: UUID) async throws -> ReviewOptionsData {
        try await Problem.guarded {
            let response = try await client.getReviewOptions(path: .init(sellerOrderId: sellerOrderId.uuidString))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return ReviewOptionsData(
                    eligible: body.eligible,
                    storeName: body.storeName,
                    sellerReviewed: body.sellerReviewed,
                    items: try body.items.map {
                        ReviewItemData(orderItemId: try parsedId($0.orderItemId), title: $0.title, reviewed: $0.reviewed)
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    /// One item's review. The body is multipart on the server; the photos are an optional part and the picker is not in
    /// this package, so the parts are the item, the rating and the two texts. The answer is the order's review options
    /// as they stand after the write, which is what the screen redraws from.
    func reviewProduct(
        orderItemId: UUID,
        rating: Int,
        title: String?,
        body: String?,
        idempotencyKey: String
    ) async throws -> ReviewOptionsData {
        try await Problem.guarded {
            var parts: [Operations.reviewProduct.Input.Body.multipartFormPayload] = [
                .orderItemId(.init(payload: .init(body: HTTPBody(orderItemId.uuidString)))),
                .rating(.init(payload: .init(body: HTTPBody(String(rating))))),
            ]
            if let title, !title.isEmpty {
                parts.append(.title(.init(payload: .init(body: HTTPBody(title)))))
            }
            if let body, !body.isEmpty {
                parts.append(.body(.init(payload: .init(body: HTTPBody(body)))))
            }
            let response = try await client.reviewProduct(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok(let ok) = response { return try Self.reviewOptionsData(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// The one mapping of the review options, for the writes that answer with them.
    static func reviewOptionsData(_ body: Components.Schemas.ReviewOptions) throws -> ReviewOptionsData {
        ReviewOptionsData(
            eligible: body.eligible,
            storeName: body.storeName,
            sellerReviewed: body.sellerReviewed,
            items: try body.items.map {
                ReviewItemData(orderItemId: try parsedId($0.orderItemId), title: $0.title, reviewed: $0.reviewed)
            }
        )
    }

    func reviewSeller(sellerOrderId: UUID, rating: Int, body: String?, idempotencyKey: String) async throws -> ReviewOptionsData {
        try await Problem.guarded {
            let response = try await client.reviewSeller(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(sellerOrderId: sellerOrderId.uuidString, rating: rating, body: body))
            ))
            if case .ok(let ok) = response {
                let payload = try ok.body.json
                return ReviewOptionsData(
                    eligible: payload.eligible,
                    storeName: payload.storeName,
                    sellerReviewed: payload.sellerReviewed,
                    items: try payload.items.map {
                        ReviewItemData(orderItemId: try parsedId($0.orderItemId), title: $0.title, reviewed: $0.reviewed)
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    // MARK: mapping

    /// The same case is drawn by the buyer's screens and by the store's, so the mapping lives in one place.
    static func returnCase(_ body: Components.Schemas.ReturnCase) throws -> ReturnData {
        ReturnData(
            id: try parsedId(body.id),
            number: body.number,
            status: body.status,
            side: postWord(body.side),
            reason: body.reason,
            description: body.description,
            orderLabel: body.orderLabel,
            sellerOrderId: try parsedId(body.sellerOrderId),
            storeName: body.storeName,
            createdAt: body.createdAt,
            items: try body.items.map {
                ReturnItemData(
                    orderItemId: try parsedId($0.orderItemId),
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
            disputeId: try body.disputeId.map(parsedId),
            allowedActions: body.allowedActions
        )
    }

    static func disputeCase(_ body: Components.Schemas.DisputeCase) throws -> DisputeData {
        DisputeData(
            id: try parsedId(body.id),
            number: body.number,
            status: body.status,
            role: postWord(body.role),
            kind: postWord(body.context.kind),
            ref: body.context.ref,
            reasonCode: body.reasonCode,
            description: body.description,
            claimedAmountPiastres: body.claimedAmountPiastres,
            createdAt: body.createdAt,
            messages: try body.messages.map {
                DisputeMessageData(id: try parsedId($0.id), mine: $0.mine, body: $0.body, createdAt: $0.createdAt)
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
