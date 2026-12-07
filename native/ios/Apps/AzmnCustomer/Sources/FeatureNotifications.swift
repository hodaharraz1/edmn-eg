import SwiftUI

/// Placeholder until the package that owns "notifications" replaces this file. It shows the honest "not available yet" state.
struct NotificationsFeature: AzmnFeature {
    let id = "notifications"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        AnyView(AzmnMessageState(titleKey: "unavailable"))
    }
}
