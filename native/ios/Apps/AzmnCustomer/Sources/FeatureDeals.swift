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
            // LINK-INVITE-01: an invitation link carries the token the claim takes, so the screen opens with it filled in
            // and claims it once, instead of showing an empty field that looks like a dead screen.
            return AnyView(JoinDealView(model: env.model, router: env.router,
                                        initialToken: args["token"] ?? args["dealId"]))
        case "new":
            return AnyView(NewDealView(model: env.model, router: env.router))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
