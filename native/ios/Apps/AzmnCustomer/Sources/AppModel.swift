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
    @Published private(set) var ready = false

    private let sessions: SessionManager
    private let gateway: GeneratedGateway
    private let appVersion: String

    init(sessions: SessionManager, gateway: GeneratedGateway, appVersion: String) {
        self.sessions = sessions
        self.gateway = gateway
        self.appVersion = appVersion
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
            switch failure {
            case .refused(let code):
                errorCode = code ?? "unauthenticated"
            case .transient:
                errorCode = "network"
            }
        } catch {
            errorCode = "network"
        }
        busy = false
    }

    func signOut() async {
        await sessions.signOut()
        session = nil
        profile = nil
        errorCode = nil
    }

    private func loadProfile() async {
        do {
            profile = try await gateway.me()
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
