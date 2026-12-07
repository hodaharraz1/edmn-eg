import SwiftUI

/// Placeholder until the package that owns "cart" replaces this file. It shows the honest "not available yet" state.
struct CartFeature: AzmnFeature {
    let id = "cart"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        AnyView(AzmnMessageState(titleKey: "unavailable"))
    }
}
