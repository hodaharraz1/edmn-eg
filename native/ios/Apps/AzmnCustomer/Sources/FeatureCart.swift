import SwiftUI

/// The cart tab, checkout and the address form. The views live in CartViews.swift; this file only routes to them.
struct CartFeature: AzmnFeature {
    let id = "cart"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root":
            return AnyView(CartView(model: env.model, router: env.router))
        case "checkout":
            return AnyView(CheckoutView(model: env.model, router: env.router))
        case "address":
            return AnyView(AddressFormView(model: env.model))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
