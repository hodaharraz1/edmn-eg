import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - The shapes the store settings draw

struct SellerStoreSettingsData: Sendable {
    let name: String
    let slug: String
    let description: String?
    let returnAddress: String?
    let supportPhone: String?
    let acceptsVoluntaryReturns: Bool
    let voluntaryReturnDays: Int?
    let returnConditions: String?
    /// The return conditions the store ticked on the web. The form does not edit them; they go back as they came.
    let returnConditionKeys: [String]
    let returnShippingPayer: String?
    let shippingPolicy: String?
    let defaultProcessingDays: Int?
    let freeShippingThresholdPiastres: Int?
    let logoUrl: String?
    let bannerUrl: String?
}

/// What the settings form sends back. The endpoint replaces the settings, so the fields the form does not edit carry the
/// values the server gave instead of being cleared.
struct SellerStoreSettingsDraft: Sendable {
    let name: String
    let description: String
    let returnAddress: String
    let supportPhone: String
    let acceptsVoluntaryReturns: Bool
    let voluntaryReturnDays: Int?
    let returnConditions: String?
    let returnConditionKeys: [String]
    let returnShippingPayer: String
    let shippingPolicy: String?
    let defaultProcessingDays: Int
    let freeShippingThresholdPiastres: Int?
}

struct ShippingRowData: Identifiable, Sendable {
    let governorateId: Int
    let enabled: Bool
    let feePiastres: Int
    let etaMinDays: Int
    let etaMaxDays: Int
    var id: Int { governorateId }
}

// MARK: - The calls

extension GeneratedGateway {
    func storeSettings() async throws -> SellerStoreSettingsData {
        try await Problem.guarded {
            let response = try await client.getSellerStoreSettings(.init())
            if case .ok(let ok) = response {
                return Self.storeSettings(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    func saveStoreSettings(_ draft: SellerStoreSettingsDraft) async throws -> SellerStoreSettingsData {
        try await Problem.guarded {
            let response = try await client.saveSellerStoreSettings(.init(body: .json(.init(
                name: draft.name,
                description: draft.description,
                returnAddress: draft.returnAddress,
                supportPhone: draft.supportPhone,
                acceptsVoluntaryReturns: draft.acceptsVoluntaryReturns,
                voluntaryReturnDays: draft.voluntaryReturnDays,
                returnConditions: draft.returnConditions,
                // The server defaults a missing list to empty, so sending nil wiped the conditions set on the web.
                returnConditionKeys: draft.returnConditionKeys.compactMap { .init(rawValue: $0) },
                returnShippingPayer: .init(rawValue: draft.returnShippingPayer) ?? .init(rawValue: "BY_REASON")!,
                shippingPolicy: draft.shippingPolicy,
                defaultProcessingDays: draft.defaultProcessingDays,
                freeShippingThreshold: draft.freeShippingThresholdPiastres
            ))))
            if case .ok(let ok) = response {
                return Self.storeSettings(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// The governorates the store ships to. Every row is the server's, and the whole table is saved at once.
    func shippingRates() async throws -> [ShippingRowData] {
        try await Problem.guarded {
            let response = try await client.getSellerShippingRates(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    ShippingRowData(
                        governorateId: $0.governorateId,
                        enabled: $0.enabled,
                        feePiastres: $0.feePiastres,
                        etaMinDays: $0.etaMinDays,
                        etaMaxDays: $0.etaMaxDays
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func saveShippingRates(_ rows: [ShippingRowData]) async throws -> [ShippingRowData] {
        try await Problem.guarded {
            let response = try await client.saveSellerShippingRates(.init(body: .json(.init(
                items: rows.map {
                    .init(
                        governorateId: $0.governorateId,
                        enabled: $0.enabled,
                        feePiastres: $0.feePiastres,
                        etaMinDays: $0.etaMinDays,
                        etaMaxDays: $0.etaMaxDays
                    )
                }
            ))))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    ShippingRowData(
                        governorateId: $0.governorateId,
                        enabled: $0.enabled,
                        feePiastres: $0.feePiastres,
                        etaMinDays: $0.etaMinDays,
                        etaMaxDays: $0.etaMaxDays
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    private static func storeSettings(_ body: Components.Schemas.SellerStoreSettings) -> SellerStoreSettingsData {
        SellerStoreSettingsData(
            name: body.name,
            slug: body.slug,
            description: body.description,
            returnAddress: body.returnAddress,
            supportPhone: body.supportPhone,
            acceptsVoluntaryReturns: body.acceptsVoluntaryReturns,
            voluntaryReturnDays: body.voluntaryReturnDays,
            returnConditions: body.returnConditions,
            returnConditionKeys: body.returnConditionKeys,
            returnShippingPayer: body.returnShippingPayer,
            shippingPolicy: body.shippingPolicy,
            defaultProcessingDays: body.defaultProcessingDays,
            freeShippingThresholdPiastres: body.freeShippingThresholdPiastres,
            logoUrl: body.logoUrl,
            bannerUrl: body.bannerUrl
        )
    }
}
