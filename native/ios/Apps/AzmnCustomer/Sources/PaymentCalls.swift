import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

// MARK: - The shapes the payment screen draws

/// One line of a destination's details: the server's own key, kept with its value so the screen prints what the server
/// sent instead of a translation of it.
struct PaymentDetailRow: Identifiable, Sendable {
    let key: String
    let value: String
    var id: String { key }
}

/// One account the buyer may transfer to.
struct PaymentDestinationData: Identifiable, Sendable {
    let label: String
    let details: [PaymentDetailRow]
    let instructionsAr: String?
    let isTest: Bool
    var id: String { label }
}

/// One receipt already sent, and where its review stands.
struct PaymentSubmissionData: Identifiable, Sendable {
    let id: UUID
    let status: String
    let claimedAmountPiastres: Int
    let submittedAt: Date?
    let reviewReasonAr: String?
}

/// The payment as the buyer's screen draws it. `canSubmitProof` is the server's own word on whether a receipt may be
/// uploaded now; a payment that is already confirmed, or one whose receipt is under review, says no.
struct PaymentData: Identifiable, Sendable {
    let id: UUID
    let status: String
    let amountDuePiastres: Int
    let dueAt: Date?
    let isTest: Bool
    let destinations: [PaymentDestinationData]
    let submissions: [PaymentSubmissionData]
    let lastRejectionReasonAr: String?
    let canSubmitProof: Bool
    let orderNumber: String?
}

/// The order card's view of the same payment: enough to say what is due and to open the payment screen.
struct PaymentSummaryData: Sendable {
    let id: UUID
    let status: String
    let amountDuePiastres: Int
    let dueAt: Date?
    let isTest: Bool
    let canSubmitProof: Bool
}

extension GeneratedGateway {
    /// One payment, with the destinations the server hands out and the receipts already reviewed.
    ///
    /// The body is mapped here rather than in a helper that names its type: an inline response schema has no
    /// `Components.Schemas` name, only the generated `Operations.getPayment.Output.Ok.Body.JsonPayload`.
    func payment(_ paymentId: UUID) async throws -> PaymentData {
        try await Problem.guarded {
            let response = try await client.getPayment(.init(path: .init(paymentId: paymentId.uuidString)))
            guard case .ok(let ok) = response else { throw Problem.failure(response) }
            let body = try ok.body.json
            return PaymentData(
                id: try parsedId(body.id),
                status: body.status,
                amountDuePiastres: body.amountDuePiastres,
                dueAt: body.dueAt,
                isTest: body.isTest,
                destinations: body.destinations.map { row in
                    PaymentDestinationData(
                        label: row.label,
                        // Sorted by key: a dictionary drops the order the server sent, and an unstable order would make
                        // the same account look different on every open.
                        details: row.details.additionalProperties
                            .sorted { $0.key < $1.key }
                            .map { PaymentDetailRow(key: $0.key, value: $0.value) },
                        instructionsAr: row.instructionsAr,
                        isTest: row.isTest
                    )
                },
                submissions: try body.submissions.map { row in
                    PaymentSubmissionData(
                        id: try parsedId(row.id),
                        status: row.status,
                        claimedAmountPiastres: row.claimedAmountPiastres,
                        submittedAt: row.submittedAt,
                        reviewReasonAr: row.reviewReasonAr
                    )
                },
                lastRejectionReasonAr: body.lastRejectionReasonAr,
                canSubmitProof: body.allowedActions.contains {
                    String(describing: $0).uppercased().contains("SUBMIT_PROOF")
                },
                orderNumber: body.orderNumber
            )
        }
    }

    /// Sends the receipt. `clientKey` is the idempotency key the screen holds, so a retry after a lost response cannot
    /// file the same receipt twice. The server answers 201 with `Ok`, and the screen reads the payment again after it.
    ///
    /// The proof is a binary part: the generated client takes the bytes as an `HTTPBody` with the file name beside it.
    func submitPaymentProof(
        _ paymentId: UUID,
        proof: Data,
        fileName: String,
        claimedAmount: String,
        reference: String,
        payerName: String,
        clientKey: String
    ) async throws {
        try await Problem.guarded {
            var parts: [Operations.submitPaymentProof.Input.Body.multipartFormPayload] = [
                .claimedAmount(.init(payload: .init(body: HTTPBody(claimedAmount)))),
                .clientKey(.init(payload: .init(body: HTTPBody(clientKey)))),
                .proof(.init(payload: .init(body: HTTPBody(proof)), filename: fileName)),
            ]
            if !reference.isEmpty {
                parts.append(.reference(.init(payload: .init(body: HTTPBody(reference)))))
            }
            if !payerName.isEmpty {
                parts.append(.payerName(.init(payload: .init(body: HTTPBody(payerName)))))
            }
            let response = try await client.submitPaymentProof(.init(
                path: .init(paymentId: paymentId.uuidString),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .created = response { return }
            throw Problem.failure(response)
        }
    }
}
