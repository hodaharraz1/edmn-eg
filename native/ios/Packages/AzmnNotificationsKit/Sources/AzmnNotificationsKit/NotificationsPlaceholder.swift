import Foundation

/// Where the notifications package starts. The notification centre, push registration and the deep-link router land with
/// NATIVE-06C; the type exists so the package compiles and the app can link it.
public enum NotificationsFeature {
    public static let featureID = "notifications"
}
