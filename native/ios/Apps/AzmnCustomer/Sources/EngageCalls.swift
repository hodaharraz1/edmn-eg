import AzmnAPIMobile
import AzmnSessionKit
import Foundation

/// The price alerts the product page toggles (`engage_widgets.dart:17-67`).
///
/// The server answers every call with the list as it stands, so a chip never claims an alert the server refused, and the
/// kinds come back as the raw strings the screen compares against. The path's `kind` is a generated enum: the helper
/// below lets the call site keep using the raw string the screen already holds.
extension GeneratedGateway {
    func priceAlerts(productId: UUID) async throws -> Set<String> {
        try await Problem.guarded {
            let response = try await client.listPriceAlerts(.init(query: .init(productId: productId.uuidString)))
            if case .ok(let ok) = response {
                return Set(try ok.body.json.items.map { $0.kind.rawValue })
            }
            throw Problem.failure(response)
        }
    }

    func setPriceAlert(productId: UUID, kind: String, idempotencyKey: String) async throws -> Set<String> {
        try await Problem.guarded {
            let response = try await client.setPriceAlert(.init(
                path: .init(productId: productId.uuidString, kind: alertKind(kind)),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return Set(try ok.body.json.items.map { $0.kind.rawValue })
            }
            throw Problem.failure(response)
        }
    }

    func cancelPriceAlert(productId: UUID, kind: String, idempotencyKey: String) async throws -> Set<String> {
        try await Problem.guarded {
            let response = try await client.cancelPriceAlert(.init(
                path: .init(productId: productId.uuidString, kind: alertKind(kind)),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return Set(try ok.body.json.items.map { $0.kind.rawValue })
            }
            throw Problem.failure(response)
        }
    }

    /// The generated enum for the path's `kind`, inferred from the argument it fills. The API has exactly the two kinds
    /// the screen sends, so an unknown one is a programming error, not a state to render.
    private func alertKind<K>(_ raw: String) -> K where K: RawRepresentable, K.RawValue == String {
        guard let value = K(rawValue: raw) else {
            preconditionFailure("unknown price alert kind")
        }
        return value
    }
}
