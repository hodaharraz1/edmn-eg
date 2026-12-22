import Foundation
import Observation

/// signedOut -> (password) -> needsMfa -> (TOTP) -> ready. Every admin call is refused by the server before `ready`.
public enum AdminPhase: Sendable, Equatable { case signedOut, needsMfa, ready }

/// The screens the app can show. A stack, not a graph: every screen has one back destination.
public enum AdminRoute: Equatable, Sendable, Hashable {
    case home
    case dashboard
    case monitor(String)
    case detail(kind: String, id: String)
    case safety
    /// SAFE-DEALS: the release queue and the deal reports.
    case dealReleaseQueue
    case dealReports
    /// SAFE-DEALS: the six settings, read and changed with a written reason.
    case safeDealsSettings
    case revokeSessions
    case sessions
    case classifieds
}

/**
 The app's state: who is signed in, how far the MFA gate got, and where the user is.

 The twin of the Android `AdminModel`, with the same rules: credentials at every launch (the Flutter app starts at
 signedOut and so does this one), a refusal from the server sends the user back through the gate, and a step-up code is
 asked for once per sensitive action and the action is retried after it is accepted.

 Main actor isolated, like the customer app's `AppModel`: the screens read and write this state from their bodies, and
 SwiftUI's `View` is main-actor, so the isolation is the same one the views already have. Without it the model is a
 non-Sendable class handed to nonisolated `async` methods from every `Task { await model... }`, which Swift 6 refuses.
 */
@Observable
@MainActor
public final class AdminModel {
    public private(set) var phase: AdminPhase = .signedOut
    public private(set) var profile: AdminProfile?
    public private(set) var busy = false
    public private(set) var failure: AdminFailure?
    public private(set) var totpSecret: String?
    public private(set) var mfaEnrolled = true
    public private(set) var route: AdminRoute = .home

    /// The legal screen sits above the phase switch rather than on the route stack: its endpoint is public, so it opens
    /// from the sign-in screen before anyone is signed in, and from Home once they are.
    public private(set) var legalVisible = false

    private let session: AdminSessionPort
    /// The data half, exposed because every screen loads its own content: the model owns who is signed in and where
    /// they are, and never holds a screen's rows.
    public let gateway: AdminGateway
    private let auth: AdminAuthFlow
    private let appVersion: String
    /// The public app config the gate reads. Nil in a test that does not care about it.
    private let configSource: AdminConfigSource?
    private var back: [AdminRoute] = []

    /// The keys the write calls keep, one per intent. See `AdminIdempotency`.
    private(set) var idempotency = AdminIdempotency()

    /// The challenge page for a login captcha (SEC-194), resolved once from the API origin the app talks to.
    public let captchaPageURL: URL?

    public init(session: AdminSessionPort, gateway: AdminGateway, auth: AdminAuthFlow, appVersion: String,
                configSource: AdminConfigSource? = nil, apiBase: String = "") {
        self.session = session
        self.gateway = gateway
        self.auth = auth
        self.appVersion = appVersion
        self.configSource = configSource
        self.captchaPageURL = apiBase.isEmpty ? nil : AdminCaptcha.pageURL(apiBase: apiBase)
    }

    /// The server-driven config for this launch; nil until it arrives, and a failure leaves it as it was.
    public private(set) var appConfig: AdminAppConfig?

    /// What the root shows instead of the app: maintenance first, then a build the server no longer accepts.
    public var block: AdminBlock { adminBlock(config: appConfig, currentVersion: appVersion) }

    /**
     Reads the public app config once per launch. A failure keeps the last answer, so a retry that cannot reach the
     server never lifts a block that is already showing.
     */
    public func loadAppConfig() async {
        guard let configSource, let config = await configSource.load() else { return }
        appConfig = config
    }

    /**
     Runs a write with the key its intent already holds.

     Every screen sends its writes through here, so no call site mints a key of its own: a retry after a network failure
     replays with the same key, and a success or a `conflict`/`invalid_state` retires it for the next intent.
     */
    public func write<T>(_ intent: String, _ call: (String) async throws -> T) async throws -> T {
        let key = idempotency.key(for: intent)
        do {
            let value = try await call(key)
            idempotency.settle(intent)
            return value
        } catch let refusal as AdminFailure {
            idempotency.settle(intent, failure: refusal)
            throw refusal
        }
    }

    public func push(_ next: AdminRoute) {
        back.append(route)
        route = next
    }

    /// Returns false when there is nothing to go back to (the caller then lets the system handle Back).
    @discardableResult
    public func pop() -> Bool {
        guard let previous = back.popLast() else { return false }
        route = previous
        return true
    }

    public var canRevokeOtherAccounts: Bool {
        let permissions = profile?.permissions ?? []
        return permissions.contains("customers.manage") || permissions.contains("roles.manage")
    }

    public func clearFailure() { failure = nil }

    public func showLegal() { legalVisible = true }

    public func hideLegal() { legalVisible = false }

    /// [captchaToken] is set only by the retry that follows a `captchaRequired` refusal (SEC-194).
    public func signIn(identifier: String, password: String, captchaToken: String? = nil) async {
        busy = true
        failure = nil
        defer { busy = false }
        do {
            try await session.signIn(identifier: identifier.trimmingCharacters(in: .whitespacesAndNewlines),
                                     password: password,
                                     appVersion: appVersion,
                                     captchaToken: captchaToken)
            mfaEnrolled = auth.lastMfaEnrolled
            totpSecret = nil
            phase = .needsMfa
            if !mfaEnrolled { await enroll() }
        } catch let refusal as AdminFailure {
            failure = refusal
        } catch {
            failure = AdminFailure(nil, message: String(describing: error))
        }
    }

    private func enroll() async {
        do {
            totpSecret = try await auth.enrollTotp()
        } catch let refusal as AdminFailure {
            failure = refusal
        } catch {
            failure = AdminFailure(nil, message: String(describing: error))
        }
    }

    public func verify(code: String) async {
        busy = true
        failure = nil
        defer { busy = false }
        do {
            try await auth.verifyTotp(code: code.trimmingCharacters(in: .whitespacesAndNewlines))
            profile = try await gateway.me()
            phase = .ready
            // NPAR-TOTPSECRET-01: the enrolment secret is only needed until the code is confirmed; keep it out of
            // memory for the rest of the session (the Flutter admin app drops it the same way).
            totpSecret = nil
        } catch let refusal as AdminFailure {
            failure = refusal
        } catch {
            failure = AdminFailure(nil, message: String(describing: error))
        }
    }

    public func signOut() async {
        let confirmed = await session.signOut()
        phase = .signedOut
        profile = nil
        totpSecret = nil
        // FIX-SIGNOUT-01: the device is signed out either way, but a logout the server never confirmed leaves a live
        // session behind, so the sign-in screen says so instead of showing nothing.
        failure = confirmed ? nil : AdminFailure("network")
        back = []
        route = .home
    }

    /// NPAR-STEPUP-01: a write was refused with `step_up_required`. The app asks for a fresh code; once the server
    /// accepts it the flag clears and the caller repeats the same write (every write here carries an idempotency key).
    public private(set) var stepUpRequired = false

    /// The operator closed the prompt without a code.
    public func dismissStepUp() {
        stepUpRequired = false
    }

    /// A fresh 2FA prompt for a sensitive action. True when the server accepted the code.
    public func stepUp(code: String) async -> Bool {
        do {
            try await gateway.stepUp(code: code.trimmingCharacters(in: .whitespacesAndNewlines))
            stepUpRequired = false
            failure = nil
            return true
        } catch let refusal as AdminFailure {
            failure = refusal
            return false
        } catch {
            failure = AdminFailure(nil, message: String(describing: error))
            return false
        }
    }

    /// A refusal seen by a screen: `mfa_required` sends the user back through the gate, `unauthenticated` ends the session.
    public func onRefusal(_ refusal: AdminFailure) {
        switch refusal.code {
        case "mfa_required":
            phase = .needsMfa
        case "step_up_required":
            // NPAR-STEPUP-01: the iOS admin had no prompt at all, so a sensitive write refused for a fresh code was
            // simply lost. The prompt is raised here and the write can be repeated after it is accepted.
            stepUpRequired = true
        case "unauthenticated":
            phase = .signedOut
            profile = nil
            back = []
            route = .home
        default:
            break
        }
        failure = refusal
    }
}
