import AzmnAPIMobile
import AzmnMessagingKit
import Foundation
import OpenAPIRuntime

/// The chat calls over the generated client.
///
/// One wrapper per operation, the same shape as ClassifiedsCalls: `Problem.guarded` around the call, the declared success
/// case read into the kit's own structs, and `Problem.failure(response)` for anything else so a new status cannot break
/// this file's compilation.
///
/// Sending is text-only in this package. The operation's body is multipart form data with `body`, `clientKey` and
/// `attachments` in that order, and `clientKey` is the retry key the server deduplicates on. Attachments are deferred: the
/// multipart Input cannot be written correctly without the generated Swift in front of me, and a guessed one is worse than
/// a declared gap. The parameter stays on the kit protocol so a later fix package fills it without changing callers.
extension GeneratedGateway: MessagingCalling {
    func conversations(_ tab: MessagingTab) async throws -> [MessagingConversation] {
        try await Problem.guarded {
            let response = try await client.listConversations(.init(query: .init(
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

    func thread(id: String) async throws -> MessagingThread {
        try await Problem.guarded {
            let response = try await client.getConversation(.init(path: .init(conversationId: id)))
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
                    // `blockTarget` is an object-or-null schema. The generated payload has no `.value1`, and naming the
                    // members it does have would be a guess at the generator's output, so read the two fields the
                    // document defines off the payload's own JSON: `type` is SELLER or USER, `id` is that party's uuid.
                    // The payload is Codable, so this needs nothing from the generated declaration but that.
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

    func send(conversationId: String, clientKey: String, body: String) async throws {
        try await Problem.guarded {
            let response = try await client.sendMessage(.init(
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

    func markSeen(conversationId: String, upToMessageId: String?) async throws {
        try await Problem.guarded {
            let response = try await client.markConversationSeen(.init(
                path: .init(conversationId: conversationId),
                body: .json(.init(upToMessageId: upToMessageId))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func unreadCount() async throws -> Int {
        try await Problem.guarded {
            let response = try await client.getUnreadMessages(.init())
            switch response {
            case .ok(let ok):
                return try ok.body.json.unread
            default:
                throw Problem.failure(response)
            }
        }
    }

    /// Opens the conversation behind one of the buyer's orders and hands back its id. The server reuses the conversation
    /// it already has for that order, so pressing the button twice does not open two.
    func openOrderConversation(_ sellerOrderId: UUID) async throws -> String {
        try await Problem.guarded {
            let response = try await client.openOrderConversation(
                .init(path: .init(sellerOrderId: sellerOrderId.uuidString))
            )
            guard case .ok(let ok) = response else { throw Problem.failure(response) }
            return try ok.body.json.conversationId
        }
    }

    /// The same conversation from the store's side: the buyer of one order this store is fulfilling.
    func openStoreOrderConversation(_ sellerOrderId: UUID) async throws -> String {
        try await Problem.guarded {
            let response = try await client.openStoreOrderConversation(
                .init(path: .init(sellerOrderId: sellerOrderId.uuidString))
            )
            guard case .ok(let ok) = response else { throw Problem.failure(response) }
            return try ok.body.json.conversationId
        }
    }
}
