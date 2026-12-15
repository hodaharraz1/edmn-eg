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
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    /// A tapped notice: open the destination the server put in the payload.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        ShellHooks.shared.open(link: Self.link(in: userInfo))
        completionHandler()
    }

    /// The server's payload carries the same path an app link carries. The first key that exists wins, and a payload with
    /// none of them opens nothing rather than guessing.
    static func link(in userInfo: [AnyHashable: Any]) -> String? {
        for key in ["link", "url", "path"] {
            if let value = userInfo[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }
}
