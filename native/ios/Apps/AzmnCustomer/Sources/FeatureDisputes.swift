import SwiftUI

/// Disputes: the buyer's list and one case.
struct DisputesFeature: AzmnFeature {
    let id = "disputes"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(DisputesView(model: env.model, router: env.router))
        case "detail":
            return AnyView(DisputeDetailView(model: env.model, disputeId: args["disputeId"] ?? ""))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
