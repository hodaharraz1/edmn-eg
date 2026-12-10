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
    let token: @Sendable () -> String?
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
