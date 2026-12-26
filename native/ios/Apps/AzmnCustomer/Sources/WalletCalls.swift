import AzmnAPIMobile
import AzmnCore
import AzmnSessionKit
import Foundation

// MARK: - The shapes the wallet screens draw

/// The eight buckets the server keeps, named as it names them. Nothing here is added up on the phone: a balance the app
/// computed could disagree with the ledger, and the ledger is the answer.
struct WalletBucketsData: Sendable {
    let pendingPiastres: Int
    let heldPiastres: Int
    let awaitingReleasePiastres: Int
    let availablePiastres: Int
    let reservedPiastres: Int
    let debtPiastres: Int
    let unsecuredClaimsPiastres: Int
    let paidOutPiastres: Int
}

struct WalletSourceData: Identifiable, Sendable {
    let source: String
    let storeName: String?
    let buckets: WalletBucketsData
    var id: String { source + (storeName ?? "") }
}

struct WalletItemData: Identifiable, Sendable {
    let ref: String
    let entityId: String
    let source: String
    let kind: String
    let bucket: String
    let amountPiastres: Int
    var id: String { ref + entityId + bucket }
}

struct PayoutDestinationData: Identifiable, Sendable {
    let key: String
    let label: String
    let scope: String
    var id: String { key }
}

struct PayoutStateData: Sendable {
    let identityApproved: Bool
    let destinations: [PayoutDestinationData]
    let minimumPiastres: Int
    let blockReason: String?
}

struct TopUpStateData: Sendable {
    let enabled: Bool
    let balancePiastres: Int
    let pendingCount: Int
    let dailyLimitPiastres: Int
    let usedTodayPiastres: Int
}

struct WalletFullData: Sendable {
    let hasEarnings: Bool
    let buckets: WalletBucketsData
    let sources: [WalletSourceData]
    let items: [WalletItemData]
    let payout: PayoutStateData
    let topUp: TopUpStateData
    let realMoney: Bool
}

struct PayoutRequestData: Identifiable, Sendable {
    let id: String
    let number: String
    let amountPiastres: Int
    let status: String
    let destination: String
    let createdAt: Date?
    let paidAt: Date?
    let reference: String?
    let reasonAr: String?
    let isTest: Bool
    let cancellable: Bool
}

struct PayoutPreviewData: Sendable {
    let amountPiastres: Int
    let availablePiastres: Int
    let fits: Bool
    let transferCostPiastres: Int
    let netPiastres: Int
    let violations: [String]
    let warnings: [String]
}

struct ReceivingAccountData: Identifiable, Sendable {
    let id: String
    let type: String
    let label: String
    let holderName: String
    let status: String
    let reviewNote: String?
    let createdAt: Date?
}

private func walletWord(_ value: Any) -> String {
    String(describing: value).uppercased()
}

/// One activity entry as the screens read it. Both the list and the single-entry call build it here, so the two can
/// never disagree about which field means what.
private func walletActivityRow(
    id: String,
    kind: String,
    ref: String,
    status: String,
    direction: String,
    createdAt: Date?,
    amountPiastres: Int,
    method: String?,
    reference: String?,
    note: String?,
    isTest: Bool?,
    linkKind: String?,
    linkId: String?
) -> WalletActivityData {
    WalletActivityData(
        id: id,
        kind: kind,
        ref: ref,
        status: status,
        createdAt: createdAt,
        amountPiastres: amountPiastres,
        inbound: direction == "IN",
        method: method,
        reference: reference,
        note: note,
        isTest: isTest,
        linkKind: linkKind,
        linkId: linkId
    )
}

// MARK: - The calls

extension GeneratedGateway {
    /// The whole wallet: every bucket, the per-source split, the payout gate and whether top-ups are open.
    func walletFull() async throws -> WalletFullData {
        try await Problem.guarded {
            let response = try await client.getWallet(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return WalletFullData(
                    hasEarnings: body.hasEarnings,
                    buckets:                     WalletBucketsData(
                        pendingPiastres: body.balances.pendingPiastres,
                        heldPiastres: body.balances.heldPiastres,
                        awaitingReleasePiastres: body.balances.awaitingReleasePiastres,
                        availablePiastres: body.balances.availablePiastres,
                        reservedPiastres: body.balances.reservedPiastres,
                        debtPiastres: body.balances.debtPiastres,
                        unsecuredClaimsPiastres: body.balances.unsecuredClaimsPiastres,
                        paidOutPiastres: body.balances.paidOutPiastres,
                    ),
                    sources: body.sources.map {
                        WalletSourceData(
                            source: walletWord($0.source),
                            storeName: $0.storeName,
                            buckets:                             WalletBucketsData(
                                pendingPiastres: $0.pendingPiastres,
                                heldPiastres: $0.heldPiastres,
                                awaitingReleasePiastres: $0.awaitingReleasePiastres,
                                availablePiastres: $0.availablePiastres,
                                reservedPiastres: $0.reservedPiastres,
                                debtPiastres: $0.debtPiastres,
                                unsecuredClaimsPiastres: $0.unsecuredClaimsPiastres,
                                paidOutPiastres: $0.paidOutPiastres,
                            )
                        )
                    },
                    items: body.items.map {
                        WalletItemData(
                            ref: $0.ref,
                            entityId: $0.entityId,
                            source: walletWord($0.source),
                            kind: walletWord($0.kind),
                            bucket: walletWord($0.bucket),
                            amountPiastres: $0.amountPiastres
                        )
                    },
                    payout: PayoutStateData(
                        identityApproved: body.payout.identityApproved,
                        destinations: body.payout.destinations.map {
                            PayoutDestinationData(key: $0.key, label: $0.label, scope: walletWord($0.scope))
                        },
                        minimumPiastres: body.payout.minimumPiastres,
                        blockReason: body.payout.blockReason.map { walletWord($0) }
                    ),
                    topUp: TopUpStateData(
                        enabled: body.topUp.enabled,
                        balancePiastres: body.topUp.balancePiastres,
                        pendingCount: body.topUp.pending.count,
                        dailyLimitPiastres: body.topUp.dailyLimitPiastres,
                        usedTodayPiastres: body.topUp.usedTodayPiastres
                    ),
                    realMoney: body.realMoney
                )
            }
            throw Problem.failure(response)
        }
    }

    func walletActivity(page: Int = 1) async throws -> [WalletActivityData] {
        try await Problem.guarded {
            let response = try await client.listWalletActivity(query: .init(kind: nil, q: nil, page: page, pageSize: nil))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    walletActivityRow(
                        id: $0.id,
                        kind: walletWord($0.kind),
                        ref: $0.ref,
                        status: $0.status,
                        direction: walletWord($0.direction),
                        createdAt: $0.createdAt,
                        amountPiastres: $0.amountPiastres,
                        method: $0.method,
                        reference: $0.reference,
                        note: $0.note,
                        isTest: $0.isTest,
                        linkKind: $0.link.map { walletWord($0.kind) },
                        linkId: $0.link?.id
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// One page of the history, filtered by kind and reference on the server (`wallet_screens.dart:512-560`). The kind
    /// goes as the server's own enum, not a set this build made up.
    func walletActivityPage(page: Int, kind: String?, q: String?) async throws -> (items: [WalletActivityData], hasMore: Bool) {
        try await Problem.guarded {
            let response = try await client.listWalletActivity(query: .init(
                kind: kind.flatMap { .init(rawValue: $0) },
                q: q,
                page: page,
                pageSize: 20
            ))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return (
                    items: body.items.map {
                        walletActivityRow(
                            id: $0.id,
                            kind: walletWord($0.kind),
                            ref: $0.ref,
                            status: $0.status,
                            direction: walletWord($0.direction),
                            createdAt: $0.createdAt,
                            amountPiastres: $0.amountPiastres,
                            method: $0.method,
                            reference: $0.reference,
                            note: $0.note,
                            isTest: $0.isTest,
                            linkKind: $0.link.map { walletWord($0.kind) },
                            linkId: $0.link?.id
                        )
                    },
                    hasMore: body.hasMore
                )
            }
            throw Problem.failure(response)
        }
    }

    /// One entry by its id: the reference the support desk asks for (`wallet_screens.dart:567-571`).
    func walletActivityEntry(id: UUID) async throws -> WalletActivityData {
        try await Problem.guarded {
            let response = try await client.getWalletActivity(path: .init(activityId: id.uuidString))
            if case .ok(let ok) = response {
                let item = try ok.body.json
                return walletActivityRow(
                    id: item.id,
                    kind: walletWord(item.kind),
                    ref: item.ref,
                    status: item.status,
                    direction: walletWord(item.direction),
                    createdAt: item.createdAt,
                    amountPiastres: item.amountPiastres,
                    method: item.method,
                    reference: item.reference,
                    note: item.note,
                    isTest: item.isTest,
                    linkKind: item.link.map { walletWord($0.kind) },
                    linkId: item.link?.id
                )
            }
            throw Problem.failure(response)
        }
    }

    func payoutRequests() async throws -> [PayoutRequestData] {
        try await Problem.guarded {
            let response = try await client.listAccountPayoutRequests(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    PayoutRequestData(
                        id: $0.id,
                        number: $0.number,
                        amountPiastres: $0.amountPiastres,
                        status: $0.status,
                        destination: $0.destination,
                        createdAt: $0.createdAt,
                        paidAt: $0.paidAt,
                        reference: $0.reference,
                        reasonAr: $0.reasonAr,
                        isTest: $0.isTest,
                        cancellable: $0.cancellable
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// What a payout would cost before the seller commits to it: the server prices the transfer and lists what is wrong.
    func previewPayout(amountPiastres: Int, destination: String) async throws -> PayoutPreviewData {
        try await Problem.guarded {
            let response = try await client.previewAccountPayoutRequest(.init(body: .json(.init(
                amountPiastres: amountPiastres,
                destination: destination
            ))))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return PayoutPreviewData(
                    amountPiastres: body.amountPiastres,
                    availablePiastres: body.availablePiastres,
                    fits: body.fits,
                    transferCostPiastres: body.transferCostPiastres,
                    netPiastres: body.netPiastres,
                    violations: body.violations,
                    warnings: body.warnings
                )
            }
            throw Problem.failure(response)
        }
    }

    func requestPayout(amountPiastres: Int, destination: String, key: String) async throws -> [PayoutRequestData] {
        try await Problem.guarded {
            // The endpoint declares no Idempotency-Key header: the key travels in clientKey, the same value on every
            // retry of the same intent.
            let response = try await client.createAccountPayoutRequest(.init(
                body: .json(.init(
                    amountPiastres: amountPiastres,
                    destination: destination,
                    clientKey: key
                ))
            ))
            if case .ok = response { return try await self.payoutRequests() }
            throw Problem.failure(response)
        }
    }

    func cancelPayout(id: String, key: String) async throws -> [PayoutRequestData] {
        try await Problem.guarded {
            let response = try await client.cancelAccountPayoutRequest(.init(
                path: .init(requestId: id),
                headers: .init(Idempotency_hyphen_Key: key)
            ))
            if case .ok = response { return try await self.payoutRequests() }
            throw Problem.failure(response)
        }
    }

    func receivingAccounts() async throws -> [ReceivingAccountData] {
        try await Problem.guarded {
            let response = try await client.listReceivingAccounts(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    ReceivingAccountData(
                        id: $0.id,
                        type: walletWord($0._type),
                        label: $0.label,
                        holderName: $0.holderName,
                        status: $0.status,
                        reviewNote: $0.reviewNote,
                        createdAt: $0.createdAt
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// Adds a receiving account through the generated client, so the request carries the session headers, the token refresh
    /// and the 401 retry. The endpoint's body is a `oneOf` of three shapes with no discriminator
    /// (`openapi/mobile.v1.json`, `POST /api/v1/wallet/receiving-accounts`), which the generator turns into a case per
    /// shape in schema order: case1 is the bank account, case2 InstaPay, case3 the mobile wallet.
    func addReceivingAccount(input: AzmnReceivingInput, idempotencyKey: String) async throws -> [ReceivingAccountData] {
        try await Problem.guarded {
            let response = try await client.addReceivingAccount(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(account: Self.destination(input)))
            ))
            if case .ok = response { return try await self.receivingAccounts() }
            throw Problem.failure(response)
        }
    }

    /// The shape the seller chose, with only the fields that shape has. A bank account must not carry a wallet number.
    /// `type` is a `const` in the schema, so the generator makes it a one-case enum per shape; the raw value is that const
    /// and cannot be anything else, which is why the unwrap cannot fail.
    private static func destination(
        _ input: AzmnReceivingInput
    ) -> Operations.addReceivingAccount.Input.Body.jsonPayload.accountPayload {
        switch input.type {
        case "BANK_ACCOUNT":
            let iban = AzmnDigits.latin(input.iban).replacingOccurrences(of: " ", with: "").uppercased()
            let number = AzmnDigits.latin(input.accountNumber).replacingOccurrences(of: " ", with: "")
            return .case1(.init(
                _type: .init(rawValue: "BANK_ACCOUNT")!,
                holderName: input.holderName.trimmingCharacters(in: .whitespacesAndNewlines),
                bankName: input.bankName.trimmingCharacters(in: .whitespacesAndNewlines),
                accountNumber: number.isEmpty ? nil : number,
                iban: iban.isEmpty ? nil : iban
            ))
        case "MOBILE_WALLET":
            return .case3(.init(
                _type: .init(rawValue: "MOBILE_WALLET")!,
                holderName: input.holderName.trimmingCharacters(in: .whitespacesAndNewlines),
                walletProvider: input.walletProvider.trimmingCharacters(in: .whitespacesAndNewlines),
                walletNumber: AzmnDigits.latin(input.walletNumber).replacingOccurrences(of: " ", with: "")
            ))
        default:
            return .case2(.init(
                _type: .init(rawValue: "INSTAPAY")!,
                holderName: input.holderName.trimmingCharacters(in: .whitespacesAndNewlines),
                instapayAddress: AzmnDigits.latin(input.instapayAddress)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
            ))
        }
    }

    func archiveReceivingAccount(id: String, idempotencyKey: String) async throws -> [ReceivingAccountData] {
        try await Problem.guarded {
            let response = try await client.archiveReceivingAccount(.init(
                path: .init(accountId: id),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return try await self.receivingAccounts() }
            throw Problem.failure(response)
        }
    }
}
