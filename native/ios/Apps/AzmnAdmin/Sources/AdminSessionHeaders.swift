import Foundation
import HTTPTypes
import OpenAPIRuntime

/// Adds the session's bearer token and the per-installation header to every generated admin request.
///
/// The customer app has a copy of this in its own target (`Apps/AzmnCustomer/Sources/GeneratedGateway.swift`), and a
/// separate target cannot see it. Lifting it into a shared package would mean touching a package outside the admin app, so
/// the admin keeps its own: the two read the same two values per call, which is what makes a refresh or a sign-out take
/// effect on the next request without rebuilding the client.
///
/// The installation header is not decoration: the server rate-limits anonymous traffic per installation, and a request
/// without it is throttled as an unknown client.
struct AdminSessionHeaders: ClientMiddleware {
    let token: @Sendable () -> String?
    let installationId: @Sendable () -> String?

    /// The header name the server reads.
    private static let installationField = HTTPField.Name("X-EDMN-Installation")

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        if let token = token(), !token.isEmpty {
            request.headerFields[.authorization] = "Bearer \(token)"
        }
        if let installation = installationId(), !installation.isEmpty,
           let field = Self.installationField {
            request.headerFields[field] = installation
        }
        return try await next(request, body, baseURL)
    }
}
