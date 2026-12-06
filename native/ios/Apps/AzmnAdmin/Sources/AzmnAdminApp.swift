import AzmnCore
import AzmnSessionKit
import SwiftUI

@main
struct AzmnAdminApp: App {
    // The pinned session is built once and kept: NATIVE-09's login screen gives it the generated admin client, and the
    // pins must be impossible to forget at that point.
    private let session: URLSession
    private let sessions: SessionManager

    init() {
        session = CertificatePinning.session(pins: CertificatePinning.configuredPins)
        let store = KeychainSessionStore(service: "com.edmneg.azmn.admin.session")
        // No gateway yet: the admin login (password + TOTP) arrives with NATIVE-09, and a gateway with no server call
        // would be a stub pretending to work.
        sessions = SessionManager(store: store, gateway: UnavailableAdminGateway())
    }

    var body: some Scene {
        WindowGroup { AzmnRootView() }
    }
}

/// Phase 0.1/0.2 has no admin screen: the app launches into the brand background. The pinned session and the session
/// store exist already so the first admin screen cannot be written without them.
struct AzmnRootView: View {
    var body: some View {
        AzmnColors.background.ignoresSafeArea()
    }
}

/// Every admin call fails closed until the login screen is wired: no token, no request.
struct UnavailableAdminGateway: AuthGateway {
    func signIn(identifier: String, password: String, device: Device) async throws -> TokenSet {
        throw AuthFailure.transient(reason: "admin login lands in NATIVE-09")
    }

    func refresh(refreshToken: String, installationId: String) async throws -> TokenSet {
        throw AuthFailure.transient(reason: "admin login lands in NATIVE-09")
    }

    func signOut(accessToken: String) async throws {}
}
