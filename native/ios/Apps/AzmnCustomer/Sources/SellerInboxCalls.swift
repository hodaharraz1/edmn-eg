import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

// MARK: - The shapes the store's inbox screens draw

struct SellerQuestionAnswerData: Identifiable, Sendable {
    let id: String
    let answerText: String
}

struct SellerQuestionData: Identifiable, Sendable {
    let id: String
    let questionText: String
    let askerFirstName: String
    let createdAt: Date
    let productTitle: String
    let answers: [SellerQuestionAnswerData]
    let answered: Bool
}

/// The customers' questions with the server's own count of the ones still waiting.
struct SellerQaInboxData: Sendable {
    let page: Int
    let total: Int
    let pendingCount: Int
    let avgFirstResponseMinutes: Double?
    let questions: [SellerQuestionData]
}

struct StoreReturnRowData: Identifiable, Sendable {
    let id: String
    let number: String
    let status: String
    let reason: String
    let refundAmountPiastres: Int?
    let createdAt: Date
}

struct StoreDisputeRowData: Identifiable, Sendable {
    let id: String
    let number: String
    let status: String
    let reasonCode: String
    let createdAt: Date
}

// MARK: - The calls

extension GeneratedGateway {
    /// The questions the store's products got, newest first, with the ones still waiting marked by the server.
    func sellerQaInbox(page: Int) async throws -> SellerQaInboxData {
        try await Problem.guarded {
            let response = try await client.sellerQaInbox(.init(query: .init(page: page)))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return SellerQaInboxData(
                    page: body.page,
                    total: body.total,
                    pendingCount: body.pendingCount,
                    avgFirstResponseMinutes: body.avgFirstResponseMinutes,
                    questions: body.questions.map {
                        SellerQuestionData(
                            id: $0.id,
                            questionText: $0.questionText,
                            askerFirstName: $0.askerFirstName,
                            createdAt: $0.createdAt,
                            productTitle: $0.productTitle,
                            answers: $0.answers.map {
                                SellerQuestionAnswerData(id: $0.id, answerText: $0.answerText)
                            },
                            answered: $0.answered
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    /// The answer is published or held by the server's own rules, so the answer's state is what comes back.
    func answerSellerQuestion(_ questionId: UUID, text: String, idempotencyKey: String) async throws -> String {
        try await Problem.guarded {
            let response = try await client.answerProductQuestion(.init(
                path: .init(questionId: questionId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(answerText: text))
            ))
            if case .ok(let ok) = response {
                return String(describing: try ok.body.json.status).uppercased()
            }
            throw Problem.failure(response)
        }
    }

    /// The store's returns: the server's summaries. One return is read whole by `storeReturn`.
    func storeReturns() async throws -> [StoreReturnRowData] {
        try await Problem.guarded {
            let response = try await client.listStoreReturns(.init())
            if case .ok(let ok) = response {
                guard case .json(let payload) = ok.body else { throw Problem.failure(response) }
                return payload.items.map {
                    StoreReturnRowData(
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

    func storeReturn(_ returnId: UUID) async throws -> ReturnData {
        try await Problem.guarded {
            let response = try await client.getStoreReturn(.init(path: .init(returnId: returnId.uuidString)))
            if case .ok(let ok) = response {
                return try Self.returnCase(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// The step the store runs next on a return. The server refuses one it did not offer.
    func runStoreReturnStep(_ returnId: UUID, step: String, reason: String? = nil, idempotencyKey: String) async throws -> ReturnData {
        try await Problem.guarded {
            let response = try await client.runStoreReturnStep(.init(
                path: .init(returnId: returnId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    // An unknown step used to go out as APPROVE. One the contract does not know is refused here.
                    step: try Self.contractValue(step),
                    note: nil,
                    reason: reason,
                    includeShipping: nil,
                    restock: nil
                ))
            ))
            if case .ok(let ok) = response {
                return try Self.returnCase(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// A string the screen holds, as the contract's enum, or a validation refusal when the contract has no such value.
    private static func contractValue<T: RawRepresentable>(_ raw: String) throws -> T where T.RawValue == String {
        guard let value = T(rawValue: raw) else { throw AuthFailure.refused(code: "validation") }
        return value
    }

    func storeDisputes() async throws -> [StoreDisputeRowData] {
        try await Problem.guarded {
            let response = try await client.listStoreDisputes(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    StoreDisputeRowData(
                        id: $0.id,
                        number: $0.number,
                        status: $0.status,
                        reasonCode: $0.reasonCode,
                        createdAt: $0.createdAt
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func storeDispute(_ disputeId: UUID) async throws -> DisputeData {
        try await Problem.guarded {
            let response = try await client.getStoreDispute(.init(path: .init(disputeId: disputeId.uuidString)))
            if case .ok(let ok) = response {
                return try Self.disputeCase(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func replyStoreDispute(_ disputeId: UUID, body text: String, idempotencyKey: String) async throws -> DisputeData {
        try await Problem.guarded {
            let response = try await client.replyStoreDispute(.init(
                path: .init(disputeId: disputeId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm([
                    .body(.init(payload: .init(body: HTTPBody(text))))
                ])
            ))
            if case .ok(let ok) = response {
                return try Self.disputeCase(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }
}
