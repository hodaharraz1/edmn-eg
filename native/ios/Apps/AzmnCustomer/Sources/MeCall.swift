import Foundation
import AzmnAPIMobile
import AzmnSessionKit

extension GeneratedGateway {
    /// `/me` with the session's token: what 0.2 proves end to end on iOS. A refusal is the same `AuthFailure` the session
    /// module already understands, so the caller drops the session instead of showing a stale name.
    func me() async throws -> Components.Schemas.Profile {
        do {
            let response = try await client.getMe(.init())
            switch response {
            case .ok(let ok):
                return try ok.body.json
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

    /// PATCH /me: the name, and the marketing choice when the screen passes one (nil leaves it as the server has it).
    /// The answer is the profile as saved, so the screen shows the server's copy rather than the text that was typed.
    func updateMe(fullName: String, marketingOptIn: Bool?) async throws -> Components.Schemas.Profile {
        try await Problem.guarded {
            let response = try await client.updateMe(.init(body: .json(.init(
                fullName: fullName,
                marketingOptIn: marketingOptIn
            ))))
            if case .ok(let ok) = response { return try ok.body.json }
            throw Problem.failure(response)
        }
    }
}
