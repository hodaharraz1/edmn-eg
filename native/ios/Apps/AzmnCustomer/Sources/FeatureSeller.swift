import SwiftUI

/// The store side of the account. The screens live in SellerViews.swift; this file only routes to them.
struct SellerFeature: AzmnFeature {
    let id = "seller"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(SellerCenterView(model: env.model, router: env.router))
        case "dashboard":
            return AnyView(SellerDashboardView(model: env.model))
        case "apply":
            return AnyView(SellerApplicationView(model: env.model))
        case "identity":
            return AnyView(IdentityView(model: env.model))
        case "promotions":
            return AnyView(SellerPromotionsView(model: env.model))
        case "csv":
            return AnyView(SellerCsvView(model: env.model))
        case "questions":
            return AnyView(SellerQuestionsView(model: env.model))
        case "returns":
            return AnyView(StoreReturnsView(model: env.model, router: env.router))
        case "return":
            return AnyView(StoreReturnView(model: env.model, returnId: args["returnId"] ?? ""))
        case "disputes":
            return AnyView(StoreDisputesView(model: env.model, router: env.router))
        case "dispute":
            return AnyView(StoreDisputeView(model: env.model, disputeId: args["disputeId"] ?? ""))
        case "funds":
            return AnyView(SellerFundsView(model: env.model, router: env.router))
        case "payouts":
            return AnyView(SellerPayoutsView(model: env.model))
        case "statement":
            return AnyView(SellerStatementView(model: env.model))
        case "store":
            return AnyView(StoreSettingsView(model: env.model))
        case "shipping":
            return AnyView(ShippingRatesView(model: env.model))
        case "productNew":
            return AnyView(SellerProductCreateView(model: env.model, router: env.router))
        case "products":
            return AnyView(SellerProductsView(model: env.model, router: env.router))
        case "product":
            return AnyView(SellerProductEditorView(model: env.model, productId: args["productId"] ?? ""))
        case "orders":
            return AnyView(SellerOrdersView(model: env.model, router: env.router))
        case "order":
            return AnyView(SellerOrderView(
                model: env.model,
                router: env.router,
                sellerOrderId: args["sellerOrderId"] ?? ""
            ))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
