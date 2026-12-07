import SwiftUI

/// Placeholder until the package that owns "messages" replaces this file. It shows the honest "not available yet" state.
struct MessagesFeature: AzmnFeature {
    let id = "messages"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        AnyView(AzmnMessageState(titleKey: "unavailable"))
    }
}
