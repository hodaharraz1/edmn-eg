import Foundation

/// What the catalog screens draw. Plain values, so the views never name a generated type and a change in how the
/// generator spells a nested payload cannot reach them.
struct CategoryData: Identifiable, Hashable, Sendable {
    let id: UUID
    let slug: String
    let nameAr: String
    let nameEn: String
    let children: [CategoryData]

    /// The name in the language the app speaks now (`AppLanguage`), so switching to English renames the circles at once.
    var displayName: String { AppLanguage.pick(nameAr, nameEn) }
}

struct ProductCardData: Identifiable, Hashable, Sendable {
    let id: UUID
    let slug: String
    let titleAr: String
    /// `NEW` or `USED`, as the server sends it; the tile shows the used label for the second.
    let condition: String
    let usedGrade: String?
    let minPricePiastres: Int?
    let compareAtPricePiastres: Int?
    let inStock: Bool
    /// The variant a plain tap adds straight to the cart, when the product has exactly one (`catalog_home_screen.dart:636`).
    let defaultVariantId: UUID?
    let variantCount: Int
    let storeName: String
    let imageUrl: String?
}

/// A publicly advertised platform coupon (`catalog_home_screen.dart:697-747`). `type` stays a string, as Flutter keeps
/// it for forward compatibility: `PERCENT`, `FIXED` or `FREE_SHIPPING`.
struct PublicCouponData: Hashable, Sendable {
    let code: String
    let type: String
    let percentBps: Int?
    let fixedPiastres: Int?
    let minOrderPiastres: Int
    /// The generated `PublicCoupon.endsAt` is a `date-time`, which swift-openapi-generator maps to `Date`.
    let endsAt: Date
}

/// A live flash deal on the home rail (`catalog_home_screen.dart:772-835`). Prices are piastres, never a float.
struct FlashDealCardData: Hashable, Sendable {
    let dealId: String
    let productSlug: String
    let titleAr: String
    let imageUrl: String?
    let dealPricePiastres: Int
    let originalPricePiastres: Int
    let quantityTotal: Int
    let quantitySold: Int
    /// The generated `FlashDealCard.endsAt` is a `date-time`, which swift-openapi-generator maps to `Date`.
    let endsAt: Date
}

struct ProductPage: Sendable {
    let items: [ProductCardData]
    let page: Int
    let pages: Int
}

struct ImageData: Hashable, Sendable {
    let url: String
    let alt: String?
}

struct SpecData: Hashable, Sendable {
    let name: String
    let value: String
}

struct VariantData: Identifiable, Hashable, Sendable {
    let id: UUID
    let label: String
    let pricePiastres: Int
    let compareAtPricePiastres: Int?
    let dealPricePiastres: Int?
    let available: Bool
    let specs: [SpecData]
}

struct ProductData: Identifiable, Sendable {
    let id: UUID
    let slug: String
    let titleAr: String
    /// The seller's English title, when they wrote one. Flutter shows it only while the app speaks English.
    let titleEn: String?
    let description: String?
    let isNew: Bool
    let conditionNotes: String?
    let defects: String?
    let includedAccessories: String?
    let warrantyInfo: String?
    /// How many days the seller needs before shipping, when they said.
    let processingDays: Int?
    /// The reviews' average out of five, and how many there are. Flutter draws the stars only when the count is above
    /// zero (`browse_screens.dart:445-452`).
    let ratingAvg: Double
    let ratingCount: Int
    let brandName: String?
    /// The seller's Arabic brand name, when they wrote one. Flutter shows it in place of the plain name in Arabic.
    let brandNameAr: String?
    let storeName: String
    let storeSlug: String
    let storeVerified: Bool
    let images: [ImageData]
    let specs: [SpecData]
    let variants: [VariantData]

    /// Flutter's title pick (`browse_screens.dart:432`): English when the app speaks English and the seller wrote one,
    /// the Arabic title otherwise.
    var displayTitle: String {
        AppLanguage.current == AppLanguage.english ? (titleEn ?? titleAr) : titleAr
    }

    /// Flutter's brand pick (`browse_screens.dart:443`): the plain name in English, the Arabic one in Arabic when the
    /// seller wrote it, and nothing at all when there is no brand.
    var displayBrandName: String? {
        guard let brandName else { return nil }
        return AppLanguage.current == AppLanguage.english ? brandName : (brandNameAr ?? brandName)
    }
}

struct ReviewData: Identifiable, Hashable, Sendable {
    let id: UUID
    let rating: Int
    let title: String?
    let body: String?
    let author: String
    /// The seller's public answer to the review, shown under it with a leading arrow.
    let sellerResponse: String?
}

struct StoreData: Sendable {
    let name: String
    let slug: String
}

struct AnswerData: Identifiable, Hashable, Sendable {
    let id: UUID
    let text: String
}

struct QuestionData: Identifiable, Hashable, Sendable {
    let id: UUID
    let text: String
    let answers: [AnswerData]
}

struct QuestionsPage: Sendable {
    let total: Int
    let questions: [QuestionData]
}

/// The filters the search and category screens send. `sort` and `condition` carry the server's own words.
struct ProductQuery: Hashable, Sendable {
    var q: String?
    var categoryId: UUID?
    var storeSlug: String?
    var sort: String?
    var condition: String?
}
