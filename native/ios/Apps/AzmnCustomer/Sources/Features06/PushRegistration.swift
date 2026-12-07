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

    /// Called from the app delegate once APNs hands over the device token. Sends it to the server for this installation.
    func received(token: Data, gateway: NotificationsCalling) async {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        do {
            try await gateway.registerDevice(token: hex, platform: "APNS")
            lastRegistration = .registered
        } catch {
            lastRegistration = .failed
        }
    }

    /// Called when the app is signed out, so the server stops sending to a device nobody is signed in on.
    func unregister(gateway: NotificationsCalling, token: String) async {
        try? await gateway.unregisterDevice(token: token)
        lastRegistration = .notRegistered
    }
}
