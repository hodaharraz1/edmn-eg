import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

/// A legal document from the content API: the terms or the privacy policy, as legal approved them.
struct LegalDocumentData: Sendable {
    let title: String
    let body: String
    /// False while the wording is still a draft; the server decides, the app does not mark anything itself.
    let approved: Bool
}

extension GeneratedGateway {
    /// The words are the server's and arrive approved, so a wording change never needs a release.
    func legalDocument(slug: String, installationId: String) async throws -> LegalDocumentData {
        try await Problem.guarded {
            let response = try await client.getLegalDocument(.init(
                path: .init(slug: slug),
                headers: .init(X_hyphen_EDMN_hyphen_Installation: installationId)
            ))
            if case .ok(let ok) = response {
                let document = try ok.body.json
                return LegalDocumentData(title: document.title, body: document.body, approved: document.approved)
            }
            throw Problem.failure(response)
        }
    }
}
