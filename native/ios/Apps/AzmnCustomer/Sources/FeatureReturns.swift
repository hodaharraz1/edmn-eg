import SwiftUI

/// Returns: the buyer's list and one return.
struct ReturnsFeature: AzmnFeature {
    let id = "returns"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(ReturnsView(model: env.model, router: env.router))
        case "detail":
            return AnyView(ReturnDetailView(model: env.model, router: env.router, returnId: args["returnId"] ?? ""))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
