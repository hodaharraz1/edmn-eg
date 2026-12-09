import Foundation

/// One card in a list: enough to draw a row, and nothing the server did not send.
public struct ClassifiedsCard: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let pricePiasters: Int
    public let negotiable: Bool
    public let specLine: String
    public let place: String
    public let imageUrl: String?
    public let publishedAt: Date?
    public let status: String?

    public init(
        id: String,
        title: String,
        pricePiasters: Int,
        negotiable: Bool,
        specLine: String,
        place: String,
        imageUrl: String?,
        publishedAt: Date?,
        status: String?
    ) {
        self.id = id
        self.title = title
        self.pricePiasters = pricePiasters
        self.negotiable = negotiable
        self.specLine = specLine
        self.place = place
        self.imageUrl = imageUrl
        self.publishedAt = publishedAt
        self.status = status
    }
}

/// One section with its categories, as the taxonomy sends them.
public struct ClassifiedsSectionData: Identifiable, Hashable, Sendable {
    public struct Category: Identifiable, Hashable, Sendable {
        public let slug: String
        public let label: String
        public var id: String { slug }

        public init(slug: String, label: String) {
            self.slug = slug
            self.label = label
        }
    }

    public let slug: String
    public let label: String
    public let categories: [Category]
    public var id: String { slug }

    public init(slug: String, label: String, categories: [Category]) {
        self.slug = slug
        self.label = label
        self.categories = categories
    }
}

/// The taxonomy: the two sections plus the safety warning the server wants shown on the hub and in the wizard.
public struct ClassifiedsTaxonomy: Hashable, Sendable {
    public let sections: [ClassifiedsSectionData]
    public let safetyWarning: String

    public init(sections: [ClassifiedsSectionData], safetyWarning: String) {
        self.sections = sections
        self.safetyWarning = safetyWarning
    }
}

/// One ad in full.
public struct ClassifiedListing: Identifiable, Hashable, Sendable {
    public struct Spec: Hashable, Sendable {
        public let label: String
        public let value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public enum PhoneRequest: String, Sendable {
        case none = "NONE"
        case pending = "PENDING"
        case approved = "APPROVED"
        case declined = "DECLINED"
    }

    public let id: String
    public let title: String
    public let categoryLabel: String
    public let pricePiasters: Int
    public let negotiable: Bool
    public let specLine: String
    public let place: String
    public let description: String
    public let specs: [Spec]
    public let images: [String]
    public let advertiserName: String
    public let mine: Bool
    public let phoneRequest: PhoneRequest
    public let phone: String?
    public let saved: Bool
    public let safetyWarning: String
    public let expiresAt: Date?
    public let status: String

    public init(
        id: String,
        title: String,
        categoryLabel: String,
        pricePiasters: Int,
        negotiable: Bool,
        specLine: String,
        place: String,
        description: String,
        specs: [Spec],
        images: [String],
        advertiserName: String,
        mine: Bool,
        phoneRequest: PhoneRequest,
        phone: String?,
        saved: Bool,
        safetyWarning: String,
        expiresAt: Date?,
        status: String
    ) {
        self.id = id
        self.title = title
        self.categoryLabel = categoryLabel
        self.pricePiasters = pricePiasters
        self.negotiable = negotiable
        self.specLine = specLine
        self.place = place
        self.description = description
        self.specs = specs
        self.images = images
        self.advertiserName = advertiserName
        self.mine = mine
        self.phoneRequest = phoneRequest
        self.phone = phone
        self.saved = saved
        self.safetyWarning = safetyWarning
        self.expiresAt = expiresAt
        self.status = status
    }
}

/// What the browse screen sends. Nil means "not sent", which the server reads as "no filter".
public struct ClassifiedsFilters: Hashable, Sendable {
    public var section: String?
    public var category: String?
    public var governorateId: Int?
    public var area: String?
    public var priceMin: Int?
    public var priceMax: Int?
    public var sort: String

    public init(
        section: String? = nil,
        category: String? = nil,
        governorateId: Int? = nil,
        area: String? = nil,
        priceMin: Int? = nil,
        priceMax: Int? = nil,
        sort: String = "newest"
    ) {
        self.section = section
        self.category = category
        self.governorateId = governorateId
        self.area = area
        self.priceMin = priceMin
        self.priceMax = priceMax
        self.sort = sort
    }

    /// How many filters the sheet is holding, so the screen can show "Filters (2)". The sort is a pill, not a filter.
    public var activeCount: Int {
        [category, area].compactMap { $0 }.count
            + [governorateId, priceMin, priceMax].compactMap { $0 }.count
    }

    public func cleared() -> ClassifiedsFilters {
        ClassifiedsFilters(section: section, sort: sort)
    }
}

/// One reason the server accepts for a report, in the server's own words and order.
///
/// The code is what the report body carries and the label is what the picker shows: the app never invents a code the
/// server would refuse, and never sends a label where a code belongs.
public struct ClassifiedsReportReason: Identifiable, Hashable, Sendable {
    public let code: String
    public let label: String
    public var id: String { code }

    public init(code: String, label: String) {
        self.code = code
        self.label = label
    }
}

/// The call surface the app implements. Every method returns the kit's own types, so no generated payload type ever
/// reaches a view.
public protocol ClassifiedsCalling: Sendable {
    func taxonomy() async throws -> ClassifiedsTaxonomy
    func browse(_ filters: ClassifiedsFilters, page: Int) async throws -> (cards: [ClassifiedsCard], total: Int, page: Int)
    func listing(id: String) async throws -> ClassifiedListing
    func mine() async throws -> (cards: [ClassifiedsCard], activeCount: Int, max: Int)
    func favorites() async throws -> [ClassifiedsCard]
    /// Each carries the `Idempotency-Key` of the action. The key is held where the button lives (the app), not minted
    /// inside the call, so a retry after a dropped response is the same request to the server.
    func setSaved(id: String, saved: Bool, idempotencyKey: String) async throws
    func requestPhone(id: String, idempotencyKey: String) async throws
    func messageAdvertiser(id: String, idempotencyKey: String) async throws -> String
    /// The reasons the server accepts, straight from the server, so the picker cannot offer a code it would refuse.
    ///
    /// Named apart from `SafetyCalls.reportReasons()`: both live on `GeneratedGateway` and differ only in return type,
    /// so a plain `reportReasons()` call site cannot pick one.
    func classifiedReportReasons() async throws -> [ClassifiedsReportReason]
    /// `reason` is one of the codes `reportReasons()` returned, never a label.
    func report(id: String, reason: String, note: String?, idempotencyKey: String) async throws
}
