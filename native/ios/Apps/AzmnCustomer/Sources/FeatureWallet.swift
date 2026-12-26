import SwiftUI

/// The wallet tab. The view lives in WalletViews.swift; this file only routes to it.
struct WalletFeature: AzmnFeature {
    let id = "wallet"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(WalletView(model: env.model, router: env.router))
        case "payout":
            return AnyView(PayoutView(model: env.model))
        case "accounts":
            return AnyView(ReceivingAccountsView(model: env.model))
        case "activity":
            return AnyView(WalletActivityView(model: env.model, router: env.router))
        case "activityDetail":
            return AnyView(WalletActivityDetailView(
                model: env.model,
                router: env.router,
                activityId: args["activityId"] ?? ""
            ))
        case "deposit":
            return AnyView(AzmnMessageState(titleKey: "depositTitle", bodyKey: "noPrepaidBalance"))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
