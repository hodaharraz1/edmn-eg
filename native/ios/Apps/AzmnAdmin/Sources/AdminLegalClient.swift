import AzmnAdminKit
import Foundation

/**
 The terms and the privacy policy over the app's own pinned session, the way `AdminConfigClient` reads the public app
 config: the admin spec carries no content operation and this app must not link the customer client, so this one GET is
 built here instead of going through the generated client.

 The endpoint is public (`security: []` in `openapi/mobile.v1.json`), so no bearer is sent. That is the point: the screen
 has to open before an admin signs in, because the store review asks for the privacy policy inside the app and a reviewer
 has no account.
 */
struct AdminLegalClient: Sendable {
    let baseURL: URL
    let session: URLSession

    func document(slug: String) async throws -> AdminLegalDocument {
        var request = URLRequest(url: baseURL.appending(path: "api/v1/content/legal/\(slug)"))
        request.timeoutInterval = 15
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AdminFailure("network", message: String(describing: error), transient: true)
        }
        guard let http = response as? HTTPURLResponse else {
            throw AdminFailure("network", message: "no response", transient: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            let code = AdminProblem.code(http, body: String(data: data, encoding: .utf8))
            throw AdminFailure(code, message: nil, transient: AdminProblem.isTransient(code))
        }
        let wire: LegalDocumentWire
        do {
            wire = try AdminJSON.decoder.decode(LegalDocumentWire.self, from: data)
        } catch {
            throw AdminFailure("invalid_response", message: String(describing: error))
        }
        return AdminLegalDocument(slug: wire.slug, title: wire.title, body: wire.body, approved: wire.approved)
    }
}

/// The JSON the spec declares for `LegalDocument`: the only place its field names appear.
private struct LegalDocumentWire: Decodable {
    let slug: String
    let title: String
    let body: String
    let approved: Bool
}
