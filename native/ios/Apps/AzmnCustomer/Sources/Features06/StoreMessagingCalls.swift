import AzmnAPIMobile
import AzmnMessagingKit
import Foundation
import OpenAPIRuntime

/// The store's side of the same chat, over the generated client.
///
/// `GeneratedGateway` already conforms to `MessagingCalling` for the buyer, and a type can conform once, so the store's
/// operations are plain methods on the gateway and `StoreMessaging` is the small adapter that gives the screens the same
/// `MessagingCalling` surface over them. The screens never see a generated type.
///
/// The five operations carry the `Messaging` tag in the document, so they live on the same generated client as the buyer's
/// calls; only the paths and the operation names differ (`listStoreConversations`, `getStoreConversation`,
/// `sendStoreMessage`, `markStoreConversationSeen`, `getStoreUnreadMessages`).
extension GeneratedGateway {
    func storeConversations(_ tab: MessagingTab) async throws -> [MessagingConversation] {
        try await Problem.guarded {
            let response = try await client.listStoreConversations(.init(query: .init(
                filter: .init(rawValue: tab.rawValue)
            )))
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return body.items.map { item in
                    MessagingConversation(
                        id: item.id,
                        title: item.title,
                        otherParty: item.otherParty,
                        preview: item.preview,
                        lastMessageAt: item.lastMessageAt,
                        unread: item.unread
                    )
                }
            default:
                throw Problem.failure(response)
            }
        }
    }

    func storeThread(id: String) async throws -> MessagingThread {
        try await Problem.guarded {
            let response = try await client.getStoreConversation(.init(path: .init(conversationId: id)))
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return MessagingThread(
                    id: body.id,
                    title: body.title,
                    messages: body.messages.map { message in
                        MessagingMessage(
                            id: message.id,
                            body: message.body,
                            mine: message.mine,
                            hidden: message.hidden,
                            createdAt: message.createdAt,
                            attachments: message.attachments.map { $0.fileId }
                        )
                    },
                    canWrite: body.canWrite,
                    readOnlyReason: body.readOnlyReason,
                    // Same reading as the buyer's thread: `blockTarget` is object-or-null, and the two fields it carries
                    // are the document's, not a guess at the generated declaration.
                    blockTarget: { () -> MessagingBlockTarget? in
                        guard let payload = body.blockTarget,
                              let data = try? JSONEncoder().encode(payload),
                              let object = try? JSONSerialization.jsonObject(with: data),
                              let wire = object as? [String: Any],
                              let type = wire["type"] as? String,
                              let id = wire["id"] as? String
                        else { return nil }
                        return MessagingBlockTarget(type: type.uppercased(), id: id)
                    }()
                )
            default:
                throw Problem.failure(response)
            }
        }
    }

    func storeSend(conversationId: String, clientKey: String, body: String) async throws {
        try await Problem.guarded {
            let response = try await client.sendStoreMessage(.init(
                path: .init(conversationId: conversationId),
                body: .multipartForm([
                    .clientKey(.init(payload: .init(body: HTTPBody(clientKey)))),
                    .body(.init(payload: .init(body: HTTPBody(body)))),
                ])
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func storeMarkSeen(conversationId: String, upToMessageId: String?) async throws {
        try await Problem.guarded {
            let response = try await client.markStoreConversationSeen(.init(
                path: .init(conversationId: conversationId),
                body: .json(.init(upToMessageId: upToMessageId))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func storeUnreadCount() async throws -> Int {
        try await Problem.guarded {
            let response = try await client.getStoreUnreadMessages(.init())
            switch response {
            case .ok(let ok):
                return try ok.body.json.unread
            default:
                throw Problem.failure(response)
            }
        }
    }
}

/// The store's `MessagingCalling`: the same surface the buyer's screens already use, over the store's operations.
struct StoreMessaging: MessagingCalling {
    let gateway: GeneratedGateway

    func conversations(_ tab: MessagingTab) async throws -> [MessagingConversation] {
        try await gateway.storeConversations(tab)
    }

    func thread(id: String) async throws -> MessagingThread {
        try await gateway.storeThread(id: id)
    }

    func send(conversationId: String, clientKey: String, body: String) async throws {
        try await gateway.storeSend(conversationId: conversationId, clientKey: clientKey, body: body)
    }

    func markSeen(conversationId: String, upToMessageId: String?) async throws {
        try await gateway.storeMarkSeen(conversationId: conversationId, upToMessageId: upToMessageId)
    }

    func unreadCount() async throws -> Int {
        try await gateway.storeUnreadCount()
    }
}
