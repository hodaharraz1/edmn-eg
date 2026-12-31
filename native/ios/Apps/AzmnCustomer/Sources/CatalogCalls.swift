import AzmnAPIMobile
import AzmnSessionKit
import Foundation


extension GeneratedGateway {
    func categories() async throws -> [CategoryData] {
        try await Problem.guarded {
            let response = try await client.listCategories(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map(Self.category)
            }
            throw Problem.failure(response)
        }
    }

    private static func category(_ c: Components.Schemas.Category) throws -> CategoryData {
        CategoryData(
            id: try parsedId(c.id),
            slug: c.slug,
            nameAr: c.nameAr,
            nameEn: c.nameEn,
            children: try c.children.map(category)
        )
    }

    private static func card(_ p: Components.Schemas.ProductCard) throws -> ProductCardData {
        ProductCardData(
            id: try parsedId(p.id),
            slug: p.slug,
            titleAr: p.titleAr,
            condition: p.condition.rawValue,
            usedGrade: p.usedGrade,
            minPricePiastres: p.minPricePiastres,
            compareAtPricePiastres: p.compareAtPricePiastres,
            inStock: p.inStock,
            defaultVariantId: try p.defaultVariantId.map { try parsedId($0) },
            variantCount: p.variantCount,
            storeName: p.store.name,
            imageUrl: p.imageUrl
        )
    }

    func searchProducts(_ query: ProductQuery, page: Int, pageSize: Int) async throws -> ProductPage {
        try await Problem.guarded {
            let response = try await client.searchProducts(.init(query: .init(
                q: query.q,
                categoryId: query.categoryId?.apiString,
                condition: query.condition.flatMap { .init(rawValue: $0) },
                storeSlug: query.storeSlug,
                sort: query.sort.flatMap { .init(rawValue: $0) },
                page: page,
                pageSize: pageSize
            )))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return ProductPage(items: try body.items.map(Self.card), page: body.page, pages: body.pages)
            }
            throw Problem.failure(response)
        }
    }

    func product(slug: String) async throws -> ProductData {
        try await Problem.guarded {
            let response = try await client.getProduct(.init(path: .init(slug: slug)))
            if case .ok(let ok) = response {
                let p = try ok.body.json
                return ProductData(
                    id: try parsedId(p.id),
                    slug: p.slug,
                    titleAr: p.titleAr,
                    titleEn: p.titleEn,
                    description: p.description,
                    isNew: p.condition.rawValue == "NEW",
                    conditionNotes: p.conditionNotes,
                    defects: p.defects,
                    includedAccessories: p.includedAccessories,
                    warrantyInfo: p.warrantyInfo,
                    processingDays: p.processingDays,
                    ratingAvg: p.ratingAvg,
                    ratingCount: p.ratingCount,
                    brandName: p.brand?.name,
                    brandNameAr: p.brand?.nameAr,
                    storeName: p.store.name,
                    storeSlug: p.store.slug,
                    storeVerified: p.store.verified,
                    images: p.images.map { ImageData(url: $0.url, alt: $0.alt) },
                    specs: p.specs.map { SpecData(name: $0.name, value: $0.value) },
                    variants: try p.variants.map { v in
                        VariantData(
                            id: try parsedId(v.id),
                            label: v.label,
                            pricePiastres: v.pricePiastres,
                            compareAtPricePiastres: v.compareAtPricePiastres,
                            dealPricePiastres: v.flash?.dealPricePiastres,
                            available: v.available,
                            specs: v.specs.map { SpecData(name: $0.name, value: $0.value) }
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    func reviews(slug: String, limit: Int) async throws -> [ReviewData] {
        try await Problem.guarded {
            let response = try await client.listProductReviews(.init(path: .init(slug: slug), query: .init(limit: limit)))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    ReviewData(
                        id: try parsedId($0.id),
                        rating: $0.rating,
                        title: $0.title,
                        body: $0.body,
                        author: $0.author,
                        sellerResponse: $0.sellerResponse
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func store(slug: String) async throws -> StoreData {
        try await Problem.guarded {
            let response = try await client.getStore(.init(path: .init(slug: slug)))
            if case .ok(let ok) = response {
                let s = try ok.body.json
                return StoreData(name: s.name, slug: s.slug)
            }
            throw Problem.failure(response)
        }
    }

    func questions(productId: UUID, page: Int) async throws -> QuestionsPage {
        try await Problem.guarded {
            let response = try await client.listProductQuestions(.init(path: .init(productId: productId.apiString), query: .init(page: page)))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return QuestionsPage(
                    total: body.total,
                    questions: try body.questions.map { q in
                        QuestionData(
                            id: try parsedId(q.id),
                            text: q.questionText,
                            answers: try q.answers.map { AnswerData(id: try parsedId($0.id), text: $0.answerText) }
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    /// «عروض اليوم» on the home screen (`catalog_home_screen.dart:749-771`). Browsing works signed out.
    func flashDeals() async throws -> [FlashDealCardData] {
        try await Problem.guarded {
            let response = try await client.listFlashDeals(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map(Self.flashDeal)
            }
            throw Problem.failure(response)
        }
    }

    private static func flashDeal(_ d: Components.Schemas.FlashDealCard) -> FlashDealCardData {
        FlashDealCardData(
            dealId: d.dealId,
            productSlug: d.productSlug,
            titleAr: d.titleAr,
            imageUrl: d.imageUrl,
            dealPricePiastres: d.dealPricePiastres,
            originalPricePiastres: d.originalPricePiastres,
            quantityTotal: d.quantityTotal,
            quantitySold: d.quantitySold,
            endsAt: d.endsAt
        )
    }

    /// The public coupon row on the home screen (`catalog_home_screen.dart:697-747`). Browsing works signed out.
    func publicCoupons() async throws -> [PublicCouponData] {
        try await Problem.guarded {
            let response = try await client.listPublicCoupons(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map(Self.publicCoupon)
            }
            throw Problem.failure(response)
        }
    }

    private static func publicCoupon(_ c: Components.Schemas.PublicCoupon) -> PublicCouponData {
        PublicCouponData(
            code: c.code,
            // The generator escapes a spec field called `type` to `_type`, and the spec's enum is
            // `PERCENT | FIXED | FREE_SHIPPING`: the raw value is the string this app already compares
            // (`WalletCalls.swift:380` and `SupportCalls.swift:47` read `_type` the same way).
            type: c._type.rawValue,
            percentBps: c.percentBps,
            fixedPiastres: c.fixedPiastres,
            minOrderPiastres: c.minOrderPiastres,
            endsAt: c.endsAt
        )
    }

    func recentlyViewed() async throws -> [ProductCardData] {
        try await Problem.guarded {
            let response = try await client.getRecentlyViewed(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map(Self.card)
            }
            throw Problem.failure(response)
        }
    }
}

extension GeneratedGateway {
    /// Records the product in the signed-in user's history. The server wants an idempotency key on every write, so a
    /// fresh one is sent per call; the answer is not used.
    func recordRecentlyViewed(productId: UUID, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.recordRecentlyViewed(.init(
                path: .init(productId: productId.apiString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }
}
