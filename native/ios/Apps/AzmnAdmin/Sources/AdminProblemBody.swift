import AzmnAdminKit
import Foundation
import HTTPTypes
import OpenAPIRuntime

/**
 Keeps the body of the last refused call, per operation, so the app can read what the generated client cannot hand it.

 The admin spec declares no content on its error answers (the login operation's 422 has no schema), so the generated
 response case carries no body and `fieldErrors` - the one thing SEC-194 needs - would be out of reach. The bytes are
 still there on the wire, and a middleware sees them before the generated decoder does.

 Reading the body means consuming it, which is harmless here: an error answer declares no content, so nothing downstream
 reads it. Successful answers are never touched. Bodies are kept per operation id, so two calls in flight cannot read each
 other's answer.
 */
final class AdminProblemBody: ClientMiddleware, @unchecked Sendable {
    static let shared = AdminProblemBody()

    private let lock = NSLock()
    private var bodies: [String: String] = [:]

    /// The last refused body for an operation, or nil when it had none. The key is the normal form (`AdminProblemKey`):
    /// the middleware is handed the document's id and the caller reads the generated type's name.
    func lastBody(operationID: String) -> String? {
        lock.withLock { bodies[AdminProblemKey.normalized(operationID)] }
    }

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let (response, responseBody) = try await next(request, body, baseURL)
        let key = AdminProblemKey.normalized(operationID)
        guard !(200..<300).contains(response.status.code) else { return (response, responseBody) }
        // A refusal without a readable body must not leave an older refusal's body behind for this operation.
        guard let responseBody else {
            lock.withLock { bodies[key] = nil }
            return (response, nil)
        }
        var data = Data()
        do {
            for try await chunk in responseBody { data.append(contentsOf: chunk) }
        } catch {
            lock.withLock { bodies[key] = nil }
            return (response, nil)
        }
        lock.withLock { bodies[key] = String(decoding: data, as: UTF8.self) }
        return (response, nil)
    }
}
