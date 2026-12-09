import AzmnAPIMobile
import AzmnClassifiedsKit
import Foundation
import OpenAPIRuntime

/// The ads calls over the generated client.
///
/// One wrapper per operation: the switch names the response cases the document declares, and anything else goes through
/// `Problem.failure(response)`, which reads the status from `String(describing:)`. That way a status added to the spec
/// cannot break this file's compilation.
///
/// No nested generated payload type is ever named here: `ok.body.json` is read into the kit's own structs, so a generator
/// rename touches the mapping inside each function and nothing outside it.
extension GeneratedGateway: ClassifiedsCalling {
    func taxonomy() async throws -> ClassifiedsTaxonomy {
        try await Problem.guarded {
            let response = try await client.getClassifiedTaxonomy(.init())
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return ClassifiedsTaxonomy(
                    sections: body.sections.map { section in
                        ClassifiedsSectionData(
                            slug: section.slug.rawValue,
                            label: section.label,
                            categories: section.categories.map { .init(slug: $0.slug, label: $0.label) }
                        )
                    },
                    safetyWarning: body.safetyWarning
                )
            default:
                throw Problem.failure(response)
            }
        }
    }

    func browse(_ filters: ClassifiedsFilters, page: Int) async throws -> (cards: [ClassifiedsCard], total: Int, page: Int) {
        try await Problem.guarded {
            let response = try await client.browseClassifieds(.init(query: .init(
                section: filters.section.flatMap { .init(rawValue: $0) },
                category: filters.category,
                governorateId: filters.governorateId,
                area: filters.area,
                priceMin: filters.priceMin,
                priceMax: filters.priceMax,
                sort: .init(rawValue: filters.sort),
                page: page
            )))
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return (body.items.map{ item in
                    ClassifiedsCard(
                        id: item.id,
                        title: item.title,
                        pricePiasters: item.pricePiasters,
                        negotiable: item.negotiable,
                        specLine: item.specLine,
                        place: [item.area, item.governorateName].filter { !$0.isEmpty }.joined(separator: " - "),
                        imageUrl: item.imageUrl,
                        publishedAt: item.publishedAt,
                        status: item.status
                    )
                }, body.total, body.page)
            default:
                throw Problem.failure(response)
            }
        }
    }

    func listing(id: String) async throws -> ClassifiedListing {
        try await Problem.guarded {
            let response = try await client.getClassifiedListing(.init(path: .init(listingId: id)))
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return ClassifiedListing(
                    id: body.id,
                    title: body.title,
                    categoryLabel: body.categoryLabel,
                    pricePiasters: body.pricePiasters,
                    negotiable: body.negotiable,
                    specLine: body.specLine,
                    place: [body.area, body.governorateName].filter { !$0.isEmpty }.joined(separator: " - "),
                    description: body.description,
                    specs: body.specs.map { .init(label: $0.label, value: $0.value) },
                    images: body.images,
                    advertiserName: body.advertiser.name,
                    mine: body.mine,
                    phoneRequest: ClassifiedListing.PhoneRequest(rawValue: body.phoneRequest.rawValue) ?? .none,
                    phone: body.phone,
                    saved: body.saved,
                    safetyWarning: body.safetyWarning,
                    expiresAt: body.expiresAt,
                    status: body.status
                )
            default:
                throw Problem.failure(response)
            }
        }
    }

    func mine() async throws -> (cards: [ClassifiedsCard], activeCount: Int, max: Int) {
        try await Problem.guarded {
            let response = try await client.myClassifiedListings(.init())
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return (body.items.map{ item in
                    ClassifiedsCard(
                        id: item.id,
                        title: item.title,
                        pricePiasters: item.pricePiasters,
                        negotiable: item.negotiable,
                        specLine: item.specLine,
                        place: [item.area, item.governorateName].filter { !$0.isEmpty }.joined(separator: " - "),
                        imageUrl: item.imageUrl,
                        publishedAt: item.publishedAt,
                        status: item.status
                    )
                }, body.activeCount, body.max)
            default:
                throw Problem.failure(response)
            }
        }
    }

    func favorites() async throws -> [ClassifiedsCard] {
        try await Problem.guarded {
            let response = try await client.myClassifiedFavorites(.init())
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return body.items.map{ item in
                    ClassifiedsCard(
                        id: item.id,
                        title: item.title,
                        pricePiasters: item.pricePiasters,
                        negotiable: item.negotiable,
                        specLine: item.specLine,
                        place: [item.area, item.governorateName].filter { !$0.isEmpty }.joined(separator: " - "),
                        imageUrl: item.imageUrl,
                        publishedAt: item.publishedAt,
                        status: item.status
                    )
                }
            default:
                throw Problem.failure(response)
            }
        }
    }

    func setSaved(id: String, saved: Bool, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.favoriteClassifiedListing(.init(
                path: .init(listingId: id),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(saved: saved))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func requestPhone(id: String, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.requestClassifiedPhone(.init(
                path: .init(listingId: id),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func messageAdvertiser(id: String, idempotencyKey: String) async throws -> String {
        try await Problem.guarded {
            let response = try await client.messageClassifiedAdvertiser(.init(
                path: .init(listingId: id),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            switch response {
            case .ok(let ok):
                return try ok.body.json.conversationId
            default:
                throw Problem.failure(response)
            }
        }
    }

    func classifiedReportReasons() async throws -> [ClassifiedsReportReason] {
        try await Problem.guarded {
            let response = try await client.listReportReasons(.init())
            switch response {
            case .ok(let ok):
                let body = try ok.body.json
                return body.items.map { item in
                    // The generated reason is an enum: its case name is the code the report body takes.
                    ClassifiedsReportReason(code: String(describing: item.code).uppercased(), label: item.label)
                }
            default:
                throw Problem.failure(response)
            }
        }
    }

    func report(id: String, reason: String, note: String?, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.reportClassifiedListing(.init(
                path: .init(listingId: id),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(reason: reason, note: note))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }
}
