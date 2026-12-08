import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - The shapes the store money screens draw

struct SellerFundsData: Sendable {
    let pendingPiastres: Int
    let availablePiastres: Int
    let heldPiastres: Int
    let reservedForPayoutPiastres: Int
    let bookedDebtPiastres: Int
    let unsecuredClaimsPiastres: Int
    let withdrawablePiastres: Int
    let openPayoutRequests: Int
    let blockReasonAr: String?
}

struct SellerPayoutRequestData: Identifiable, Sendable {
    let id: String
    let amountPiastres: Int
    let status: String
    let createdAt: Date
    let paidAt: Date?
    let reference: String?
    let reasonAr: String?
    let cancellable: Bool
}

struct SellerPayoutAccountData: Sendable {
    let type: String
    let label: String
}

struct SellerPayoutPreviewData: Sendable {
    let amountPiastres: Int
    let transferCostPiastres: Int
    let netPiastres: Int
    let warnings: [String]
    let violations: [String]
}

struct SellerStatementTotalsData: Sendable {
    let grossSalesPiastres: Int
    let edmnFeesPiastres: Int
    let refundsPiastres: Int
    let pendingPiastres: Int
    let ledgerAvailablePiastres: Int
    let reservedPiastres: Int
    let debtPiastres: Int
}

struct SellerStatementRowData: Identifiable, Sendable {
    let id: String
    let date: String
    let description: String
    let orderRef: String?
    let netEffectPiastres: Int
}

struct SellerStatementData: Sendable {
    let totals: SellerStatementTotalsData
    let rows: [SellerStatementRowData]
}

// MARK: - The calls

extension GeneratedGateway {
    /// Every bucket the server keeps, and the one figure that can actually be withdrawn. Nothing is added up here.
    func sellerFunds() async throws -> SellerFundsData {
        try await Problem.guarded {
            let response = try await client.getSellerFunds(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return SellerFundsData(
                    pendingPiastres: body.pendingPiastres,
                    availablePiastres: body.availablePiastres,
                    heldPiastres: body.heldPiastres,
                    reservedForPayoutPiastres: body.reservedForPayoutPiastres,
                    bookedDebtPiastres: body.bookedDebtPiastres,
                    unsecuredClaimsPiastres: body.unsecuredClaimsPiastres,
                    withdrawablePiastres: body.withdrawablePiastres,
                    openPayoutRequests: body.openPayoutRequests,
                    blockReasonAr: body.blockReasonAr
                )
            }
            throw Problem.failure(response)
        }
    }

    func sellerPayoutAccount() async throws -> SellerPayoutAccountData? {
        try await Problem.guarded {
            let response = try await client.getSellerPayoutAccount(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                guard let account = body.account else { return nil }
                return SellerPayoutAccountData(type: account._type, label: account.label)
            }
            throw Problem.failure(response)
        }
    }

    func sellerPayoutRequests() async throws -> [SellerPayoutRequestData] {
        try await Problem.guarded {
            let response = try await client.listSellerPayoutRequests(.init())
            if case .ok(let ok) = response {
                guard case .json(let payload) = ok.body else { throw Problem.failure(response) }
                return payload.items.map {
                    SellerPayoutRequestData(
                        id: $0.id,
                        amountPiastres: $0.amountPiastres,
                        status: $0.status,
                        createdAt: $0.createdAt,
                        paidAt: $0.paidAt,
                        reference: $0.reference,
                        reasonAr: $0.reasonAr,
                        cancellable: $0.cancellable
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// The server's own preview: what would arrive, and every reason it would not go through.
    func previewSellerPayout(amountPiastres: Int) async throws -> SellerPayoutPreviewData {
        try await Problem.guarded {
            let response = try await client.previewSellerPayoutRequest(.init(body: .json(.init(
                amountPiastres: amountPiastres
            ))))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return SellerPayoutPreviewData(
                    amountPiastres: body.amountPiastres,
                    transferCostPiastres: body.transferCostPiastres,
                    netPiastres: body.netPiastres,
                    warnings: body.warnings,
                    violations: body.violations
                )
            }
            throw Problem.failure(response)
        }
    }

    /// `created` is the server's answer to a repeated client key: the same key twice is the same request, not a second one.
    func createSellerPayoutRequest(amountPiastres: Int, clientKey: String) async throws -> Bool {
        try await Problem.guarded {
            // No Idempotency-Key header on this endpoint: the intent key is clientKey and nothing else.
            let response = try await client.createSellerPayoutRequest(.init(
                body: .json(.init(amountPiastres: amountPiastres, clientKey: clientKey))
            ))
            if case .created(let created) = response {
                return try created.body.json.created
            }
            throw Problem.failure(response)
        }
    }

    /// The key comes from the screen, so a retry after a lost response is the same cancellation and not a second one.
    func cancelSellerPayoutRequest(_ requestId: UUID, idempotencyKey: String) async throws -> [SellerPayoutRequestData] {
        try await Problem.guarded {
            let response = try await client.cancelSellerPayoutRequest(.init(
                path: .init(requestId: requestId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    SellerPayoutRequestData(
                        id: $0.id,
                        amountPiastres: $0.amountPiastres,
                        status: $0.status,
                        createdAt: $0.createdAt,
                        paidAt: $0.paidAt,
                        reference: $0.reference,
                        reasonAr: $0.reasonAr,
                        cancellable: $0.cancellable
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// The ledger, line by line, with the totals the server gives on top. The screen adds nothing up.
    func sellerStatement() async throws -> SellerStatementData {
        try await Problem.guarded {
            let response = try await client.getSellerStatement(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return SellerStatementData(
                    totals: SellerStatementTotalsData(
                        grossSalesPiastres: body.totals.grossSalesPiastres,
                        edmnFeesPiastres: body.totals.edmnFeesPiastres,
                        refundsPiastres: body.totals.refundsPiastres,
                        pendingPiastres: body.totals.pendingPiastres,
                        ledgerAvailablePiastres: body.totals.ledgerAvailablePiastres,
                        reservedPiastres: body.totals.reservedPiastres,
                        debtPiastres: body.totals.debtPiastres
                    ),
                    rows: body.rows.map {
                        SellerStatementRowData(
                            id: $0.id,
                            date: $0.date,
                            description: $0.description,
                            orderRef: $0.orderRef,
                            netEffectPiastres: $0.netEffectPiastres
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }
}
