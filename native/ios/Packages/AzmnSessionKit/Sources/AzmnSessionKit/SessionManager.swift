import Foundation

/// The one place that decides whether the app is signed in.
///
/// The rule that matters: the server's refresh token is single-use, so a second concurrent refresh would revoke the
/// session. Callers that arrive while a refresh is running wait on that same task instead of starting another.
public actor SessionManager {
    private let store: SessionStore
    private let gateway: AuthGateway
    private let now: @Sendable () -> Date
    private var refreshTask: Task<AzmnSession?, Error>?

    public init(
        store: SessionStore,
        gateway: AuthGateway,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.gateway = gateway
        self.now = now
    }

    public func installationId() -> String { store.installationId() }

    public func current() -> AzmnSession? { store.read() }

    /// `captchaToken` is the answer to the login captcha when the screen had one, and nil when it did not: the server
    /// reads a missing token as "no captcha on this platform" and the call is otherwise unchanged.
    public func signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String? = nil
    ) async throws -> AzmnSession {
        let tokens = try await gateway.signIn(
            identifier: identifier,
            password: password,
            device: device,
            captchaToken: captchaToken
        )
        return try persist(tokens, identity: nil, installationId: device.installationId)
    }

    /// Create the account. The server answers with a session, so the user is signed in on the same call, as in Flutter.
    public func register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Bool,
        device: Device
    ) async throws -> AzmnSession {
        let tokens = try await gateway.register(
            fullName: fullName,
            email: email,
            phone: phone,
            password: password,
            marketingConsent: marketingConsent,
            device: device
        )
        return try persist(tokens, identity: nil, installationId: device.installationId)
    }

    public func validSession() async throws -> AzmnSession? {
        guard let stored = store.read() else { return nil }
        if stored.isSessionOver(now: now()) {
            store.clear()
            return nil
        }
        if !stored.isAccessExpired(now: now()) { return stored }

        if let running = refreshTask { return try await running.value }
        let task = Task { try await performRefresh() }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    /**
     A request came back 401 carrying `staleToken`. Answer the session to retry it with, or nil when the server refused
     the refresh (the user signs in again).

     Single-flight on the same task as `validSession`: the refresh token is single-use, so five screens that all see 401
     at the same moment must produce one refresh call. A caller that arrives after another one already refreshed with a
     newer token gets that token and no second call is made.
     */
    public func refreshAfterUnauthorized(staleToken: String) async throws -> AzmnSession? {
        if let current = store.read(), current.accessToken != staleToken, !current.isAccessExpired(now: now()) {
            return current
        }
        if let running = refreshTask { return try await running.value }
        let task = Task { try await performRefresh(force: true) }
        refreshTask = task
        defer { refreshTask = nil }
        // Throws only when the failure was transient (offline, 5xx): a refusal clears the session and answers nil, so a
        // caller can tell "sign in again" from "the network is down" (REFRESH-02).
        return try await task.value
    }

    /// Local first, server best effort: a failed logout must never leave the user signed in on this device.
    ///
    /// FIX-SIGNOUT-01: the answer says whether the SERVER confirmed the logout. It used to be `try?`, so a call that never
    /// arrived was indistinguishable from a revoked session and the screen could not tell the user that the session may
    /// still be open on the server. The local session is cleared either way.
    @discardableResult
    public func signOut() async -> Bool {
        let current = store.read()
        // Cleared after the call, not before: the request takes its bearer from the store, so clearing first sent the
        // logout without a token, the server refused it, and the session stayed alive server-side.
        defer { store.clear() }
        guard let current else { return true }
        do {
            try await gateway.signOut(accessToken: current.accessToken)
            return true
        } catch {
            return false
        }
    }

    /// [force] refreshes even while the stored token still looks fresh: the server answered 401 with it, so its own
    /// expiry is not to be trusted (a clock difference, a rotated key, a token revoked elsewhere).
    private func performRefresh(force: Bool = false) async throws -> AzmnSession? {
        guard let latest = store.read() else { return nil }
        if latest.isSessionOver(now: now()) {
            store.clear()
            return nil
        }
        if !force, !latest.isAccessExpired(now: now()) { return latest }
        do {
            let tokens = try await gateway.refresh(
                refreshToken: latest.refreshToken,
                installationId: latest.installationId
            )
            return try persist(
                tokens,
                identity: (userId: latest.userId, fullName: latest.fullName),
                installationId: latest.installationId
            )
        } catch let failure as AuthFailure {
            if case .refused = failure {
                store.clear()
                return nil
            }
            throw failure
        }
    }

    private func persist(
        _ tokens: TokenSet,
        identity: (userId: String, fullName: String)?,
        installationId: String
    ) throws -> AzmnSession {
        let session = AzmnSession(
            userId: identity?.userId ?? tokens.userId,
            fullName: identity?.fullName ?? tokens.fullName,
            accessToken: tokens.accessToken,
            accessTokenExpiresAt: tokens.accessTokenExpiresAt,
            refreshToken: tokens.refreshToken,
            sessionExpiresAt: tokens.sessionExpiresAt,
            installationId: installationId
        )
        try store.write(session)
        return session
    }
}
