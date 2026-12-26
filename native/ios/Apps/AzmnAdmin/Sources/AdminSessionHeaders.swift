import Foundation
import HTTPTypes
import OpenAPIRuntime

/// Adds the session's bearer token and the per-installation header to every generated admin request, and keeps the
/// request alive across an access token the server no longer accepts.
///
/// The customer app has a copy of the header half in its own target (`Apps/AzmnCustomer/Sources/GeneratedGateway.swift`),
/// and a separate target cannot see it. Lifting it into a shared package would mean touching a package outside the admin
/// app, so the admin keeps its own: the two read the same two values per call, which is what makes a refresh or a
/// sign-out take effect on the next request without rebuilding the client.
///
/// The installation header is not decoration: the server rate-limits anonymous traffic per installation, and a request
/// without it is throttled as an unknown client.
///
/// REFRESH-ADMIN-01: before this, the app sent whatever token the Keychain held and treated the server's 401 as a dead
/// session, so an admin was signed out roughly every ten minutes - the life of an access token. Two things happen here
/// instead:
///  - the token is asked for through the session (`token`), which refreshes it when it is near expiry, so most requests
///    never meet a 401 at all;
///  - a 401 that does arrive is answered by refreshing once and sending the same request again (`refresh`), so the
///    original call is neither lost nor duplicated: the retry carries the same bytes and the same Idempotency-Key.
///
/// Not every 401 is an expired token: the server answers `step_up_required` and `mfa_required` with 401 as well
/// (`src/server/api/errors.ts`). Those must reach the screen as their own code - a step-up prompt, the MFA gate - so the
/// body is read first and only an authentication failure is retried.
struct AdminSessionHeaders: ClientMiddleware {
    /// The token to send. Asked per request, and already refreshed when it was near expiry.
    let token: @Sendable () async -> String?
    /// The token to retry a refused request with, or nil when the server refused the refresh itself. A throw means the
    /// refresh could not reach the server: the call then fails as a network failure and the session survives
    /// (REFRESH-02), instead of the 401 reading as a dead session.
    let refresh: @Sendable (_ staleToken: String) async throws -> String?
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
        // The refresh call must not go through the session: asking for a token there would wait on the very refresh it
        // is making (the session's single-flight task), and a 401 from it must never start another one. Sign-in is the
        // same case: there is nothing to renew yet, and a stale bearer on it helps nobody.
        let path = request.path ?? ""
        let isTokenCall = path.hasSuffix("/auth/token/refresh") || path.hasSuffix("/auth/login")
        let sent = isTokenCall ? "" : (await token() ?? "")
        if !sent.isEmpty {
            request.headerFields[.authorization] = "Bearer \(sent)"
        }
        if let installation = installationId(), !installation.isEmpty,
           let field = Self.installationField {
            request.headerFields[field] = installation
        }
        // The body is buffered once so a retry can send the same bytes: a stream that has been read cannot produce a
        // second one, and a write that is retried must be the same write, not a different one.
        let buffered = await Self.buffer(body)
        let payload = buffered.map { HTTPBody($0) } ?? body
        let answer = try await next(request, payload, baseURL)

        // A 2FA code call answers a wrong code with 401 `unauthenticated` too. Retrying it after a refresh sent every
        // wrong code twice, so an operator hit the 5-per-15-minutes limit after two or three tries ("too many attempts").
        // The token on these calls was just issued or just refreshed by `token()`, so a 401 here means the code.
        let isCodeCall = path.hasSuffix("/auth/mfa/verify") || path.hasSuffix("/auth/step-up")
        guard answer.0.status.code == 401, !sent.isEmpty, !isCodeCall else { return answer }
        let refused = await Self.text(of: answer.1)
        let replayable = body == nil || buffered != nil
        guard replayable, Self.isExpiredToken(refused) else {
            return (answer.0, refused.map { HTTPBody($0) } ?? answer.1)
        }
        guard let fresh = try await refresh(sent), !fresh.isEmpty, fresh != sent else {
            return (answer.0, refused.map { HTTPBody($0) } ?? answer.1)
        }
        var retry = request
        retry.headerFields[.authorization] = "Bearer \(fresh)"
        return try await next(retry, payload, baseURL)
    }

    /// The whole body as bytes, or nil when there was none (a GET, a DELETE).
    private static func buffer(_ body: HTTPBody?) async -> Data? {
        guard let body else { return nil }
        var data = Data()
        do {
            for try await chunk in body { data.append(contentsOf: chunk) }
        } catch {
            return nil
        }
        return data
    }

    /// The body as text, for reading a refusal's problem document.
    private static func text(of body: HTTPBody?) async -> String? {
        guard let data = await buffer(body) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// True when a 401 means "this access token is no longer accepted": no problem document at all, or the
    /// authentication code. Everything else - a step-up prompt, the MFA gate - is the answer the screen needs, and
    /// refreshing for it would send the same write a second time and still be refused.
    private static func isExpiredToken(_ body: String?) -> Bool {
        guard let code = AdminProblem.problemCode(in: body) else { return true }
        return code == "unauthenticated"
    }
}
