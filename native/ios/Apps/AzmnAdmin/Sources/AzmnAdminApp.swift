import AzmnAPIAdmin
import AzmnAdminKit
import AzmnCore
import AzmnSessionKit
import Foundation
import OpenAPIURLSession
import SwiftUI

/**
 The admin app's object graph, built once.

 The live gateway is over the generated admin client (`AzmnAPIAdmin`, built from `openapi/admin.v1.json` at build time -
 nothing generated is committed). The session, its Keychain store and the pinned URL transport live here and nowhere else,
 the same rule the customer app follows.

 Three pieces join the kit to the network, and each one is small on purpose:
 - `AdminAuthAdapter` gives `SessionManager` its `AuthGateway`: the admin login answers, reduced to the `TokenSet` the
   session kit persists. It also remembers the MFA answer so the gate can tell "code" from "enrol".
 - `AdminSessionPortLive` is the kit's `AdminSessionPort` over that manager, so the screens never see a `SessionManager`.
 - `AdminGatewayLive` forwards the 18 screen operations to `AdminCalls` / `AdminAuthCalls`.
 */
@main
struct AzmnAdminApp: App {
    /// The one thing the app needs an app delegate for: APNs answers the device token here and nowhere else.
    @UIApplicationDelegateAdaptor(AdminAppDelegate.self) private var delegate

    private let model: AdminModel

    init() {
        // CHROME-01: the navigation bars in Cairo and brand blue, before the first one is drawn.
        AzmnChrome.apply()
        let session = CertificatePinning.session(pins: CertificatePinning.configuredPins)
        let store = KeychainSessionStore(service: "com.edmneg.azmn.admin.session")
        let baseURL = AzmnAdminApp.serverURL
        let bridge = AdminSessionBridge(store: store)
        let client = Client(
            serverURL: baseURL,
            // The server sends milliseconds in every timestamp; the default transcoder cannot read them.
            configuration: .init(dateTranscoder: AzmnDateTranscoder()),
            transport: URLSessionTransport(configuration: .init(session: session)),
            middlewares: [
                // Keeps a refused call's body for the readers that need it: SEC-194's `fieldErrors.captcha`, and the
                // problem code that decides between a step-up prompt and a dead session. It sits outside the token
                // middleware so it sees the answer of the request that finally went out, retry included.
                AdminProblemBody.shared,
                // REFRESH-ADMIN-01: the bearer, and the one refresh-and-retry that keeps a ten-minute access token from
                // signing the operator out mid-shift.
                AdminSessionHeaders(
                    token: { await bridge.token() },
                    refresh: { try await bridge.refresh(staleToken: $0) },
                    installationId: { store.installationId() }
                )
            ]
        )
        let authCalls = AdminAuthCalls(client: client)
        let calls = AdminCalls(client: client)
        let adapter = AdminAuthAdapter(calls: authCalls)
        let sessions = SessionManager(store: store, gateway: adapter)
        // The manager needs the client's gateway, so the two middlewares above are given the session only now.
        bridge.attach(sessions)
        AdminPushRegistration.shared.port = AdminPushTokenPortLive(calls: calls)
        model = AdminModel(
            session: AdminSessionPortLive(sessions: sessions, store: store),
            gateway: AdminGatewayLive(calls: calls, auth: authCalls,
                                      legal: AdminLegalClient(baseURL: baseURL, session: session)),
            auth: AdminAuthFlowLive(calls: authCalls, answer: adapter),
            appVersion: AzmnAdminApp.version,
            configSource: AdminConfigClient(baseURL: baseURL, session: session),
            apiBase: baseURL.absoluteString
        )
    }

    var body: some Scene {
        WindowGroup {
            // TEXTSCALE-1's clamp, the iOS half: the one range AzmnTextScale holds for both roots, applied to the root
            // view every admin screen is built inside. Android reads the same 0.85-1.35 from AzmnTheme's density.
            AdminRootView(model: model)
                // CHROME-01: links, toggles and the back chevron in brand blue, not the system blue.
                .tint(AzmnColors.primary)
                .dynamicTypeSize(AzmnTextScale.dynamicTypeRange)
        }
    }

    /// ADMIN-ENV-01: the address the build was pointed at (AZMN_API_BASE_URL, copied into Info.plist), or staging when
    /// the key is absent or unusable. Pinning is unchanged: `PinningDelegate` pins the production host only, whatever
    /// address this returns.
    private static var serverURL: URL {
        let raw = Bundle.main.object(forInfoDictionaryKey: "AZMN_API_BASE_URL") as? String ?? ""
        return URL(string: raw) ?? URL(string: "https://edmn-staging.vercel.app")!
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }
}

/// The session, late-bound: the client is built before the `SessionManager` (the manager's auth gateway needs the
/// client), so the token middleware reads this box and the app fills it in once both exist.
final class AdminSessionBridge: @unchecked Sendable {
    private let lock = NSLock()
    private let store: KeychainSessionStore
    private var manager: SessionManager?

    init(store: KeychainSessionStore) { self.store = store }

    func attach(_ manager: SessionManager) {
        lock.withLock { self.manager = manager }
    }

    private var sessions: SessionManager? { lock.withLock { manager } }

    /// The token to send: the stored one while it is fresh, a refreshed one when it is not. A refresh that cannot reach
    /// the server answers the stored token, and the request then fails on its own with a network sentence.
    func token() async -> String? {
        guard let sessions else { return store.read()?.accessToken }
        let session = (try? await sessions.validSession()) ?? nil
        return session?.accessToken ?? store.read()?.accessToken
    }

    /// The token to retry a refused request with, or nil when the server refused the refresh itself. Throws when the
    /// refresh could not reach the server, so the call reads as a network failure rather than a dead session.
    func refresh(staleToken: String) async throws -> String? {
        guard let sessions else { return nil }
        return try await sessions.refreshAfterUnauthorized(staleToken: staleToken)?.accessToken
    }
}

/// The session kit's `AuthGateway` over the admin login answers. The MFA flags ride along on the same object because the
/// gate needs them immediately after a sign-in and nothing else knows them.
final class AdminAuthAdapter: AuthGateway, @unchecked Sendable {
    private let calls: AdminAuthCalls
    private let lock = NSLock()
    private var answer: AdminAuthCalls.SignedIn?

    init(calls: AdminAuthCalls) { self.calls = calls }

    var lastMfaEnrolled: Bool {
        lock.withLock { answer?.mfaEnrolled ?? true }
    }

    func signIn(identifier: String, password: String, device: Device) async throws -> TokenSet {
        try await signIn(identifier: identifier, password: password, device: device, captchaToken: nil)
    }

    /// The captcha-aware sign-in (SEC-194): the token reaches the request body and nowhere else.
    func signIn(identifier: String, password: String, device: Device, captchaToken: String?) async throws -> TokenSet {
        let signedIn = try await calls.login(identifier: identifier, password: password,
                                             installationId: device.installationId, appVersion: device.appVersion,
                                             captchaToken: captchaToken)
        lock.withLock { answer = signedIn }
        return TokenSet(userId: signedIn.userId, fullName: signedIn.fullName,
                        accessToken: signedIn.accessToken, accessTokenExpiresAt: signedIn.accessTokenExpiresAt,
                        refreshToken: signedIn.refreshToken, sessionExpiresAt: signedIn.sessionExpiresAt)
    }

    func refresh(refreshToken: String, installationId: String) async throws -> TokenSet {
        let pair = try await calls.refresh(refreshToken: refreshToken, installationId: installationId)
        let identity = lock.withLock { answer }
        return TokenSet(userId: identity?.userId ?? "", fullName: identity?.fullName ?? "",
                        accessToken: pair.accessToken, accessTokenExpiresAt: pair.accessTokenExpiresAt,
                        refreshToken: pair.refreshToken, sessionExpiresAt: pair.sessionExpiresAt)
    }

    func signOut(accessToken: String) async throws {
        try await calls.logout()
    }
}

/// The kit's session port over the manager that owns the Keychain. Credentials are required every launch: the port has no
/// "resume" call, so a stored session alone never opens a screen.
final class AdminSessionPortLive: AdminSessionPort, @unchecked Sendable {
    private let sessions: SessionManager
    private let store: KeychainSessionStore

    init(sessions: SessionManager, store: KeychainSessionStore) {
        self.sessions = sessions
        self.store = store
    }

    var installationId: String { store.installationId() }

    func signIn(identifier: String, password: String, appVersion: String, captchaToken: String?) async throws {
        _ = try await sessions.signIn(
            identifier: identifier,
            password: password,
            device: Device(installationId: store.installationId(), platform: "IOS",
                           deviceName: nil, appVersion: appVersion),
            captchaToken: captchaToken
        )
    }

    func signOut() async -> Bool {
        await sessions.signOut()
    }
}

/// The TOTP flow. Enrolment hands the secret back once, and the fact that enrolment happened comes from the login answer.
final class AdminAuthFlowLive: AdminAuthFlow, @unchecked Sendable {
    private let calls: AdminAuthCalls
    private let answer: AdminAuthAdapter

    init(calls: AdminAuthCalls, answer: AdminAuthAdapter) {
        self.calls = calls
        self.answer = answer
    }

    var lastMfaEnrolled: Bool { answer.lastMfaEnrolled }

    func enrollTotp() async throws -> String {
        try await calls.enrollTotp()
    }

    func verifyTotp(code: String) async throws {
        try await calls.verifyTotp(code: code)
    }
}

/// APNs answers the device token at the app delegate, so the app has one for exactly that callback.
@MainActor
final class AdminAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { await AdminPushRegistration.shared.received(token: deviceToken) }
    }
}
