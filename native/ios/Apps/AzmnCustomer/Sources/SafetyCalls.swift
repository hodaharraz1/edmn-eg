import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - User safety (App Store 1.2)

/// One reason the server offers for a report, in the server's own words and order.
struct ReportReasonData: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
}

/// What a Report / Block menu acts on, the same shape as the Flutter `SafetyTarget`: the id a report names, and either a
/// store slug or a target id for a block. A store can be reported by slug alone; a listing cannot be blocked by itself,
/// its store is what gets blocked.
struct SafetyTarget: Hashable, Sendable {
    enum Kind: String, Sendable {
        case product = "PRODUCT"
        case store = "SELLER"
        case user = "USER"
    }

    let kind: Kind
    let reportId: String?
    let storeSlug: String?
    let blockType: String?
    let blockId: String?

    var canReport: Bool { reportId != nil || (kind == .store && storeSlug != nil) }
    var canBlock: Bool { storeSlug != nil || (blockType != nil && blockId != nil) }

    /// A listing: reported by its own id, and blocked through the store behind it.
    static func product(id: UUID, storeSlug: String) -> SafetyTarget {
        SafetyTarget(kind: .product, reportId: id.uuidString, storeSlug: storeSlug, blockType: "SELLER", blockId: nil)
    }

    /// A store page: reported and blocked by its public slug, the only identifier that page always holds.
    static func store(slug: String) -> SafetyTarget {
        SafetyTarget(kind: .store, reportId: nil, storeSlug: slug, blockType: "SELLER", blockId: nil)
    }

    /// The party behind a conversation, the way the Flutter thread menu builds it: a store reads as a store, anyone else
    /// as a person, and the id both reports and blocks.
    static func party(type: String, id: String) -> SafetyTarget {
        let upper = type.uppercased()
        return SafetyTarget(
            kind: upper == "SELLER" ? .store : .user,
            reportId: id,
            storeSlug: nil,
            blockType: upper,
            blockId: id
        )
    }
}

extension GeneratedGateway {
    /// The reasons the server accepts. The list is the server's: the app never invents a code it would refuse.
    func reportReasons() async throws -> [ReportReasonData] {
        try await Problem.guarded {
            let response = try await client.listReportReasons(.init())
            guard case .ok(let ok) = response else { throw Problem.failure(response) }
            return try ok.body.json.items.map {
                ReportReasonData(id: String(describing: $0.code).uppercased(), label: $0.label)
            }
        }
    }

    /// Files a report. An empty note is sent as no note: the server would otherwise store a blank line as the customer's
    /// own words.
    func report(target: SafetyTarget, reason: String, note: String, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.createReport(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    targetType: target.kind == .user ? .USER : (target.kind == .store ? .SELLER : .PRODUCT),
                    targetId: target.reportId,
                    storeSlug: target.reportId == nil ? target.storeSlug : nil,
                    reason: {
                        switch reason.uppercased() {
                        case "PROHIBITED_ITEM": return .PROHIBITED_ITEM
                        case "COUNTERFEIT": return .COUNTERFEIT
                        case "INAPPROPRIATE": return .INAPPROPRIATE
                        case "HARASSMENT": return .HARASSMENT
                        case "WRONG_INFO": return .WRONG_INFO
                        case "OTHER": return .OTHER
                        default: return .SCAM
                        }
                    }(),
                    note: note.isEmpty ? nil : note
                ))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    /// Blocks a store or a person. The block hides that party's listings and stops messages in both directions; orders,
    /// deals and money already in flight are untouched.
    func block(target: SafetyTarget, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.addBlock(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    targetType: target.blockType?.uppercased() == "USER" ? .USER : .SELLER,
                    targetId: target.blockId,
                    storeSlug: target.blockId == nil ? target.storeSlug : nil
                ))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }
}
