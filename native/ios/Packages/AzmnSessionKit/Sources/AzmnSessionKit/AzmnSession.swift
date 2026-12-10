import Foundation

/// A signed-in session, as the server described it. Dates, not strings: the network layer parses RFC 3339 once.
public struct AzmnSession: Codable, Sendable, Equatable {
    public let userId: String
    public let fullName: String
    public let accessToken: String
    public let accessTokenExpiresAt: Date
    public let refreshToken: String
    public let sessionExpiresAt: Date?
    public let installationId: String

    public init(
        userId: String,
        fullName: String,
        accessToken: String,
        accessTokenExpiresAt: Date,
        refreshToken: String,
        sessionExpiresAt: Date?,
        installationId: String
    ) {
        self.userId = userId
        self.fullName = fullName
        self.accessToken = accessToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
        self.refreshToken = refreshToken
        self.sessionExpiresAt = sessionExpiresAt
        self.installationId = installationId
    }

    /// Refresh a little early rather than racing the clock: a request already in flight would 401.
    public static let defaultSkew: TimeInterval = 60

    public func isAccessExpired(now: Date, skew: TimeInterval = AzmnSession.defaultSkew) -> Bool {
        accessTokenExpiresAt.addingTimeInterval(-skew) <= now
    }

    /// The whole session is over: refreshing cannot help, the user signs in again.
    public func isSessionOver(now: Date) -> Bool {
        guard let sessionExpiresAt else { return false }
        return sessionExpiresAt <= now
    }
}

/// The device block every auth call sends; the server binds a session to an installation.
public struct Device: Sendable, Equatable {
    public let installationId: String
    public let platform: String
    public let deviceName: String?
    public let appVersion: String

    public init(installationId: String, platform: String, deviceName: String?, appVersion: String) {
        self.installationId = installationId
        self.platform = platform
        self.deviceName = deviceName
        self.appVersion = appVersion
    }
}

/// What the server returns on a successful sign-in (identity included) or refresh (identity empty: it is already known).
public struct TokenSet: Sendable, Equatable {
    public let userId: String
    public let fullName: String
    public let accessToken: String
    public let accessTokenExpiresAt: Date
    public let refreshToken: String
    public let sessionExpiresAt: Date?

    public init(
        userId: String,
        fullName: String,
        accessToken: String,
        accessTokenExpiresAt: Date,
        refreshToken: String,
        sessionExpiresAt: Date?
    ) {
        self.userId = userId
        self.fullName = fullName
        self.accessToken = accessToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
        self.refreshToken = refreshToken
        self.sessionExpiresAt = sessionExpiresAt
    }
}

/// A refusal the UI can name. `refused` clears the session; `transient` (offline, 5xx) must not sign the user out.
public enum AuthFailure: Error, Equatable {
    case refused(code: String?)
    case transient(reason: String)
}

/// The calls the session needs. Implemented over the generated client by the app; scripted by the tests.
public protocol AuthGateway: Sendable {
    func signIn(identifier: String, password: String, device: Device) async throws -> TokenSet
    /// Sign in with the captcha answer the login screen collected; `nil` when the screen had no captcha to solve.
    func signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String?
    ) async throws -> TokenSet
    func register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Bool,
        device: Device
    ) async throws -> TokenSet
    func refresh(refreshToken: String, installationId: String) async throws -> TokenSet
    func signOut(accessToken: String) async throws
}

extension AuthGateway {
    /// The captcha-aware sign-in. The default delegates to the three-argument call, so a gateway that has not been
    /// taught to send the token keeps compiling and behaves exactly as before; the customer and admin live gateways
    /// override it and put the token in the request body.
    public func signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String?
    ) async throws -> TokenSet {
        try await signIn(identifier: identifier, password: password, device: device)
    }

    /// Registration is a customer-app call. A gateway that has no account creation (the admin app signs in only)
    /// refuses it instead of having to implement it.
    public func register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Bool,
        device: Device
    ) async throws -> TokenSet {
        throw AuthFailure.refused(code: "unsupported")
    }
}

/// Where the session lives between launches: the Keychain in the app, a variable in the tests.
public protocol SessionStore: Sendable {
    func read() -> AzmnSession?
    func write(_ session: AzmnSession) throws
    func clear()
    /// Identifies the installation, not the user: it survives sign-out.
    func installationId() -> String
}
