import Foundation

/// One notification in the centre. `link` is the server's path (an order, a deal, a listing); the app turns it into a
/// route, so the kit never learns a route name.
public struct AppNotification: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let body: String
    public let createdAt: Date?
    public let read: Bool
    public let link: String?

    public init(id: String, title: String, body: String, createdAt: Date?, read: Bool, link: String?) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.read = read
        self.link = link
    }
}

/// The push permission as the app knows it. `denied` is not an error: the user said no, and the screen offers Settings.
public enum PushPermission: String, Sendable {
    case unknown
    case granted
    case denied
}

/// What a registration attempt did, so the settings screen can say something true.
public enum PushRegistration: String, Sendable {
    case notRegistered
    case registered
    case failed
}

/// The call surface the app implements for the notification centre and for push registration.
public protocol NotificationsCalling: Sendable {
    func notifications() async throws -> [AppNotification]
    func markRead(id: String) async throws
    func markAllRead() async throws
    /// Hands the device token to the server for this installation. Called once per launch when the token changes. The
    /// `Idempotency-Key` belongs to the token, so a retry after a dropped response is the same request.
    func registerDevice(token: String, platform: String, idempotencyKey: String) async throws
    func unregisterDevice(token: String, idempotencyKey: String) async throws
}
