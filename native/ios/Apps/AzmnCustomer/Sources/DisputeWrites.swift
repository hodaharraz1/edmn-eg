import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

extension GeneratedGateway {
    /// Opens a dispute on one seller order or one protected deal. The body is multipart on the server; the evidence
    /// photos are an optional part this package leaves out (the picker is a package of its own). The answer is the case
    /// as filed, which the screen opens.
    func openDispute(
        sellerOrderId: UUID?,
        dealId: UUID?,
        reasonCode: String,
        description: String,
        claimedAmountPiastres: Int?,
        idempotencyKey: String
    ) async throws -> DisputeData {
        try await Problem.guarded {
            var parts: [Operations.openDispute.Input.Body.multipartFormPayload] = [
                .reasonCode(.init(payload: .init(body: HTTPBody(reasonCode)))),
                .description(.init(payload: .init(body: HTTPBody(description)))),
            ]
            if let sellerOrderId {
                parts.append(.sellerOrderId(.init(payload: .init(body: HTTPBody(sellerOrderId.uuidString)))))
            }
            if let dealId {
                parts.append(.dealId(.init(payload: .init(body: HTTPBody(dealId.uuidString)))))
            }
            if let claimedAmountPiastres {
                parts.append(.claimedAmountPiastres(.init(payload: .init(body: HTTPBody(String(claimedAmountPiastres))))))
            }
            let response = try await client.openDispute(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok(let ok) = response { return try Self.disputeCase(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// One reply in a dispute's conversation. The attachment is an optional part and stays empty here.
    func replyDispute(disputeId: UUID, body: String, idempotencyKey: String) async throws -> DisputeData {
        try await Problem.guarded {
            let parts: [Operations.replyDispute.Input.Body.multipartFormPayload] = [
                .body(.init(payload: .init(body: HTTPBody(body)))),
            ]
            let response = try await client.replyDispute(.init(
                path: .init(disputeId: disputeId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok(let ok) = response { return try Self.disputeCase(try ok.body.json) }
            throw Problem.failure(response)
        }
    }
}
