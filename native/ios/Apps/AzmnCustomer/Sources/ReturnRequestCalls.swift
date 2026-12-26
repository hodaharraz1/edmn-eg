import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

extension GeneratedGateway {
    /// Files a return request. The items travel as one JSON part, the way the server's form declares them, and the
    /// evidence photos are an optional part this package leaves out (the picker is a package of its own), so a reason
    /// that demands photos is never offered. The answer is the case as filed, which the screen opens.
    func createReturn(
        sellerOrderId: UUID,
        reason: String,
        description: String,
        items: [(orderItemId: UUID, quantity: Int)],
        idempotencyKey: String
    ) async throws -> ReturnData {
        try await Problem.guarded {
            let payload: [[String: Any]] = items.map {
                ["orderItemId": $0.orderItemId.uuidString, "quantity": $0.quantity]
            }
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            guard let json = String(data: data, encoding: .utf8) else {
                throw AuthFailure.transient(reason: "encode")
            }
            let parts: [Operations.createReturn.Input.Body.multipartFormPayload] = [
                .sellerOrderId(.init(payload: .init(body: HTTPBody(sellerOrderId.uuidString)))),
                .reason(.init(payload: .init(body: HTTPBody(reason)))),
                .description(.init(payload: .init(body: HTTPBody(description)))),
                .items(.init(payload: .init(body: HTTPBody(json)))),
            ]
            let response = try await client.createReturn(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok(let ok) = response { return try Self.returnCase(try ok.body.json) }
            throw Problem.failure(response)
        }
    }
}
