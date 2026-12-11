import AzmnAPIMobile
import AzmnSessionKit
import Foundation

/// The price alerts the product page toggles (`engage_widgets.dart:17-67`).
///
/// The server answers every call with the list as it stands, so a chip never claims an alert the server refused, and the
/// kinds come back as the raw strings the screen compares against. The path's `kind` is a generated enum: the helper
/// below lets the call site keep using the raw string the screen already holds.
/// What the installment line shows, already formatted, so the screen never names a generated response type.
struct InstallmentLineData: Equatable {
    let title: String
    let message: String
}

extension GeneratedGateway {
    /// Flutter's `installmentQuote` (`engage_widgets.dart:71-102`): the last plan the server offers, or nil when
    /// installments are off, no plan came back, or the call failed - the line is display only and never an error.
    func installmentLine(amountPiastres: Int) async throws -> InstallmentLineData? {
        try await Problem.guarded {
            let response = try await client.getInstallmentQuote(.init(query: .init(amountPiastres: amountPiastres)))
            guard case .ok(let ok) = response else { throw Problem.failure(response) }
            let quote = try ok.body.json
            guard quote.enabled, let plan = quote.plans.last else { return nil }
            let title = String(
                format: String(localized: "installmentLine"),
                Int64(plan.months),
                AzmnMoney.egp(plan.monthlyPiastres)
            )
            let note = (quote.providerNameAr ?? "") + " \u{00B7} " + String(localized: "installmentMockNote")
            return InstallmentLineData(title: title, message: note)
        }
    }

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
