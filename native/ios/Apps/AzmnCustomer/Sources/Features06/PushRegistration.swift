import AzmnCore
import AzmnNotificationsKit
import UIKit
import UserNotifications

/// Push registration on iOS.
///
/// The permission request and the token hand-off live in one place, because both have to happen in this order: ask, then
/// register with APNs, then send the token to the server. The token itself arrives at the app's delegate, so
/// [PushRegistrationService.received(token:)] is the entry point the app's `didRegisterForRemoteNotificationsWithDeviceToken`
/// calls; the app entry point belongs to the shell, so that one line is declared in the package meta as the remaining seam.
///
/// A build with no push entitlement is not an error: the service reports `.notRegistered` and the centre shows the notice.
@MainActor
final class PushRegistrationService {
    static let shared = PushRegistrationService()

    private var lastPermission: PushPermission = .unknown
    private var lastRegistration: PushRegistration = .notRegistered

    /// The gateway the app built at launch. The delegate has no environment to read it from, so the app hands it over
    /// once in `AzmnCustomerApp.init`, before the first token can arrive.
    private var attachedGateway: NotificationsCalling?

    func attach(gateway: NotificationsCalling) {
        attachedGateway = gateway
    }

    /// One key per device token: a retried registration must not ride under another installation's key.
    private var intents: [String: IdempotencyIntent] = [:]

    /// The token the server holds for this installation, so sign-out can delete exactly that one (PUSH-UNREG-01).
    private var registeredToken: String?

    private func intent(_ token: String) -> IdempotencyIntent {
        if let existing = intents[token] { return existing }
        let made = IdempotencyIntent()
        intents[token] = made
        return made
    }

    private init() {}

    /// What the app already knows, without asking anything.
    func state(_ apply: (PushPermission, PushRegistration) -> Void) async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        lastPermission = switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: .granted
        case .denied: .denied
        default: .unknown
        }
        apply(lastPermission, lastRegistration)
    }

    /// Ask for permission, then ask APNs for a token. Returns what the screen should say.
    func register(gateway: NotificationsCalling) async -> (permission: PushPermission, registration: PushRegistration) {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        lastPermission = granted ? .granted : .denied
        guard granted else {
            lastRegistration = .notRegistered
            return (lastPermission, lastRegistration)
        }
        UIApplication.shared.registerForRemoteNotifications()
        // The token arrives asynchronously at the delegate and is handed to `received(token:)`; until then the screen says
        // "not registered yet", which is true.
        _ = gateway
        lastRegistration = lastRegistration == .failed ? .failed : .notRegistered
        return (lastPermission, lastRegistration)
    }

    /// Called from the app delegate once APNs hands over the device token. The gateway is the one the app attached; a
    /// build where nothing was attached sends nothing rather than failing.
    func received(token: Data) async {
        guard let attachedGateway else { return }
        await received(token: token, gateway: attachedGateway)
    }

    /// APNs refused the registration: the app says so instead of waiting for a token that will not come.
    func registrationFailed() {
        lastRegistration = .failed
    }

    /// Sends the token to the server for this installation.
    func received(token: Data, gateway: NotificationsCalling) async {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        let intent = intent("register:" + hex)
        do {
            try await gateway.registerDevice(token: hex, platform: "APNS", idempotencyKey: intent.key)
            intent.onSuccess()
            registeredToken = hex
            lastRegistration = .registered
        } catch {
            intent.onFailure(code: Problem.code(error))
            lastRegistration = .failed
        }
    }

    /// PUSH-REG-01: a device that already granted notifications asks APNs for the token again. Without this the token
    /// only ever went up when the buyer opened the notifications screen, so a phone that never opened it received
    /// nothing, and a token the server lost was never re-sent.
    func refreshRegistration() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        lastPermission = switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: .granted
        case .denied: .denied
        default: .unknown
        }
        guard lastPermission == .granted else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Sign-out: delete the token this installation registered, while the session that owns it is still valid.
    func unregisterLast(gateway: NotificationsCalling) async {
        guard let token = registeredToken else { return }
        registeredToken = nil
        await unregister(gateway: gateway, token: token)
    }

    /// Called when the app is signed out, so the server stops sending to a device nobody is signed in on.
    func unregister(gateway: NotificationsCalling, token: String) async {
        let intent = intent("unregister:" + token)
        do {
            try await gateway.unregisterDevice(token: token, idempotencyKey: intent.key)
            intent.onSuccess()
        } catch {
            intent.onFailure(code: Problem.code(error))
        }
        lastRegistration = .notRegistered
    }
}
