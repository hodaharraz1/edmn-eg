import SwiftUI

/// Placeholder until the package that owns "classifieds" replaces this file. It shows the honest "not available yet" state.
struct ClassifiedsFeature: AzmnFeature {
    let id = "classifieds"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        AnyView(AzmnMessageState(titleKey: "unavailable"))
    }
}
