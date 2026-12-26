import UIKit
import UserNotifications

/// Where APNs hands the device token to the app, and where a tapped notice becomes a route.
///
/// The token has exactly one delivery path: `didRegisterForRemoteNotificationsWithDeviceToken`. Without this delegate the
/// app asks for a token and throws it away, which is why push was off on the customer app until now. The service keeps the
/// server call ([PushRegistrationService.received(token:)]); this file only forwards.
///
/// A notice tapped while the app is closed or in the background arrives as a response, not as an app link, so the payload's
/// `link` is passed to the shell hook the app already uses for app links. Nothing here builds a route.
@MainActor
final class AzmnCustomerAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Set before the first notice can arrive: a delegate attached later misses the tap that launched the app.
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { await PushRegistrationService.shared.received(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        PushRegistrationService.shared.registrationFailed()
    }

    /// A notice while the app is open: show it as a banner, the way Flutter's foreground handler did.
    /// `nonisolated` + async: the notification centre calls its delegate off the main actor, so a main-actor method could
    /// not satisfy the protocol under Swift 6 (strict concurrency); nothing here touches main-actor state.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// A tapped notice: open the destination the server put in the payload. The link is read here and only the string
    /// crosses to the main actor, where the shell hook lives.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let link = Self.link(in: response.notification.request.content.userInfo)
        await MainActor.run { ShellHooks.shared.open(link: link) }
    }

    /// The server's payload carries the same path an app link carries. The first key that exists wins, and a payload with
    /// none of them opens nothing rather than guessing.
    nonisolated static func link(in userInfo: [AnyHashable: Any]) -> String? {
        for key in ["link", "url", "path"] {
            if let value = userInfo[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }
}
