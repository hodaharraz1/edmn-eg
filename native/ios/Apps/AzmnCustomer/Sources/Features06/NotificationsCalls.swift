import AzmnAPIMobile
import AzmnNotificationsKit
import Foundation
import OpenAPIRuntime

/// The notification centre and push registration, over the generated client.
///
/// One wrapper per operation, the same shape as the other two call files: `Problem.guarded` around the call, the declared
/// success case read into the kit's own structs, `Problem.failure(response)` for anything else.
///
/// The server sends a notification's destination as a `target` (a kind and an id), not as a path, so the path is built
/// here from the same shapes the app's deep links understand. A kind this file does not know opens nothing rather than
/// guessing a route.
extension GeneratedGateway: NotificationsCalling {
    func notifications() async throws -> [AppNotification] {
        try await Problem.guarded {
            let response = try await client.listNotifications(.init(query: .init(limit: 50)))
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return body.items.map { item in
                    AppNotification(
                        id: item.id.uuidString,
                        title: item.title,
                        body: item.body,
                        createdAt: item.createdAt,
                        read: item.read,
                        link: Self.notificationLink(kind: item.target?.kind.rawValue, id: item.target?.id?.uuidString)
                    )
                }
            default:
                throw Problem.failure(response)
            }
        }
    }

    func markRead(id: String) async throws {
        try await Problem.guarded {
            let response = try await client.markNotificationsRead(.init(body: .json(.init(ids: [id]))))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    /// The endpoint takes ids, so "mark all" is the unread ids the list currently holds: no request without ids.
    func markAllRead() async throws {
        let unread = try await notifications().filter { !$0.read }.map(\.id)
        guard !unread.isEmpty else { return }
        try await Problem.guarded {
            let response = try await client.markNotificationsRead(.init(body: .json(.init(ids: unread))))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func registerDevice(token: String, platform: String) async throws {
        try await Problem.guarded {
            let response = try await client.saveMyPushToken(.init(body: .json(.init(
                token: token,
                provider: .init(rawValue: platform) ?? .init(rawValue: "APNS")!
            ))))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    /// The delete takes no body: the server removes the token it holds for this installation, so the token argument is
    /// carried for symmetry with [registerDevice] and is not sent.
    func unregisterDevice(token: String) async throws {
        _ = token
        try await Problem.guarded {
            let response = try await client.deleteMyPushToken(.init())
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    private static func notificationLink(kind: String?, id: String?) -> String? {
        guard let kind, let id else { return nil }
        switch kind {
        case "ORDER": return "/account/orders/\(id)"
        case "DEAL": return "/deals/\(id)"
        case "CONVERSATION": return "/messages/\(id)"
        case "LISTING": return "/classifieds/listing/\(id)"
        default: return nil
        }
    }
}
