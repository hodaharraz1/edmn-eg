import AzmnAdminKit
import AzmnAPIAdmin

import Foundation
import OpenAPIRuntime

/**
 The auth half of the admin gateway over the generated client, written the way the customer app writes its own
 (`Apps/AzmnCustomer/Sources/GeneratedGateway.swift`, `AuthCalls.swift`):

 - the generated package is a build input (`AzmnAPIAdmin`, built from openapi/admin.v1.json at build time);
 - no nested generated payload type is ever named: `ok.body.json` is inferred, re-encoded, and read into the app's own
   structs, so a generator rename cannot reach a view;
 - path, query and header parameters go through the operation's `Input` initialisers, in the schema's property order;
 - `Idempotency-Key` is spelled `Idempotency_hyphen_Key` in the generated initialiser;
 - the platform vocabulary goes through `rawValue`, so this file does not depend on how a generated case is spelled.

 This file covers login, refresh, logout, the MFA calls, step-up and `/me`. The screen loaders (dashboard, the 14 queues,
 the 9 details, safety, sessions, classifieds) live in AdminCalls.swift.
 */
struct AdminAuthCalls: Sendable {
    let client: Client

    /// What the server said about the sign-in, in the app's own terms: the tokens the session needs, the name to show,
    /// and the MFA answer that decides whether the gate asks for a code next.
    struct SignedIn: Sendable {
        let userId: String
        let fullName: String
        let accessToken: String
        let accessTokenExpiresAt: Date
        let refreshToken: String
        let sessionExpiresAt: Date
        let mfaRequired: Bool
        let mfaEnrolled: Bool
    }

    /// The operation id of the generated login call, which is the key the problem body is kept under.
    private static let loginOperationID = "adminLogin"

    /// [captchaToken] is set only on the retry that follows a `captchaRequired` refusal (SEC-194): the first attempt sends
    /// nothing, exactly like the Flutter screen, so an operator is never shown a challenge the server did not ask for.
    func login(identifier: String, password: String, installationId: String, appVersion: String,
               captchaToken: String? = nil) async throws -> SignedIn {
        try await AdminProblem.guardCall {
            let response = try await client.adminLogin(
                headers: .init(X_hyphen_EDMN_hyphen_Installation: installationId),
                body: .json(.init(
                    identifier: identifier,
                    password: password,
                    device: .init(
                        installationId: installationId,
                        platform: .init(rawValue: "IOS")!,
                        deviceName: nil,
                        appVersion: appVersion
                    ),
                    captchaToken: captchaToken
                ))
            )
            switch response {
            case .ok(let ok):
                let wire = try AdminJSON.decode(LoginWire.self, from: try ok.body.json)
                return SignedIn(
                    userId: wire.user.id,
                    fullName: wire.user.fullName,
                    accessToken: wire.tokens.accessToken,
                    accessTokenExpiresAt: wire.tokens.accessTokenExpiresAt,
                    refreshToken: wire.tokens.refreshToken,
                    sessionExpiresAt: wire.tokens.sessionExpiresAt,
                    mfaRequired: wire.mfa.required,
                    mfaEnrolled: wire.mfa.enrolled
                )
            // The 422's body carries `fieldErrors.captcha` (SEC-194); the middleware kept it because the spec declares
            // no content on this answer.
            default: throw AdminProblem.failure(response, operationID: Self.loginOperationID)
            }
        }
    }

    func refresh(refreshToken: String, installationId: String) async throws -> TokenPairWire {
        try await AdminProblem.guardCall {
            let response = try await client.adminRefreshToken(
                headers: .init(X_hyphen_EDMN_hyphen_Installation: installationId),
                body: .json(.init(refreshToken: refreshToken, installationId: installationId))
            )
            switch response {
            case .ok(let ok): return try AdminJSON.decode(TokenPairWire.self, from: try ok.body.json)
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func logout() async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminLogout()
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    /// The enrolment secret, shown once. It is returned to the caller and never stored: the operator reads it into their
    /// authenticator, and the app keeps only the fact that enrolment happened.
    func enrollTotp() async throws -> String {
        try await AdminProblem.guardCall {
            let response = try await client.adminMfaEnroll()
            switch response {
            case .ok(let ok): return try AdminJSON.decode(EnrolmentWire.self, from: try ok.body.json).secret
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func verifyTotp(code: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminMfaVerify(body: .json(.init(code: code)))
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func stepUp(code: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminStepUp(body: .json(.init(code: code)))
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func me() async throws -> AdminProfile {
        try await AdminProblem.guardCall {
            let response = try await client.adminGetMe()
            switch response {
            case .ok(let ok):
                let wire = try AdminJSON.decode(ProfileWire.self, from: try ok.body.json)
                return AdminProfile(id: wire.id, fullName: wire.fullName, email: wire.email,
                                    permissions: wire.permissions)
            default: throw AdminProblem.failure(response)
            }
        }
    }
}

// MARK: - The auth answers, as JSON

struct LoginUserWire: Decodable {
    let id: String
    let fullName: String
    let isStaff: Bool
}

struct TokenPairWire: Decodable {
    let accessToken: String
    let accessTokenExpiresAt: Date
    let refreshToken: String
    let sessionExpiresAt: Date
}

struct LoginMfaWire: Decodable {
    let required: Bool
    let enrolled: Bool
}

struct LoginWire: Decodable {
    let user: LoginUserWire
    let tokens: TokenPairWire
    let deviceId: String
    let mfa: LoginMfaWire
}

struct EnrolmentWire: Decodable {
    let secret: String
}

struct ProfileWire: Decodable {
    let id: String
    let fullName: String
    let email: String?
    let permissions: [String]
}

/// One encoder and one decoder for every generated payload this app reads: the payload is re-encoded and read as plain
/// JSON, so the app never names a generated type and a schema field name appears in exactly one place.
enum AdminJSON {
    /// The server writes `toISOString()`, which always carries milliseconds (`.123Z`), and `.iso8601` refuses them.
    /// A date that reaches the Wire types still in the server's own spelling must be read, so both forms are accepted.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { source in
            let container = try source.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle()) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected an ISO 8601 date, got \(text)")
        }
        return decoder
    }()

    /// The decoder reads ISO 8601, so the encoder must write it: the generated payload is re-encoded before it is read,
    /// and the default strategy would turn a Date into a number the decoder then refuses.
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static func decode<T: Decodable>(_ type: T.Type, from payload: some Encodable) throws -> T {
        try decoder.decode(type, from: try encoder.encode(payload))
    }
}
