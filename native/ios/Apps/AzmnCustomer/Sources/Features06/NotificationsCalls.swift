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
                        id: item.id,
                        title: item.title,
                        body: item.body,
                        createdAt: item.createdAt,
                        read: item.read,
                        link: Self.notificationLink(kind: item.target?.kind.rawValue, id: item.target?.id)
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

    func registerDevice(token: String, platform: String, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.saveMyPushToken(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    token: token,
                    provider: .init(rawValue: platform) ?? .init(rawValue: "APNS")!
                ))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    /// The delete takes no body: the server removes the token it holds for this installation, so the token argument is
    /// carried for symmetry with [registerDevice] and is not sent.
    func unregisterDevice(token: String, idempotencyKey: String) async throws {
        _ = token
        try await Problem.guarded {
            let response = try await client.deleteMyPushToken(.init(headers: .init(Idempotency_hyphen_Key: idempotencyKey)))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    /// The same kind table the Flutter app uses, with the paths the app's deep links already understand. A kind this
    /// build has no screen for opens nothing rather than guessing.
    private static func notificationLink(kind: String?, id: String?) -> String? {
        switch kind {
        case "ORDER": return id.map { "/account/orders/\($0)" }
        case "PAYMENT": return id.map { "/payments/\($0)" }
        case "DEAL": return id.map { "/deals/\($0)" }
        case "RETURN": return id.map { "/returns/\($0)" }
        case "STORE_RETURN": return id.map { "/seller/returns/\($0)" }
        case "DISPUTE": return id.map { "/disputes/\($0)" }
        case "TICKET": return id.map { "/support/\($0)" }
        case "CONVERSATION": return id.map { "/messages/\($0)" }
        case "STORE_CONVERSATION": return id.map { "/seller/messages/\($0)" }
        case "STORE_ORDER": return id.map { "/seller/orders/\($0)" }
        case "STORE_PRODUCT": return id.map { "/seller/products/\($0)/edit" }
        case "WALLET": return "/wallet"
        case "IDENTITY": return "/account/identity"
        case "RECEIVING_ACCOUNTS": return "/wallet/accounts"
        case "ORDERS": return "/orders"
        case "DEALS": return "/deals"
        case "STORE": return "/seller"
        default: return nil
        }
    }
}
