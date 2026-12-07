import AzmnAPIMobile
import AzmnSessionKit
import Foundation

extension GeneratedGateway {
    /// Create the account. The server answers 201 with a full session, so the user is signed in on this call.
    func register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Bool,
        device: Device
    ) async throws -> TokenSet {
        let body = Operations.register.Input.Body.json(.init(
            fullName: fullName,
            email: email,
            phone: phone,
            password: password,
            marketingConsent: marketingConsent,
            device: .init(
                installationId: device.installationId,
                platform: .init(rawValue: device.platform) ?? .init(rawValue: "IOS")!,
                deviceName: device.deviceName,
                appVersion: device.appVersion
            )
        ))
        return try await Problem.guarded {
            let response = try await client.register(.init(body: body))
            if case .created(let created) = response {
                let session = try created.body.json
                return TokenSet(
                    userId: session.user.id.uuidString,
                    fullName: session.user.fullName,
                    accessToken: session.tokens.accessToken,
                    accessTokenExpiresAt: session.tokens.accessTokenExpiresAt,
                    refreshToken: session.tokens.refreshToken,
                    sessionExpiresAt: session.tokens.sessionExpiresAt
                )
            }
            throw Problem.failure(response)
        }
    }

    /// A recovery link is mailed. The app says so and never claims the message arrived.
    func forgotPassword(identifier: String) async throws {
        try await Problem.guarded {
            let response = try await client.forgotPassword(.init(body: .json(.init(identifier: identifier))))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func resetPassword(token: String, newPassword: String) async throws {
        try await Problem.guarded {
            let response = try await client.resetPassword(.init(body: .json(.init(token: token, newPassword: newPassword))))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func setMyPhone(_ phone: String) async throws {
        try await Problem.guarded {
            let response = try await client.setMyPhone(.init(body: .json(.init(phone: phone))))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    /// `channel` is the server's own vocabulary: "EMAIL" or "PHONE".
    func sendVerification(channel: String) async throws {
        try await Problem.guarded {
            let response = try await client.sendVerificationCode(.init(body: .json(.init(channel: .init(rawValue: channel)!))))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func confirmVerification(channel: String, code: String) async throws -> Components.Schemas.Profile {
        try await Problem.guarded {
            let response = try await client.confirmVerificationCode(
                .init(body: .json(.init(channel: .init(rawValue: channel)!, code: code)))
            )
            if case .ok(let ok) = response { return try ok.body.json }
            throw Problem.failure(response)
        }
    }
}
