import SwiftUI

/// Placeholder until the package that owns "orders" replaces this file. It shows the honest "not available yet" state.
struct OrdersFeature: AzmnFeature {
    let id = "orders"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        AnyView(AzmnMessageState(titleKey: "unavailable"))
    }
}
