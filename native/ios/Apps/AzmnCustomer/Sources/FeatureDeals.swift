import SwiftUI

/// Protected deals: the hub, one deal, joining by invitation and creating a new one.
struct DealsFeature: AzmnFeature {
    let id = "deals"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(DealsView(model: env.model, router: env.router))
        case "detail":
            return AnyView(DealDetailView(model: env.model, router: env.router, dealId: args["dealId"] ?? ""))
        case "join", "invite":
            return AnyView(JoinDealView(model: env.model, router: env.router))
        case "new":
            return AnyView(NewDealView(model: env.model, router: env.router))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
