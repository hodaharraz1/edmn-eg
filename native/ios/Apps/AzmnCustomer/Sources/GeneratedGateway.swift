import Foundation
import HTTPTypes
import AzmnAPIMobile
import AzmnSessionKit
import OpenAPIRuntime

/// Adds the session's bearer token and the per-installation header to every generated request. Both are read per call, so
/// a refresh or a sign-out takes effect on the next request without rebuilding the client.
///
/// The installation header is not decoration: the server rate-limits anonymous traffic per installation
/// (`src/server/api/rate-limit.ts`), and the Flutter client sends the same header on every request
/// (`packages/edmn_core/lib/src/api/api_client.dart`), so a request without it is throttled as an unknown client.
struct SessionHeaders: ClientMiddleware {
    /// The token to send. Asked per request, and already refreshed when it was near expiry.
    let token: @Sendable () async -> String?
    /// The token to retry a refused request with, or nil when the server refused the refresh itself. A throw means the
    /// refresh could not reach the server: the call then fails as a network failure and the session survives
    /// (REFRESH-02), instead of the 401 reading as a dead session.
    let refresh: @Sendable (_ staleToken: String) async throws -> String?
    let installationId: @Sendable () -> String?

    /// The header name the server reads (`X-EDMN-Installation`).
    private static let installationField = HTTPField.Name("X-EDMN-Installation")

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        // The refresh call must not go through the session: asking for a token there would wait on the very refresh it is
        // making, and a 401 from it must never start another one. Sign-in and registration are the same case.
        let path = request.path ?? ""
        let isTokenCall = path.hasSuffix("/auth/token/refresh") || path.hasSuffix("/auth/login") || path.hasSuffix("/auth/register")
        let sent = isTokenCall ? "" : (await token() ?? "")
        if !sent.isEmpty {
            request.headerFields[.authorization] = "Bearer \(sent)"
        }
        if let installation = installationId(), !installation.isEmpty,
           let field = Self.installationField {
            request.headerFields[field] = installation
        }
        // Buffered once so a retry sends the same bytes: a stream that has been read cannot produce a second one.
        let buffered = await Self.buffer(body)
        let payload = buffered.map { HTTPBody($0) } ?? body
        let answer = try await next(request, payload, baseURL)

        guard answer.0.status.code == 401, !sent.isEmpty else { return answer }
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

    private static func text(of body: HTTPBody?) async -> String? {
        guard let data = await buffer(body) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// True when a 401 means "this access token is no longer accepted": no problem document, or the authentication code.
    /// `step_up_required` and `mfa_required` are answered 401 too (`src/server/api/errors.ts`), and those are the answer
    /// the screen needs, not a reason to refresh and send the same write twice.
    private static func isExpiredToken(_ body: String?) -> Bool {
        guard let body, let data = body.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = object["code"] as? String
        else { return true }
        return code == "unauthenticated"
    }
}

/// `AuthGateway` over the generated client. Errors are mapped, not swallowed: a 401 from /auth/login is "wrong
/// credentials" (the server is deliberately vague), a 429 is the login throttle and must reach the user as "later", and a
/// 5xx or a transport error stays transient so the session module keeps the session.
///
/// The response cases are the ones the document declares (200/401/422/429/500) plus the generator's `undocumented`
/// case, so the switch is total: a new status in the spec would fail to compile here instead of falling into a silent
/// branch.
struct GeneratedGateway: AuthGateway {
    let client: Client

    func signIn(identifier: String, password: String, device: Device) async throws -> TokenSet {
        try await signIn(identifier: identifier, password: password, device: device, captchaToken: nil)
    }

    func signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String?
    ) async throws -> TokenSet {
        let body = Operations.login.Input.Body.json(.init(
            identifier: identifier,
            password: password,
            device: .init(
                installationId: device.installationId,
                // The document owns the platform vocabulary ("IOS"/"ANDROID"); going through the raw value keeps this
                // file independent of how a generated case is spelled.
                platform: .init(rawValue: device.platform) ?? .init(rawValue: "IOS")!,
                deviceName: device.deviceName,
                appVersion: device.appVersion
            ),
            captchaToken: captchaToken
        ))
        do {
            let response = try await client.login(.init(body: body))
            switch response {
            case .ok(let ok):
                let session = try ok.body.json
                return TokenSet(
                    userId: session.user.id,
                    fullName: session.user.fullName,
                    accessToken: session.tokens.accessToken,
                    accessTokenExpiresAt: session.tokens.accessTokenExpiresAt,
                    refreshToken: session.tokens.refreshToken,
                    sessionExpiresAt: session.tokens.sessionExpiresAt
                )
            case .unauthorized:
                throw AuthFailure.refused(code: "unauthenticated")
            case .unprocessableContent:
                throw AuthFailure.refused(code: "validation")
            case .tooManyRequests:
                throw AuthFailure.refused(code: "rate_limited")
            case .internalServerError:
                throw AuthFailure.transient(reason: "server_error")
            case .undocumented(let status, _):
                throw status >= 500
                    ? AuthFailure.transient(reason: "http_\(status)")
                    : AuthFailure.refused(code: "http_\(status)")
            }
        } catch let failure as AuthFailure {
            throw failure
        } catch {
            throw AuthFailure.transient(reason: "\(error)")
        }
    }

    func refresh(refreshToken: String, installationId: String) async throws -> TokenSet {
        let body = Operations.refreshToken.Input.Body.json(.init(
            refreshToken: refreshToken,
            installationId: installationId
        ))
        do {
            let response = try await client.refreshToken(.init(body: body))
            switch response {
            case .ok(let ok):
                let pair = try ok.body.json
                // A refresh answer carries tokens only; the session keeps the identity it already has.
                return TokenSet(
                    userId: "",
                    fullName: "",
                    accessToken: pair.accessToken,
                    accessTokenExpiresAt: pair.accessTokenExpiresAt,
                    refreshToken: pair.refreshToken,
                    sessionExpiresAt: pair.sessionExpiresAt
                )
            case .unauthorized:
                throw AuthFailure.refused(code: "unauthenticated")
            case .unprocessableContent:
                throw AuthFailure.refused(code: "validation")
            case .tooManyRequests:
                throw AuthFailure.refused(code: "rate_limited")
            case .internalServerError:
                throw AuthFailure.transient(reason: "server_error")
            case .undocumented(let status, _):
                throw status >= 500
                    ? AuthFailure.transient(reason: "http_\(status)")
                    : AuthFailure.refused(code: "http_\(status)")
            }
        } catch let failure as AuthFailure {
            throw failure
        } catch {
            throw AuthFailure.transient(reason: "\(error)")
        }
    }

    /// Sign-out is local first (the caller already cleared the store): the server call is best effort, so a refusal or
    /// an offline device is not an error the user has to see.
    func signOut(accessToken: String) async throws {
        _ = try await client.logout(.init())
    }
}
