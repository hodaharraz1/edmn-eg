import Combine
import Foundation
import AzmnAPIMobile
import AzmnSessionKit

/// The signed-in state of the app, out of the views: they read it and call it, they decide nothing.
///
/// Errors are codes, not sentences — the sentence is a generated string resource (rule 7).
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var session: AzmnSession?
    @Published private(set) var profile: Components.Schemas.Profile?
    @Published private(set) var busy = false
    @Published private(set) var errorCode: String?
    /// The underlying cause of the last sign-in or sign-up failure, kept only when the app was launched with
    /// `-azmnDiagnostics YES` (the UI tests). A "network" code covers a 5xx, an unreadable reply and a dropped
    /// connection alike; the tests read this to tell them apart. Never shown to a user.
    @Published private(set) var diagnosticReason: String?
    static let diagnostics = UserDefaults.standard.bool(forKey: "azmnDiagnostics")

    private func remember(_ error: Error) {
        guard Self.diagnostics else { return }
        diagnosticReason = String(String(describing: error).prefix(600))
    }
    @Published private(set) var ready = false
    /// The server's configuration. Nil until it arrives, and nil when the read failed: a network blip is not a product
    /// decision, so a missing answer never blocks the app.
    @Published private(set) var config: AppConfigData?

    /// Why the app must not go any further: "update", "maintenance", or nil.
    var blockReason: String? {
        guard let config else { return nil }
        guard isVersionSupported(appVersion, config.minCustomerVersion) else { return "update" }
        return config.maintenance ? "maintenance" : nil
    }

    private let sessions: SessionManager
    let gateway: GeneratedGateway
    private let appVersion: String

    /// The cart is shared by the product page, the cart tab and checkout, so it hangs off the app model.
    let cart: CartStore

    /// The saved products, shared by the product page heart and the wishlist screen for the same reason.
    let wishlist: WishlistStore

    init(sessions: SessionManager, gateway: GeneratedGateway, appVersion: String) {
        self.sessions = sessions
        self.gateway = gateway
        self.appVersion = appVersion
        self.cart = CartStore(gateway: gateway)
        self.wishlist = WishlistStore(gateway: gateway)
        // The cart and the wishlist are their own ObservableObjects, but every view reaches them through this model
        // (`model.cart`), and SwiftUI only redraws a view for the object it observes. Without forwarding, the cart tab
        // and the tab-bar badge never redrew after a load, an add or a quantity change.
        forwarders = [
            cart.objectWillChange.sink { [weak self] _ in MainActor.assumeIsolated { self?.objectWillChange.send() } },
            wishlist.objectWillChange.sink { [weak self] _ in MainActor.assumeIsolated { self?.objectWillChange.send() } },
        ]
    }

    private var forwarders: [AnyCancellable] = []

    /// Read on the first frame, signed in or not: the gate is the server's, not the session's.
    func loadAppConfig() async {
        config = try? await gateway.appConfig(installationId: await sessions.installationId())
    }

    /// First frame: use the stored session when it is still good, then ask the server who this is.
    func restore() async {
        session = try? await sessions.validSession()
        ready = true
        if session != nil { await loadProfile() }
    }

    func signIn(identifier: String, password: String) async {
        busy = true
        errorCode = nil
        do {
            let device = Device(
                installationId: await sessions.installationId(),
                platform: "IOS",
                deviceName: nil,
                appVersion: appVersion
            )
            session = try await sessions.signIn(
                identifier: identifier.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password,
                device: device
            )
            await loadProfile()
        } catch let failure as AuthFailure {
            remember(failure)
            switch failure {
            case .refused(let code):
                errorCode = code ?? "unauthenticated"
            case .transient:
                errorCode = "network"
            }
        } catch {
            remember(error)
            errorCode = "network"
        }
        busy = false
    }

    /// Create the account. The server answers with a session, so the app is signed in on the frame the registration
    /// succeeds, as in Flutter; the profile is then fetched so the screen shows the server's name.
    func register(fullName: String, email: String, phone: String, password: String, marketingConsent: Bool) async {
        busy = true
        errorCode = nil
        do {
            session = try await sessions.register(
                fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                phone: phone.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password,
                marketingConsent: marketingConsent,
                device: await device()
            )
            await loadProfile()
        } catch {
            remember(error)
            errorCode = Self.code(error)
        }
        busy = false
    }

    /// The small auth calls return the problem code, or nil when it worked. A screen holds a code, never a sentence.
    func requestPasswordReset(identifier: String) async -> String? {
        await attempt { try await self.gateway.forgotPassword(identifier: identifier.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    func resetPassword(token: String, newPassword: String) async -> String? {
        await attempt { try await self.gateway.resetPassword(token: token.trimmingCharacters(in: .whitespacesAndNewlines), newPassword: newPassword) }
    }

    func sendVerification(channel: String) async -> String? {
        await attempt { try await self.gateway.sendVerification(channel: channel) }
    }

    func confirmVerification(channel: String, code: String) async -> String? {
        await attempt {
            self.profile = try await self.gateway.confirmVerification(
                channel: channel,
                code: code.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
    }

    /// Saves the name, and the marketing choice when the screen passes one. Answers the problem code, or nil when the
    /// server took it and `profile` now holds the server's copy.
    func updateMe(fullName: String, marketingOptIn: Bool? = nil) async -> String? {
        await attempt {
            self.profile = try await self.gateway.updateMe(
                fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
                marketingOptIn: marketingOptIn
            )
        }
    }

    private func attempt(_ block: () async throws -> Void) async -> String? {
        busy = true
        errorCode = nil
        defer { busy = false }
        do {
            try await block()
            return nil
        } catch {
            let code = Self.code(error)
            errorCode = code
            return code
        }
    }

    private func device() async -> Device {
        Device(installationId: await sessions.installationId(), platform: "IOS", deviceName: nil, appVersion: appVersion)
    }

    func installationId() async -> String { await sessions.installationId() }

    private static func code(_ error: Error) -> String {
        guard let failure = error as? AuthFailure else { return "network" }
        return problemCode(failure)
    }

    nonisolated static func problemCode(_ failure: AuthFailure) -> String {
        switch failure {
        case .refused(let code): return code ?? "unauthenticated"
        case .transient: return "network"
        }
    }

    func signOut() async {
        // PUSH-UNREG-01: before the session goes, because the delete needs the token the account registered with. A
        // device nobody is signed in on used to keep receiving the previous account's notifications.
        await PushRegistrationService.shared.unregisterLast(gateway: gateway)
        cart.reset()
        wishlist.reset()
        // FIX-SPEED-01: the catalog cache is per account; signing out must not leave the last one's reads behind.
        CatalogCache.shared.clear()
        await sessions.signOut()
        session = nil
        profile = nil
        errorCode = nil
    }

    /// The category a `/category/{slug}` link names, from the catalog the app already reads (cached for the same minute
    /// as the other catalog reads). Nil when the server has no category with that slug: the link then opens nothing
    /// instead of a product list filtered by nothing (LINK-CATEGORY-01).
    func category(slug: String) async -> CategoryData? {
        let key = "catalog:categories"
        if let cached: [CategoryData] = CatalogCache.shared.value(key), CatalogCache.shared.isFresh(key) {
            return Self.findCategory(cached, slug: slug)
        }
        guard let list = try? await gateway.categories() else { return nil }
        CatalogCache.shared.store(list, for: key)
        return Self.findCategory(list, slug: slug)
    }

    private static func findCategory(_ list: [CategoryData], slug: String) -> CategoryData? {
        for category in list {
            if category.slug == slug { return category }
            if let child = findCategory(category.children, slug: slug) { return child }
        }
        return nil
    }

    private func loadProfile() async {
        do {
            profile = try await gateway.me()
            // A session that reads its profile can read its wishlist: one place, so no screen has to ask.
            await wishlist.refresh()
        } catch let failure as AuthFailure {
            // A refused /me means the token is no longer good: drop the session instead of showing a stale name.
            if case .refused(let code) = failure, code == "unauthenticated" {
                await sessions.signOut()
                session = nil
            }
            profile = nil
        } catch {
            profile = nil
        }
    }
}
