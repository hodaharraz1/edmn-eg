import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

// MARK: - The shapes the protected-deal screens draw

struct DealMoneyData: Sendable {
    let basis: String
    let unitPricePiastres: Int?
    let goodsTotalPiastres: Int?
    let shippingFeePiastres: Int?
    let totalPiastres: Int?
    let buyerFeePiastres: Int?
    let sellerFeePiastres: Int?
    let buyerPaysPiastres: Int?
    let sellerReceivesPiastres: Int?
}

struct DealTermsVersionData: Identifiable, Sendable {
    let version: Int
    let proposedBy: String
    let status: String
    let message: String?
    let createdAt: Date?
    var id: Int { version }
}

struct DealTermsData: Sendable {
    let currentVersion: Int?
    let latestStatus: String?
    let latestProposedBy: String?
    let latestMessage: String?
    let history: [DealTermsVersionData]
}

struct DealPaymentData: Sendable {
    /// The payment the buyer pays and uploads the transfer receipt against (the payments screen's id).
    let id: String
    let status: String
    let amountDuePiastres: Int
    let isTest: Bool
}

struct DealData: Identifiable, Sendable {
    let id: UUID
    let ref: String
    let role: String
    let status: String
    let wizardStep: Int
    let title: String
    let description: String?
    let condition: String?
    let quantity: Int
    let buyerName: String
    let sellerName: String?
    let deliveryMethod: String?
    let deliveryDeadline: Date?
    let inspectionDays: Int?
    let money: DealMoneyData
    let terms: DealTermsData
    let payment: DealPaymentData?
    let payoutStatus: String?
    let handoverVerified: Bool
    /// SAFE-DEALS: PRODUCT · SERVICE · ADVANCE, who started the deal, and how delivery was evidenced.
    let dealType: String
    let initiatedBy: String
    let deliveryBasis: String?
    let deliveredAt: Date?
    let handoverAt: Date?
    let handoverPlace: String?
    let buyerResponseDueAt: Date?
    let financialHold: Bool
    let createdAt: Date?
    let allowedActions: [String]
}

struct DealSummaryData: Identifiable, Sendable {
    let id: UUID
    let ref: String
    let title: String
    let dealType: String
    let initiatedBy: String
    let status: String
    let role: String
    let counterparty: String?
    let totalPiastres: Int?
    let createdAt: Date?
}

struct DealDeliveryCodeData: Sendable {
    let available: Bool
    let code: String?
    let expiresAt: Date?
    let attemptsLeft: Int?
}

private func dealWord(_ value: Any) -> String {
    String(describing: value).uppercased()
}

// MARK: - The calls

extension GeneratedGateway {
    func deals() async throws -> [DealSummaryData] {
        try await Problem.guarded {
            let response = try await client.listDeals(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    DealSummaryData(
                        id: try parsedId($0.id),
                        ref: $0.ref,
                        title: $0.title,
                        dealType: $0.dealType.rawValue,
                        initiatedBy: $0.initiatedBy.rawValue,
                        status: $0.status,
                        role: dealWord($0.role),
                        counterparty: $0.counterparty,
                        totalPiastres: $0.totalPiastres,
                        createdAt: $0.createdAt
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func deal(id: UUID) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.getDeal(path: .init(dealId: id.uuidString))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func createDeal(title: String, description: String, condition: String, quantity: Int, idempotencyKey: String) async throws -> UUID {
        try await Problem.guarded {
            let response = try await client.createDeal(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    title: title,
                    description: description,
                    productCategory: nil,
                    condition: .init(rawValue: condition) ?? .init(rawValue: "NEW")!,
                    sourceUrl: nil,
                    categoryId: nil,
                    quantity: quantity
                ))
            ))
            if case .created(let created) = response { return try parsedId(created.body.json.id) }
            throw Problem.failure(response)
        }
    }

    /// Joining by invitation takes the token from the link, not the deal id: the server decides whether it is still open.
    func claimDealInvitation(token: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.claimDealInvitation(.init(body: .json(.init(token: token))))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func inviteSeller(dealId: UUID, acceptTerms: Bool) async throws -> String {
        try await Problem.guarded {
            let response = try await client.inviteDealSeller(.init(
                path: .init(dealId: dealId.uuidString),
                body: .json(.init(acceptTerms: acceptTerms))
            ))
            if case .ok(let ok) = response { return try ok.body.json.link }
            throw Problem.failure(response)
        }
    }

    func refreshInvitation(dealId: UUID) async throws -> String {
        try await Problem.guarded {
            let response = try await client.refreshDealInvitation(.init(path: .init(dealId: dealId.uuidString)))
            if case .ok(let ok) = response { return try ok.body.json.link }
            throw Problem.failure(response)
        }
    }

    func revokeInvitation(dealId: UUID, idempotencyKey: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.revokeDealInvitation(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// Declining needs a reason the server records, so the caller passes the sentence the user typed. The answer is the
    /// list, because the deal leaves the seller's screen once it is refused.
    func declineInvitation(dealId: UUID, reason: String, idempotencyKey: String) async throws -> [DealSummaryData] {
        try await Problem.guarded {
            let response = try await client.declineDealInvitation(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(reason: reason))
            ))
            if case .ok = response { return try await self.deals() }
            throw Problem.failure(response)
        }
    }

    func deliveryCode(dealId: UUID) async throws -> DealDeliveryCodeData {
        try await Problem.guarded {
            let response = try await client.getDealDeliveryCode(path: .init(dealId: dealId.uuidString))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return DealDeliveryCodeData(
                    available: body.available,
                    code: body.code,
                    expiresAt: body.expiresAt,
                    attemptsLeft: body.attemptsLeft
                )
            }
            throw Problem.failure(response)
        }
    }

    func regenerateDeliveryCode(dealId: UUID, idempotencyKey: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.regenerateDealDeliveryCode(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func verifyDeliveryCode(dealId: UUID, code: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.verifyDealDeliveryCode(.init(
                path: .init(dealId: dealId.uuidString),
                body: .json(.init(code: code))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// The answer is the payment the buyer now pays (its id opens the payments screen) and the deal as it stands.
    func startDealPayment(dealId: UUID, method: String, key: String) async throws -> (paymentId: String, deal: DealData) {
        try await Problem.guarded {
            let response = try await client.startDealPayment(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key),
                body: .json(.init(method: .init(rawValue: method) ?? .init(rawValue: "COD")!))
            ))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return (paymentId: body.paymentId, deal: try Self.deal(body.deal))
            }
            throw Problem.failure(response)
        }
    }

    func cancelDeal(dealId: UUID, reason: String, key: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.cancelDeal(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key),
                body: .json(.init(reason: reason))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func reportDealNotReceived(dealId: UUID, description: String, idempotencyKey: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.reportDealNotReceived(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(description: description))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// The buyer answers the seller's offer. A change request needs its own message, so it stays with the terms form.
    func respondDealOffer(dealId: UUID, version: Int, decision: String, idempotencyKey: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.respondDealOffer(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    version: version,
                    decision: .init(rawValue: decision) ?? .init(rawValue: "REJECT")!,
                    change: nil
                ))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// The seller answers a change the buyer asked for: accept the new terms or turn them down. The version is the one
    /// the change carries, so a stale screen cannot answer a newer change.
    func respondDealChangeRequest(dealId: UUID, version: Int, decision: String, idempotencyKey: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.respondDealChangeRequest(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    version: version,
                    decision: .init(rawValue: decision) ?? .init(rawValue: "REJECT")!
                ))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// Marking shipped is a multipart write: the note is required, the waybill photo is optional. The picker is not in
    /// this package, and a shipment without a photo is a complete shipment.
    /// The seller's offer. The document types the money and the pickup location as free-form objects over strings and
    /// numbers, the payout as text, and the return policy as a free-form container, so each member of the body is built as
    /// its own generated payload instead of from one fixed struct.
    func submitDealOffer(
        dealId: UUID,
        fullName: String?,
        governorateId: Int?,
        city: String,
        street: String,
        building: String,
        payoutHolderName: String?,
        payoutInstapayAddress: String?,
        unitPrice: String,
        shippingFee: String,
        deliveryMethod: String,
        deliveryMinDays: Int,
        deliveryMaxDays: Int,
        defects: String,
        returnWindowDays: Int?,
        idempotencyKey: String
    ) async throws -> DealData {
        // Each member of this body is typed by the document, so each one is built as its own generated payload. The
        // generator types the free-form `offer` and `location` maps as [String: String] (the document allows
        // string-or-number and it keeps String), so the day counts and the governorate id travel as their decimal text.
        // The server coerces them straight back: `z.coerce.number()` on the offer's day counts (deals/service.ts) and on
        // `governorateId` (locations.ts), so the stored terms are unchanged. Everything else is the Flutter form's.
        typealias Body = Operations.submitDealOffer.Input.Body.jsonPayload
        var offerFields: [(String, String)] = [
            ("shippingFee", shippingFee),
            ("deliveryMethod", deliveryMethod),
            ("processingDays", "1"),
            ("deliveryMinDays", String(deliveryMinDays)),
            ("deliveryMaxDays", String(deliveryMaxDays)),
            ("defects", defects),
        ]
        let price = unitPrice.trimmingCharacters(in: .whitespaces)
        if !price.isEmpty { offerFields.append(("unitPrice", price)) }
        let offer = Body.offerPayload(additionalProperties: Dictionary(uniqueKeysWithValues: offerFields))
        let returnPolicy = returnWindowDays.map {
            Body.returnPolicyPayload(additionalProperties: ["type": "VOLUNTARY", "windowDays": .init(integerLiteral: $0)])
        } ?? Body.returnPolicyPayload(additionalProperties: ["type": "NONE"])
        let location: Body.locationPayload? = governorateId.map { id in
            Body.locationPayload(additionalProperties: [
                "governorateId": String(id),
                "city": city,
                "street": street,
                "building": building,
            ])
        }
        let payout: Body.payoutPayload? = payoutHolderName.map { holder in
            Body.payoutPayload(additionalProperties: [
                "type": "INSTAPAY",
                "holderName": holder,
                "instapayAddress": payoutInstapayAddress ?? "",
            ])
        }
        return try await Problem.guarded {
            let response = try await client.submitDealOffer(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    details: fullName.map { .init(fullName: $0) },
                    location: location,
                    payout: payout,
                    offer: offer,
                    returnPolicy: returnPolicy,
                    acceptTerms: true
                ))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// `proofs` is what a SERVICE/ADVANCE declaration must carry: those two types have no hand-over code, so the
    /// documented delivery is the evidence. The server takes up to five, one part each, under the same `proof` name.
    func markDealShipped(dealId: UUID, note: String, proofs: [PickedFile] = [], idempotencyKey: String) async throws -> DealData {
        try await Problem.guarded {
            var parts: [Operations.markDealShipped.Input.Body.multipartFormPayload] = [
                .note(.init(payload: .init(body: HTTPBody(note)))),
            ]
            for proof in proofs.prefix(5) {
                parts.append(.proof(.init(payload: .init(body: HTTPBody(proof.bytes)), filename: proof.name)))
            }
            let response = try await client.markDealShipped(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// SAFE-DEALS: the provider starts a SERVICE/ADVANCE deal and gets the share link back once.
    /// SAFE-DEALS: the commission a new SERVICE/ADVANCE deal is created with, shown before the provider sets a price.
    func dealCommission() async throws -> DealCommissionData {
        try await Problem.guarded {
            let response = try await client.getDealCommission(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return DealCommissionData(
                    serviceBps: body.serviceCommissionBps,
                    advanceBps: body.advanceCommissionBps,
                    payer: body.commissionPayer.rawValue
                )
            }
            throw Problem.failure(response)
        }
    }

    func createProviderDeal(
        dealType: String,
        title: String,
        description: String,
        unitPrice: String,
        deliveryMethod: String,
        processingDays: Int,
        deliveryMinDays: Int,
        deliveryMaxDays: Int,
        deliverBy: Date,
        handoverPlace: String,
        inspectionDays: Int,
        fullName: String,
        contactEmail: String,
        governorateId: Int,
        city: String,
        street: String,
        building: String,
        payoutType: String,
        holderName: String,
        instapayAddress: String?,
        walletProvider: String? = nil,
        walletNumber: String? = nil,
        bankName: String? = nil,
        accountNumber: String? = nil,
        iban: String? = nil,
        idempotencyKey: String
    ) async throws -> (deal: DealData, inviteLink: String) {
        try await Problem.guarded {
            let response = try await client.createProviderDeal(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    dealType: .init(rawValue: dealType) ?? .init(rawValue: "SERVICE")!,
                    title: title,
                    description: description,
                    unitPrice: unitPrice,
                    deliveryMethod: deliveryMethod,
                    processingDays: processingDays,
                    deliveryMinDays: deliveryMinDays,
                    deliveryMaxDays: deliveryMaxDays,
                    deliverBy: deliverBy,
                    handoverPlace: handoverPlace,
                    inspectionDays: inspectionDays,
                    fullName: fullName,
                    contactEmail: contactEmail,
                    governorateId: governorateId,
                    city: city,
                    street: street,
                    building: building,
                    payoutType: .init(rawValue: payoutType) ?? .init(rawValue: "INSTAPAY")!,
                    holderName: holderName,
                    instapayAddress: instapayAddress,
                    walletProvider: walletProvider,
                    walletNumber: walletNumber,
                    bankName: bankName,
                    accountNumber: accountNumber,
                    iban: iban,
                    acceptTerms: true
                ))
            ))
            if case .created(let created) = response {
                // The 201 body is the deal view plus the one-time link (an inline schema, not ProtectedDeal),
                // so the deal itself is read back through the regular detail call.
                let body = try created.body.json
                return (try await self.deal(id: try parsedId(body.id)), body.inviteLink)
            }
            throw Problem.failure(response)
        }
    }

    /// Either party: report a problem on the deal (a record for Operations; it moves no money).
    func reportDeal(dealId: UUID, reason: String, note: String, idempotencyKey: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.reportDeal(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(reason: .init(rawValue: reason) ?? .init(rawValue: "OTHER")!, note: note))
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func confirmDealReceipt(dealId: UUID, key: String) async throws -> DealData {
        try await Problem.guarded {
            let response = try await client.confirmDealReceipt(.init(
                path: .init(dealId: dealId.uuidString),
                headers: .init(Idempotency_hyphen_Key: key)
            ))
            if case .ok(let ok) = response { return try Self.deal(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// The deal's thread. The messaging screen belongs to its own package; this only says which conversation to open.
    func openDealConversation(dealId: UUID) async throws -> UUID {
        try await Problem.guarded {
            let response = try await client.openDealConversation(.init(path: .init(dealId: dealId.uuidString)))
            if case .ok(let ok) = response { return try parsedId(ok.body.json.conversationId) }
            throw Problem.failure(response)
        }
    }

    // MARK: mapping

    private static func deal(_ body: Components.Schemas.ProtectedDeal) throws -> DealData {
        DealData(
            id: try parsedId(body.id),
            ref: body.ref,
            role: dealWord(body.role),
            status: body.status,
            wizardStep: body.wizardStep,
            title: body.title,
            description: body.description,
            condition: body.condition,
            quantity: body.quantity,
            buyerName: body.buyerName,
            sellerName: body.sellerName,
            deliveryMethod: body.deliveryMethod,
            deliveryDeadline: body.deliveryDeadline,
            inspectionDays: body.inspectionDays,
            money: DealMoneyData(
                basis: dealWord(body.money.basis),
                unitPricePiastres: body.money.unitPricePiastres,
                goodsTotalPiastres: body.money.goodsTotalPiastres,
                shippingFeePiastres: body.money.shippingFeePiastres,
                totalPiastres: body.money.totalPiastres,
                buyerFeePiastres: body.money.buyerFeePiastres,
                sellerFeePiastres: body.money.sellerFeePiastres,
                buyerPaysPiastres: body.money.buyerPaysPiastres,
                sellerReceivesPiastres: body.money.sellerReceivesPiastres
            ),
            terms: DealTermsData(
                currentVersion: body.terms.currentVersion,
                latestStatus: body.terms.latestStatus,
                latestProposedBy: body.terms.latestProposedBy,
                latestMessage: body.terms.latestMessage,
                history: body.terms.history.map {
                    DealTermsVersionData(
                        version: $0.version,
                        proposedBy: $0.proposedBy,
                        status: $0.status,
                        message: $0.message,
                        createdAt: $0.createdAt
                    )
                }
            ),
            payment: body.payment.map {
                DealPaymentData(id: $0.id, status: $0.status, amountDuePiastres: $0.amountDuePiastres, isTest: $0.isTest)
            },
            payoutStatus: body.payout.map { dealWord($0.status) },
            handoverVerified: body.handoverVerified,
            dealType: body.dealType.rawValue,
            initiatedBy: body.initiatedBy.rawValue,
            deliveryBasis: body.deliveryBasis,
            deliveredAt: body.deliveredAt,
            handoverAt: body.handoverAt,
            handoverPlace: body.handoverPlace,
            buyerResponseDueAt: body.buyerResponseDueAt,
            financialHold: body.financialHold,
            createdAt: body.createdAt,
            allowedActions: body.allowedActions
        )
    }
}

/// The rate (basis points) and payer a new SERVICE / ADVANCE deal would be created with; the server freezes the amount.
struct DealCommissionData: Equatable, Sendable {
    let serviceBps: Int
    let advanceBps: Int
    /// SELLER, BUYER or SPLIT, as the server sends it.
    let payer: String
}
