import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - The shapes the catalogue screens draw

struct SellerVariantSummaryData: Identifiable, Sendable {
    let id: String
    let label: String
    let pricePiastres: Int
    let stockOnHand: Int
    let available: Int
    let lowStockThreshold: Int
    let active: Bool
}

struct SellerProductRowData: Identifiable, Sendable {
    let id: String
    let slug: String
    let titleAr: String
    let status: String
    let condition: String
    let imageUrl: String?
    let variants: [SellerVariantSummaryData]
}

struct SellerProductPageData: Sendable {
    let page: Int
    let pageSize: Int
    let items: [SellerProductRowData]
}

struct SellerVariantData: Identifiable, Sendable {
    let id: String
    let sku: String
    let options: [String: String]
    let pricePiastres: Int
    let compareAtPricePiastres: Int?
    let stockOnHand: Int
    let lowStockThreshold: Int
    let isActive: Bool
}

/// One product as the store may change it. Prices stay in piastres end to end; the screen shows pounds and multiplies
/// back, exactly as the Flutter editor does.
struct SellerProductEditorData: Sendable {
    let id: String
    let slug: String
    let status: String
    let isListed: Bool
    let categoryId: String?
    let titleAr: String
    let titleEn: String?
    let description: String?
    let keyFeatures: [String]
    let condition: String
    let usedGrade: String?
    let conditionNotes: String?
    let defects: String?
    let includedAccessories: String?
    let warrantyInfo: String?
    let attributes: [String: [String]]
    let variants: [SellerVariantData]
    let pendingRevision: Bool
    let moderationNote: String?
    let submissionProblems: [String]
}

/// What the details form sends back. The fields the form does not edit keep the values the server gave, so a save never
/// clears something the store cannot see on this screen.
struct SellerProductDetailsDraft: Sendable {
    let titleAr: String
    let titleEn: String
    let categoryId: String?
    let description: String
    let keyFeatures: [String]
    let condition: String
    let usedGrade: String?
    let conditionNotes: String
    let defects: String
    let includedAccessories: String
    let warrantyInfo: String
    let attributes: [String: [String]]
}

/// A variant as the endpoint wants it back: the whole list, with only the stock the store typed being new.
struct SellerVariantDraft: Sendable {
    let id: String?
    let sku: String
    let options: [String: String]
    let pricePiastres: Int
    let compareAtPricePiastres: Int?
    let stockOnHand: Int
    let lowStockThreshold: Int
    let isActive: Bool
}

// MARK: - The calls

extension GeneratedGateway {
    /// One page of the catalogue. The status filter is the server's own list of statuses, not a set this build made up.
    func sellerProducts(status: String?, page: Int) async throws -> SellerProductPageData {
        try await Problem.guarded {
            let response = try await client.listSellerProducts(.init(query: .init(
                status: status.flatMap { .init(rawValue: $0) },
                page: page
            )))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return SellerProductPageData(
                    page: body.page,
                    pageSize: body.pageSize,
                    items: body.items.map {
                        SellerProductRowData(
                            id: $0.id,
                            slug: $0.slug,
                            titleAr: $0.titleAr,
                            status: $0.status,
                            condition: $0.condition,
                            imageUrl: $0.imageUrl,
                            variants: $0.variants.map {
                                SellerVariantSummaryData(
                                    id: $0.id,
                                    label: $0.label,
                                    pricePiastres: $0.pricePiastres,
                                    stockOnHand: $0.stockOnHand,
                                    available: $0.available,
                                    lowStockThreshold: $0.lowStockThreshold,
                                    active: $0.active
                                )
                            }
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    /// The first write of a listing: the server opens it as a draft with the name, the category and the condition, and
    /// answers with the editor the product screen works from.
    func createSellerProduct(
        categoryId: UUID,
        titleAr: String,
        condition: String,
        idempotencyKey: String
    ) async throws -> SellerProductEditorData {
        try await Problem.guarded {
            let response = try await client.createSellerProduct(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    categoryId: categoryId.uuidString,
                    titleAr: titleAr,
                    condition: .init(rawValue: condition) ?? .init(rawValue: "NEW")!
                ))
            ))
            if case .created(let created) = response {
                return Self.productEditor(try created.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func sellerProduct(_ productId: UUID) async throws -> SellerProductEditorData {
        try await Problem.guarded {
            let response = try await client.getSellerProduct(.init(path: .init(productId: productId.uuidString)))
            if case .ok(let ok) = response {
                return Self.productEditor(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// The words the buyer reads. `brandId` and `usageInfo` are sent empty because the form does not edit them and the
    /// server treats an empty string as "not set".
    func saveSellerProductDetails(_ productId: UUID, draft: SellerProductDetailsDraft) async throws -> SellerProductEditorData {
        guard let categoryId = UUID(uuidString: draft.categoryId ?? "") else {
            throw AuthFailure.refused(code: "validation")
        }
        return try await Problem.guarded {
            let response = try await client.saveSellerProductDetails(.init(
                path: .init(productId: productId.uuidString),
                body: .json(.init(
                    titleAr: draft.titleAr,
                    titleEn: draft.titleEn,
                    brandId: nil,
                    categoryId: categoryId.uuidString,
                    description: draft.description,
                    keyFeatures: draft.keyFeatures,
                    condition: .init(rawValue: draft.condition) ?? .init(rawValue: "NEW")!,
                    usedGrade: draft.usedGrade.flatMap { .init(rawValue: $0) },
                    conditionNotes: draft.conditionNotes,
                    defects: draft.defects,
                    includedAccessories: draft.includedAccessories,
                    usageInfo: "",
                    warrantyInfo: draft.warrantyInfo,
                    attributes: .init(additionalProperties: draft.attributes)
                ))
            ))
            if case .ok(let ok) = response {
                return Self.productEditor(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func saveSellerProductVariants(_ productId: UUID, variants: [SellerVariantDraft]) async throws -> SellerProductEditorData {
        try await Problem.guarded {
            let response = try await client.saveSellerProductVariants(.init(
                path: .init(productId: productId.uuidString),
                body: .json(.init(variants: variants.map {
                    .init(
                        id: $0.id,
                        sku: $0.sku,
                        barcode: "",
                        options: .init(additionalProperties: $0.options),
                        price: $0.pricePiastres,
                        compareAtPrice: $0.compareAtPricePiastres,
                        stockOnHand: $0.stockOnHand,
                        lowStockThreshold: $0.lowStockThreshold,
                        isActive: $0.isActive
                    )
                }))
            ))
            if case .ok(let ok) = response {
                return Self.productEditor(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func setSellerProductVisibility(_ productId: UUID, listed: Bool, idempotencyKey: String) async throws -> SellerProductEditorData {
        try await Problem.guarded {
            let response = try await client.setSellerProductVisibility(.init(
                path: .init(productId: productId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(listed: listed))
            ))
            if case .ok(let ok) = response {
                return Self.productEditor(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func submitSellerProduct(_ productId: UUID, idempotencyKey: String) async throws -> SellerProductEditorData {
        try await Problem.guarded {
            let response = try await client.submitSellerProduct(.init(
                path: .init(productId: productId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return Self.productEditor(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func markSellerProductOutOfStock(_ productId: UUID, idempotencyKey: String) async throws -> SellerProductEditorData {
        try await Problem.guarded {
            let response = try await client.markSellerProductOutOfStock(.init(
                path: .init(productId: productId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return Self.productEditor(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func archiveSellerProduct(_ productId: UUID, idempotencyKey: String) async throws -> SellerProductEditorData {
        try await Problem.guarded {
            let response = try await client.archiveSellerProduct(.init(
                path: .init(productId: productId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return Self.productEditor(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    private static func productEditor(_ body: Components.Schemas.SellerProductEditor) -> SellerProductEditorData {
        SellerProductEditorData(
            id: body.id,
            slug: body.slug,
            status: body.status,
            isListed: body.isListed,
            categoryId: body.categoryId,
            titleAr: body.titleAr,
            titleEn: body.titleEn,
            description: body.description,
            keyFeatures: body.keyFeatures,
            condition: body.condition,
            usedGrade: body.usedGrade,
            conditionNotes: body.conditionNotes,
            defects: body.defects,
            includedAccessories: body.includedAccessories,
            warrantyInfo: body.warrantyInfo,
            attributes: body.attributes.additionalProperties,
            variants: body.variants.map {
                SellerVariantData(
                    id: $0.id,
                    sku: $0.sku,
                    options: $0.options.additionalProperties,
                    pricePiastres: $0.pricePiastres,
                    compareAtPricePiastres: $0.compareAtPricePiastres,
                    stockOnHand: $0.stockOnHand,
                    lowStockThreshold: $0.lowStockThreshold,
                    isActive: $0.isActive
                )
            },
            pendingRevision: body.pendingRevision,
            moderationNote: body.moderationNote,
            submissionProblems: body.submissionProblems
        )
    }
}
