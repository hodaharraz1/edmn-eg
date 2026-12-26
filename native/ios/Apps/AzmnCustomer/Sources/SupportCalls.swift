import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

// MARK: - The shapes the support screens draw

struct SupportTicketRowData: Identifiable, Sendable {
    let id: String
    let number: String
    let type: String
    let subject: String
    let status: String
}

struct SupportMessageData: Identifiable, Sendable {
    let id: String
    let body: String
    let fromStaff: Bool
    let mine: Bool
    let createdAt: Date
}

struct SupportTicketData: Sendable {
    let id: String
    let number: String
    let type: String
    let subject: String
    let status: String
    let createdAt: Date
    let allowedActions: [String]
    let messages: [SupportMessageData]
}

// MARK: - The calls

extension GeneratedGateway {
    func supportTickets() async throws -> [SupportTicketRowData] {
        try await Problem.guarded {
            let response = try await client.listSupportTickets(.init())
            if case .ok(let ok) = response {
                guard case .json(let payload) = ok.body else { throw Problem.failure(response) }
                return payload.items.map {
                    SupportTicketRowData(
                        id: $0.id,
                        number: $0.number,
                        type: $0._type,
                        subject: $0.subject,
                        status: $0.status
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func supportTicket(_ ticketId: UUID) async throws -> SupportTicketData {
        try await Problem.guarded {
            let response = try await client.getSupportTicket(.init(path: .init(ticketId: ticketId.uuidString)))
            if case .ok(let ok) = response {
                let ticket = try ok.body.json
                return SupportTicketData(
                    id: ticket.id,
                    number: ticket.number,
                    type: ticket._type,
                    subject: ticket.subject,
                    status: ticket.status,
                    createdAt: ticket.createdAt,
                    allowedActions: ticket.allowedActions.map { $0.rawValue },
                    messages: ticket.messages.map {
                        SupportMessageData(
                            id: $0.id,
                            body: $0.body,
                            fromStaff: $0.fromStaff,
                            mine: $0.mine,
                            createdAt: $0.createdAt
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    /// A ticket is opened as a multipart body on the server; the attachment field stays empty because the picker is not
    /// in this package, and a ticket without a screenshot is still a complete ticket.
    func openSupportTicket(type: String, subject: String, body: String, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.openSupportTicket(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm([
                    ._type(.init(payload: .init(body: HTTPBody(type)))),
                    .subject(.init(payload: .init(body: HTTPBody(subject)))),
                    .body(.init(payload: .init(body: HTTPBody(body)))),
                ])
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func replySupportTicket(_ ticketId: UUID, body: String, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.replySupportTicket(.init(
                path: .init(ticketId: ticketId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm([
                    .body(.init(payload: .init(body: HTTPBody(body))))
                ])
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }
}
