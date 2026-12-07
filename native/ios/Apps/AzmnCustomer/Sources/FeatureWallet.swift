import SwiftUI

/// Placeholder until the package that owns "wallet" replaces this file. It shows the honest "not available yet" state.
struct WalletFeature: AzmnFeature {
    let id = "wallet"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        AnyView(AzmnMessageState(titleKey: "unavailable"))
    }
}
