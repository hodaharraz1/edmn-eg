import Foundation
@testable import AzmnSessionKit

/// A store in a variable, with a lock because the tests call it from several tasks at once.
final class FakeStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var session: AzmnSession?
    private let installation: String
    private(set) var writes = 0
    private(set) var clears = 0

    init(session: AzmnSession? = nil, installation: String = "installation-0000000001") {
        self.session = session
        self.installation = installation
    }

    func read() -> AzmnSession? {
        lock.lock()
        defer { lock.unlock() }
        return session
    }

    func write(_ session: AzmnSession) throws {
        lock.lock()
        defer { lock.unlock() }
        self.session = session
        writes += 1
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        session = nil
        clears += 1
    }

    func installationId() -> String { installation }
}

/// A gateway that answers from a script and counts calls.
actor FakeGateway: AuthGateway {
    private let refreshAnswer: @Sendable () throws -> TokenSet
    private let signInAnswer: @Sendable () throws -> TokenSet
    private(set) var signInCalls = 0
    private(set) var registerCalls = 0
    private(set) var refreshCalls = 0
    private(set) var signOutCalls = 0
    private(set) var lastCaptcha: String?

    init(
        refreshAnswer: @escaping @Sendable () throws -> TokenSet,
        signInAnswer: @escaping @Sendable () throws -> TokenSet = { Fixtures.tokens("access-1", "refresh-1") }
    ) {
        self.refreshAnswer = refreshAnswer
        self.signInAnswer = signInAnswer
    }

    func register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Bool,
        device: Device
    ) async throws -> TokenSet {
        registerCalls += 1
        return try signInAnswer()
    }

    func signIn(identifier: String, password: String, device: Device) async throws -> TokenSet {
        signInCalls += 1
        return try signInAnswer()
    }

    func signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String?
    ) async throws -> TokenSet {
        lastCaptcha = captchaToken
        return try await signIn(identifier: identifier, password: password, device: device)
    }

    func refresh(refreshToken: String, installationId: String) async throws -> TokenSet {
        refreshCalls += 1
        return try refreshAnswer()
    }

    func signOut(accessToken: String) async throws {
        signOutCalls += 1
    }
}

enum Fixtures {
    static let base = Date(timeIntervalSince1970: 1_000_000)

    static func tokens(
        _ access: String,
        _ refresh: String,
        accessExpiresIn: TimeInterval = 600,
        sessionExpiresIn: TimeInterval? = 86_400
    ) -> TokenSet {
        TokenSet(
            userId: "user-1",
            fullName: "منى",
            accessToken: access,
            accessTokenExpiresAt: base.addingTimeInterval(accessExpiresIn),
            refreshToken: refresh,
            sessionExpiresAt: sessionExpiresIn.map { base.addingTimeInterval($0) }
        )
    }

    static func session(
        access: String = "access-1",
        refresh: String = "refresh-1",
        accessExpiresIn: TimeInterval = 600,
        sessionExpiresIn: TimeInterval? = 86_400
    ) -> AzmnSession {
        AzmnSession(
            userId: "user-1",
            fullName: "منى",
            accessToken: access,
            accessTokenExpiresAt: base.addingTimeInterval(accessExpiresIn),
            refreshToken: refresh,
            sessionExpiresAt: sessionExpiresIn.map { base.addingTimeInterval($0) },
            installationId: "installation-0000000001"
        )
    }

    static let device = Device(
        installationId: "installation-0000000001",
        platform: "IOS",
        deviceName: nil,
        appVersion: "0.2.0"
    )
}
