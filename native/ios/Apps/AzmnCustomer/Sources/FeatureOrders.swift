import SwiftUI

/// The orders tab and one order. The views live in OrderViews.swift; this file only routes to them.
struct OrdersFeature: AzmnFeature {
    let id = "orders"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(OrdersView(model: env.model, router: env.router))
        case "reorder":
            return AnyView(ReorderView(model: env.model, router: env.router))
        case "detail":
            let id = args["orderId"].flatMap(UUID.init(uuidString:))
            guard let id else { return AnyView(AzmnMessageState(titleKey: "unavailable")) }
            return AnyView(OrderDetailView(model: env.model, router: env.router, orderId: id))
        case "problem":
            return AnyView(OrderActionView(model: env.model, sellerOrderId: args["sellerOrderId"] ?? "", action: .problem))
        case "cancelRequest":
            return AnyView(OrderActionView(model: env.model, sellerOrderId: args["sellerOrderId"] ?? "", action: .cancel))
        case "confirmReceipt":
            return AnyView(OrderActionView(model: env.model, sellerOrderId: args["sellerOrderId"] ?? "", action: .confirm))
        case "openDispute":
            return AnyView(OpenDisputeView(
                model: env.model,
                router: env.router,
                sellerOrderId: args["sellerOrderId"] ?? ""
            ))
        case "returnRequest":
            return AnyView(ReturnRequestView(
                model: env.model,
                router: env.router,
                sellerOrderId: args["sellerOrderId"] ?? ""
            ))
        case "review":
            return AnyView(WriteReviewView(model: env.model, sellerOrderId: args["sellerOrderId"] ?? ""))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
