import SwiftUI

/// The wallet tab. The view lives in WalletViews.swift; this file only routes to it.
struct WalletFeature: AzmnFeature {
    let id = "wallet"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(WalletView(model: env.model))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
